import 'package:flutter/material.dart';

import '../payments.dart';
import '../profile_service.dart';
import '../supa.dart';
import '../theme.dart';

/// Buyer details + "Pay" for a course or a mentorship plan.
/// Opens Google Play's purchase sheet; in India the student can choose Razorpay there.
class CheckoutSheet extends StatefulWidget {
  const CheckoutSheet.course({super.key, required this.title, required this.amount, required this.productId, required String courseSlug})
      : _course = courseSlug,
        _mentorId = null,
        _plan = null;
  const CheckoutSheet.mentorship({super.key, required this.title, required this.amount, required this.productId, required String mentorId, required String plan})
      : _course = null,
        _mentorId = mentorId,
        _plan = plan;

  final String title;
  final num amount;
  final String? productId;
  final String? _course, _mentorId, _plan;

  bool get isMentorship => _mentorId != null;

  @override
  State<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<CheckoutSheet> {
  final _name = TextEditingController(), _phone = TextEditingController(), _cls = TextEditingController(), _goal = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    loadMyProfile().then((p) {
      if (!mounted || p == null) return;
      _name.text = '${p['full_name'] ?? ''}';
      _phone.text = '${p['phone'] ?? ''}';
      _cls.text = '${p['class_level'] ?? ''}';
    });
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _cls, _goal]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pay() async {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    if (_name.text.trim().isEmpty) return toast(context, 'Please enter your name', error: true);
    if (digits.length < 10) return toast(context, 'Please enter a valid 10-digit mobile number', error: true);
    final phone = digits.substring(digits.length - 10);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final p = widget.isMentorship
          ? Purchase.mentorship(
              mentorId: widget._mentorId!,
              plan: widget._plan!,
              name: _name.text.trim(),
              phone: phone,
              classLevel: _cls.text.trim().isEmpty ? null : _cls.text.trim(),
              goal: _goal.text.trim().isEmpty ? null : _goal.text.trim(),
            )
          : Purchase.course(courseSlug: widget._course!, name: _name.text.trim(), phone: phone);
      await Payments.instance.buy(p, widget.productId!);
      if (!mounted) return;
      Navigator.pop(context, true);
      showToast(messenger, widget.isMentorship ? 'Payment successful! Your mentorship is active.' : 'Payment successful! Welcome to the course.');
    } on PaymentCancelled {
      if (mounted) setState(() => _busy = false);
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      showToast(messenger, errMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = Payments.supported && (widget.productId ?? '').isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(inr(widget.amount), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Brand.teal)),
          const SizedBox(height: 16),
          if (!available)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Brand.tealBg, borderRadius: BorderRadius.circular(12)),
              child: const Text('Buying in the app is coming soon for this item. Our team can help you enrol: Profile → Help & support.'),
            )
          else ...[
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Student name')),
            const SizedBox(height: 10),
            TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile number')),
            if (widget.isMentorship) ...[
              const SizedBox(height: 10),
              TextField(controller: _cls, decoration: const InputDecoration(labelText: 'Class')),
              const SizedBox(height: 10),
              TextField(controller: _goal, maxLines: 2, decoration: const InputDecoration(labelText: 'Your goal (optional)')),
            ],
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy ? null : _pay, child: Text(_busy ? 'Processing…' : 'Pay ${inr(widget.amount)}')),
            const SizedBox(height: 8),
            const Text('Secure payment via Google Play. UPI, cards and Razorpay are available on the next screen.',
                textAlign: TextAlign.center, style: TextStyle(color: Brand.muted, fontSize: 12)),
          ],
        ]),
      ),
    );
  }
}
