import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

SupabaseClient get supa => Supabase.instance.client;

/// Readable message for any Supabase / network error.
String errMsg(Object e) {
  if (e is AuthException) return e.message;
  if (e is PostgrestException) return e.message;
  final s = e.toString();
  if (s.contains('SocketException') || s.contains('Failed host lookup')) {
    return 'No internet connection. Please try again.';
  }
  return s.replaceFirst('Exception: ', '');
}

void toast(BuildContext context, String text, {bool error = false}) =>
    showToast(ScaffoldMessenger.of(context), text, error: error);

/// Use this after Navigator.pop: grab the messenger before popping.
void showToast(ScaffoldMessengerState messenger, String text, {bool error = false}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? const Color(0xFFC53030) : null,
      behavior: SnackBarBehavior.floating,
    ));
}

final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
String inr(num? v) => v == null ? '' : _inr.format(v);

List<String> strList(dynamic v) => v is List ? v.map((e) => e.toString()).toList() : <String>[];

Future<void> openUrl(String url) async {
  final uri = Uri.parse(url);
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}
