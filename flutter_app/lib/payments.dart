import 'dart:async';
import 'dart:io' show Platform;

import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart' show BillingChoiceMode;
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

import 'supa.dart';

/// What the student is buying + their details (same fields as the website checkout).
class Purchase {
  Purchase.course({required this.courseSlug, required this.name, required this.phone})
      : kind = 'course',
        mentorId = null,
        plan = null,
        classLevel = null,
        goal = null;
  Purchase.mentorship({required this.mentorId, required this.plan, required this.name, required this.phone, this.classLevel, this.goal})
      : kind = 'mentorship',
        courseSlug = null;

  final String kind;
  final String? courseSlug, mentorId, plan, classLevel, goal;
  final String name, phone;

  Map<String, dynamic> get body => {
        'kind': kind,
        if (courseSlug != null) 'course': courseSlug,
        if (mentorId != null) 'mentor_id': mentorId,
        if (plan != null) 'plan': plan,
        'name': name,
        'phone': phone,
        if (classLevel != null) 'class_level': classLevel,
        if (goal != null) 'goal': goal,
      };
}

class PaymentCancelled implements Exception {
  @override
  String toString() => 'Payment cancelled';
}

/// Android payments:
///  • Google Play billing for every in-app purchase (Play policy), with
///  • user choice billing (India): on the Google Play sheet the student can pick "Razorpay"
///    instead; we then run Razorpay and the server reports it to Google.
/// Unlocking always happens on the server (payments edge function).
class Payments {
  Payments._();
  static final instance = Payments._();

  final _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;
  StreamSubscription<GooglePlayUserChoiceDetails>? _choiceSub;
  bool _ready = false;

  Purchase? _pending;
  String? _pendingProduct;
  Completer<Map<String, dynamic>>? _done;

  /// Only Android has in-app payments (iPhone would need Apple's billing).
  static bool get supported => Platform.isAndroid;

  /// Call once after login so purchases that finished while the app was closed get unlocked.
  Future<void> start() async {
    if (!supported) return;
    try {
      await _init();
      await _iap.restorePurchases();
    } catch (_) {}
  }

  Future<void> _init() async {
    if (_ready) return;
    if (!await _iap.isAvailable()) throw Exception('Google Play is not available on this phone.');
    final addition = _iap.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    try {
      await addition.setBillingChoice(BillingChoiceMode.userChoiceBilling);
    } catch (_) {
      // Not enrolled in user choice billing yet: Google Play billing only.
      try {
        await addition.setBillingChoice(BillingChoiceMode.playBillingOnly);
      } catch (_) {}
    }
    _purchaseSub = _iap.purchaseStream.listen(_onPurchases, onError: (Object e) => _finish(error: e));
    _choiceSub = addition.userChoiceDetailsStream.listen(_onUserChoice);
    _ready = true;
  }

  void dispose() {
    _purchaseSub?.cancel();
    _choiceSub?.cancel();
    _ready = false;
  }

  /// Opens the Google Play purchase sheet for [productId]. Resolves when the server has unlocked it.
  Future<Map<String, dynamic>> buy(Purchase p, String productId) async {
    await _init();
    if (_done != null && !_done!.isCompleted) throw Exception('A payment is already in progress.');
    final res = await _iap.queryProductDetails({productId});
    if (res.productDetails.isEmpty) {
      throw Exception('This item is not available on Google Play yet. Please try again later or call 7870730626.');
    }
    _pending = p;
    _pendingProduct = productId;
    _done = Completer();
    final ok = await _iap.buyConsumable(purchaseParam: PurchaseParam(productDetails: res.productDetails.first), autoConsume: true);
    if (!ok) _finish(error: Exception('Could not open Google Play.'));
    return _done!.future;
  }

