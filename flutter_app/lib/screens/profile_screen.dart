import 'package:flutter/material.dart';

import '../config.dart';
import '../profile_service.dart';
import '../supa.dart';
import '../theme.dart';
import '../widgets/async_view.dart';

/// Profile: edit details, help ticket, privacy policy, log out, delete account.
/// Delete account is required by Google Play and the App Store; keep it.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<Map<String, dynamic>?> _future = _load();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _city = TextEditingController();
  final _classLevel = TextEditingController();
  bool _filled = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _city, _classLevel]) {
      c.dispose();
    }
    super.dispose();
  }

  // Fill the text fields when the profile arrives (not during build).
  Future<Map<String, dynamic>?> _load() async {
    final p = await loadMyProfile();
    _fill(p);
    return p;
  }

  void _fill(Map<String, dynamic>? p) {
    if (_filled || p == null) return;
    _name.text = (p['full_name'] ?? '') as String;
    _phone.text = (p['phone'] ?? '') as String;
    _city.text = (p['city'] ?? '') as String;
    _classLevel.text = (p['class_level'] ?? '') as String;
    _filled = true;
  }

  Future<void> _save(String role) async {
    setState(() => _busy = true);
    try {
      await supa.from('profiles').update({
        'full_name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'city': _city.text.trim(),
        if (role == 'student') 'class_level': _classLevel.text.trim(),
      }).eq('id', supa.auth.currentUser!.id);
      if (mounted) toast(context, 'Profile saved');
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final user = supa.auth.currentUser!;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile', style: TextStyle(fontWeight: FontWeight.w800))),
      body: AsyncView<Map<String, dynamic>?>(
        future: _future,
        onRetry: () => setState(() => _future = _load()),
        builder: (p) {
          final role = (p?['role'] ?? 'student') as String;
          const roleLabel = {'student': 'Student', 'institute': 'Institute', 'admin': 'Nextute Admin', 'mentor': 'Mentor'};
          return ListView(padding: const EdgeInsets.all(16), children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: Brand.tealBg,
                      child: Text((_name.text.isNotEmpty ? _name.text : (user.email ?? '?'))[0].toUpperCase(),
                          style: const TextStyle(color: Brand.teal, fontWeight: FontWeight.w800)),
                    ),
                    title: Text(_name.text.isNotEmpty ? _name.text : 'Your name', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${user.email ?? ''} · ${roleLabel[role] ?? 'Student'}'),
                  ),
                  const SizedBox(height: 8),
                  TextField(controller: _name, decoration: const InputDecoration(labelText: 'Full name')),
                  const SizedBox(height: 10),
                  TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile')),
                  const SizedBox(height: 10),
                  TextField(controller: _city, decoration: const InputDecoration(labelText: 'City')),
                  if (role == 'student') ...[
                    const SizedBox(height: 10),
                    TextField(controller: _classLevel, decoration: const InputDecoration(labelText: 'Class')),
                  ],
                  const SizedBox(height: 14),
                  FilledButton(onPressed: _busy ? null : () => _save(role), child: Text(_busy ? 'Saving…' : 'Save profile')),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.mail_outline),
                  title: const Text('Help & support'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => _HelpSheet(profile: p),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.public),
                  title: const Text('nextute.com'),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => openUrl(AppConfig.website),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('Privacy policy'),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => openUrl(AppConfig.privacyUrl),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.logout, color: Brand.red),
                  title: const Text('Log out', style: TextStyle(color: Brand.red)),
                  onTap: () => supa.auth.signOut(),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            Center(
              child: TextButton(
                onPressed: () => showDialog(context: context, builder: (_) => const _DeleteDialog()),
                child: const Text('Delete my account', style: TextStyle(color: Brand.red)),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

/// Inserts a row into `support_tickets` (same as HelpModal on the website).
class _HelpSheet extends StatefulWidget {
  const _HelpSheet({required this.profile});
  final Map<String, dynamic>? profile;
  @override
  State<_HelpSheet> createState() => _HelpSheetState();
}

class _HelpSheetState extends State<_HelpSheet> {
  static const _topics = ['General', 'Account', 'Institute', 'Course / Payment', 'Tests', 'Mentorship', 'Bug'];
  String _topic = 'General';
  final _subject = TextEditingController();
  final _message = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_message.text.trim().isEmpty) {
      toast(context, 'Write a message', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final user = supa.auth.currentUser!;
      await supa.from('support_tickets').insert({
        'category': _topic,
        'subject': _subject.text.trim(),
        'message': _message.text.trim(),
        'user_id': user.id,
        'name': widget.profile?['full_name'] ?? user.email,
        'email': user.email,
        'phone': widget.profile?['phone'],
      });
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      showToast(messenger, 'Ticket raised. We will get back to you soon.');
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Help & support', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Wrap(children: [
            const Text('Call '),
            InkWell(onTap: () => openUrl('tel:${AppConfig.supportPhone}'), child: const Text(AppConfig.supportPhone, style: TextStyle(color: Brand.teal))),
            const Text(' or email '),
            InkWell(onTap: () => openUrl('mailto:${AppConfig.supportEmail}'), child: const Text(AppConfig.supportEmail, style: TextStyle(color: Brand.teal))),
            const Text(', or raise a ticket:'),
          ]),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _topic,
            decoration: const InputDecoration(labelText: 'Topic'),
            items: _topics.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
            onChanged: (v) => setState(() => _topic = v ?? 'General'),
          ),
          const SizedBox(height: 10),
          TextField(controller: _subject, decoration: const InputDecoration(labelText: 'Subject')),
          const SizedBox(height: 10),
          TextField(controller: _message, maxLines: 4, decoration: const InputDecoration(labelText: 'Message')),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _send, child: Text(_busy ? 'Sending…' : 'Send')),
        ]),
      ),
    );
  }
}

/// Calls the `delete_my_account` RPC. It returns 'deleted', or 'requested' for
/// institute owners, admins, mentors and paying users (the team deletes those within 7 days).
class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog();
  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  final _confirm = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() => _busy = true);
    try {
      final res = await supa.rpc('delete_my_account');
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      if (res == 'requested') {
        showToast(messenger, 'Deletion requested. Our team will delete your account and data within 7 days.');
      } else {
        showToast(messenger, 'Your account has been deleted');
        await supa.auth.signOut();
      }
    } catch (e) {
      if (mounted) {
        toast(context, errMsg(e), error: true);
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Delete account'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('This permanently deletes your Nextute account and your data: profile, enquiries, reviews, saved institutes, '
            'institute memberships and test results. This cannot be undone.'),
        const SizedBox(height: 8),
        const Text('Accounts that own an institute listing or have a paid course are deleted by our team within 7 days, '
            'as we must keep payment records.', style: TextStyle(color: Brand.muted, fontSize: 13)),
        const SizedBox(height: 12),
        TextField(
          controller: _confirm,
          decoration: const InputDecoration(labelText: 'Type DELETE to confirm'),
          onChanged: (_) => setState(() {}),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Brand.red),
          onPressed: _confirm.text == 'DELETE' && !_busy ? _delete : null,
          child: Text(_busy ? 'Deleting…' : 'Delete my account'),
        ),
      ],
    );
  }
}
