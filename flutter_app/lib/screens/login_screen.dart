import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show OAuthProvider;
import 'package:url_launcher/url_launcher.dart' show LaunchMode, launchUrl;

import '../config.dart';

import '../supa.dart';
import '../theme.dart';
import '../widgets/logo.dart';

enum _Mode { login, signup, forgot }

/// Email login, sign-up (student or institute) and password reset.
/// Google sign-in is shown on Android only (on iPhone it would require Sign in with Apple too).
/// It returns to the app through the com.nextute.app://auth-callback deep link.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  _Mode _mode = _Mode.login;
  String _role = 'student';
  bool _busy = false;
  String? _info;
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _city = TextEditingController(text: 'Patna');
  final _classLevel = TextEditingController();

  @override
  void dispose() {
    for (final c in [_email, _password, _name, _phone, _city, _classLevel]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() { _busy = true; _info = null; });
    try {
      final email = _email.text.trim();
      if (_mode == _Mode.forgot) {
        await supa.auth.resetPasswordForEmail(email);
        setState(() => _info = 'Password reset link sent. Check your email inbox.');
      } else if (_mode == _Mode.login) {
        await supa.auth.signInWithPassword(email: email, password: _password.text);
      } else {
        final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
        final phone = digits.length >= 10 ? digits.substring(digits.length - 10) : digits;
        if (_name.text.trim().isEmpty) throw Exception('Enter your name');
        if (phone.length != 10) throw Exception('Enter a valid 10-digit mobile number');
        if (_password.text.length < 6) throw Exception('Password must be at least 6 characters');
        // Same metadata the website sends; a database trigger copies it into profiles.
        final res = await supa.auth.signUp(
          email: email,
          password: _password.text,
          data: {
            'full_name': _name.text.trim(),
            'phone': phone,
            'role': _role,
            'city': _city.text.trim(),
            'class_level': _role == 'student' ? _classLevel.text.trim() : null,
          },
        );
        if (res.session == null && mounted) {
          setState(() => _info = 'Account created! We sent a confirmation link to your email. Confirm it, then log in.');
        }
      }
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _google() async {
    setState(() => _busy = true);
    try {
      // Core GoTrue call (no extension needed): get Google's sign-in URL, open it in the browser.
      // The app comes back via the com.nextute.app://auth-callback deep link.
      final res = await supa.auth.getOAuthSignInUrl(provider: OAuthProvider.google, redirectTo: AppConfig.authRedirect);
      await launchUrl(Uri.parse(res.url), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final signup = _mode == _Mode.signup;
    final forgot = _mode == _Mode.forgot;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: NextuteLogo(height: 34)),
                  const SizedBox(height: 24),
                  Text(
                    forgot ? 'Reset your password' : signup ? 'Create your account' : 'Welcome back',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    signup ? 'Find coaching, learn from mentors and take tests.' : 'Log in to continue to Nextute.',
                    style: const TextStyle(color: Brand.muted),
                  ),
                  const SizedBox(height: 20),
                  if (signup) ...[
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'student', label: Text("I'm a student")),
                        ButtonSegment(value: 'institute', label: Text('I run an institute')),
                      ],
                      selected: {_role},
                      onSelectionChanged: (s) => setState(() => _role = s.first),
                    ),
                    const SizedBox(height: 12),
                    TextField(controller: _name, decoration: const InputDecoration(labelText: 'Full name')),
                    const SizedBox(height: 12),
                    TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile number')),
                    const SizedBox(height: 12),
                    TextField(controller: _city, decoration: const InputDecoration(labelText: 'City')),
                    if (_role == 'student') ...[
                      const SizedBox(height: 12),
                      TextField(controller: _classLevel, decoration: const InputDecoration(labelText: 'Class (e.g. 11th, 12th, Dropper)')),
                    ],
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(labelText: 'Email'),
                  ),
                  if (!forgot) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _password,
                      obscureText: true,
                      autofillHints: const [AutofillHints.password],
                      decoration: const InputDecoration(labelText: 'Password'),
                      onSubmitted: (_) => _busy ? null : _submit(),
                    ),
                  ],
                  if (_info != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Brand.tealBg, borderRadius: BorderRadius.circular(12)),
                      child: Text(_info!),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(_busy ? 'Please wait…' : forgot ? 'Send reset link' : signup ? 'Create account' : 'Log in'),
                  ),
                  if (!forgot && Platform.isAndroid) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _google,
                      icon: const Text('G', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Color(0xFF4285F4))),
                      label: const Text('Continue with Google'),
                    ),
                  ],
                  const SizedBox(height: 8),
                  if (_mode == _Mode.login)
                    TextButton(onPressed: () => setState(() => _mode = _Mode.forgot), child: const Text('Forgot password?')),
                  TextButton(
                    onPressed: () => setState(() { _mode = signup ? _Mode.login : _Mode.signup; _info = null; }),
                    child: Text(signup || forgot ? 'Already have an account? Log in' : 'New to Nextute? Create an account'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