  void _finish({Map<String, dynamic>? result, Object? error}) {
    final d = _done;
    if (d == null || d.isCompleted) return;
    if (error != null) {
      d.completeError(error);
    } else {
      d.complete(result ?? {'status': 'paid'});
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final pd in list) {
      switch (pd.status) {
        case PurchaseStatus.pending:
          break; // e.g. UPI pending in Google Play; we get another update later
        case PurchaseStatus.canceled:
          _finish(error: PaymentCancelled());
          if (pd.pendingCompletePurchase) await _iap.completePurchase(pd);
        case PurchaseStatus.error:
          _finish(error: Exception(pd.error?.message ?? 'Payment failed. No money was taken.'));
          if (pd.pendingCompletePurchase) await _iap.completePurchase(pd);
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          try {
            final p = (_pending != null && _pendingProduct == pd.productID) ? _pending! : await _purchaseFor(pd.productID);
            final r = await _call({...p.body, 'action': 'play_verify', 'product_id': pd.productID, 'purchase_token': pd.verificationData.serverVerificationData});
            if (r['status'] == 'processing') {
              // don't consume yet; Google sends this purchase again on the next app start
              _finish(error: Exception('Payment received and is being confirmed. Please check again in a few minutes.'));
            } else {
              if (pd.pendingCompletePurchase) await _iap.completePurchase(pd);
              _finish(result: r);
            }
          } catch (e) {
            _finish(error: e);
          }
      }
    }
  }

  /// After an app restart we may get a purchase without the original context: work out what it was.
  Future<Purchase> _purchaseFor(String productId) async {
    final me = await supa.from('profiles').select('full_name,phone,class_level').eq('id', supa.auth.currentUser!.id).single();
    final name = '${me['full_name'] ?? ''}', phone = '${me['phone'] ?? ''}';
    final c = await supa.from('courses').select('slug').eq('play_product_id', productId).maybeSingle();
    if (c != null) return Purchase.course(courseSlug: c['slug'] as String, name: name, phone: phone);
    final m1 = await supa.from('mentors').select('id').eq('play_product_one_on_one', productId).maybeSingle();
    if (m1 != null) return Purchase.mentorship(mentorId: m1['id'] as String, plan: 'one_on_one', name: name, phone: phone, classLevel: me['class_level'] as String?);
    final m2 = await supa.from('mentors').select('id').eq('play_product_group', productId).maybeSingle();
    if (m2 != null) return Purchase.mentorship(mentorId: m2['id'] as String, plan: 'group', name: name, phone: phone, classLevel: me['class_level'] as String?);
    throw Exception('Unknown product $productId. Please contact Nextute support.');
  }

  /// Student picked Razorpay on Google's choice screen.
  Future<void> _onUserChoice(GooglePlayUserChoiceDetails details) async {
    final p = _pending;
    if (p == null) return;
    try {
      final order = await _call({...p.body, 'action': 'order', 'external_txn_token': details.externalTransactionToken});
      final result = await _razorpay(order);
      _finish(result: result);
    } catch (e) {
      _finish(error: e);
    }
  }

  Future<Map<String, dynamic>> _razorpay(Map<String, dynamic> order) {
    final c = Completer<Map<String, dynamic>>();
    final rz = Razorpay();
    rz.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse r) async {
      try {
        final v = await _call({'action': 'verify', 'razorpay_order_id': r.orderId, 'razorpay_payment_id': r.paymentId, 'razorpay_signature': r.signature});
        if (v['status'] == 'processing') {
          c.completeError(Exception('Payment received and is being confirmed. Please refresh in a minute.'));
        } else {
          c.complete(v);
        }
      } catch (e) {
        c.completeError(e);
      } finally {
        rz.clear();
      }
    });
    rz.on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse r) {
      rz.clear();
      if (r.code == Razorpay.PAYMENT_CANCELLED) {
        c.completeError(PaymentCancelled());
      } else {
        c.completeError(Exception(r.message ?? 'Payment failed. No money was taken.'));
      }
    });
    rz.on(Razorpay.EVENT_EXTERNAL_WALLET, (ExternalWalletResponse r) {});
    final prefill = Map<String, dynamic>.from(order['prefill'] as Map? ?? {});
    rz.open({
      'key': order['key_id'],
      'order_id': order['order_id'],
      'amount': order['amount'],
      'currency': order['currency'] ?? 'INR',
      'name': 'Nextute',
      'description': order['title'],
      'prefill': prefill,
      'theme': {'color': '#0F6E7A'},
    });
    return c.future;
  }

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body) async {
    try {
      final r = await supa.functions.invoke('payments', body: body);
      final d = r.data;
      return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
    } on FunctionException catch (e) {
      final det = e.details;
      if (det is Map && det['error'] != null) throw Exception('${det['error']}');
      throw Exception(e.reasonPhrase ?? 'Payment server error (${e.status})');
    }
  }
}
