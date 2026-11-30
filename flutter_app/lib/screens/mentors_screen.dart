import 'package:flutter/material.dart';

import '../profile_service.dart';
import '../supa.dart';
import '../theme.dart';
import '../widgets/async_view.dart';
import '../widgets/common.dart';
import '../widgets/checkout_sheet.dart';
import '../widgets/institute_card.dart' show Pill;

/// Mentors list and detail with plans (bought via Google Play / Razorpay user choice),
/// plus a free "talk to a mentor" request (mentorship_requests).
class MentorsScreen extends StatefulWidget {
  const MentorsScreen({super.key});
  @override
  State<MentorsScreen> createState() => _MentorsScreenState();
}

class _MentorsScreenState extends State<MentorsScreen> {
  late Future<(List<Map<String, dynamic>>, Set<String>)> _f = _load();

  Future<(List<Map<String, dynamic>>, Set<String>)> _load() async {
    final mentors = await supa.from('mentors').select().eq('is_active', true).order('sort_order').order('created_at');
    final subs = await supa.from('mentorship_subscriptions').select('mentor_id,status,ends_at').eq('user_id', supa.auth.currentUser!.id).eq('status', 'active');
    return (mentors, subs.map((s) => '${s['mentor_id']}').toSet());
  }

  Future<void> _refresh() async {
    setState(() => _f = _load());
    await _f;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Mentors', style: TextStyle(fontWeight: FontWeight.w800))),
        body: RefreshIndicator(
          onRefresh: _refresh,
          child: AsyncView(
            future: _f,
            onRetry: _refresh,
            builder: (data) {
              final (mentors, mine) = data;
              return ListView(padding: const EdgeInsets.all(16), children: [
                Card(
                  color: Brand.navy,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Get guided by toppers', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      const Text('Mentors from IITs, AIIMS and top colleges help you plan, revise and stay on track.', style: TextStyle(color: Colors.white70)),
                      const SizedBox(height: 12),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: Brand.green),
                        onPressed: () => showModalBottomSheet(context: context, isScrollControlled: true, builder: (_) => const MentorshipRequestSheet()),
                        child: const Text('Request a free call'),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 16),
                if (mentors.isEmpty) const EmptyState(icon: Icons.people_outline, title: 'Mentors coming soon'),
                ...mentors.map((m) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _MentorCard(m: m, isMine: mine.contains('${m['id']}')),
                    )),
              ]);
            },
          ),
        ),
      );
}

class _Avatar extends StatelessWidget {
  const _Avatar(this.m, {this.size = 56});
  final Map<String, dynamic> m;
  final double size;
  @override
  Widget build(BuildContext context) {
    final photo = m['photo_url'] as String?;
    final initial = '${m['name'] ?? '?'}'.trim().isEmpty ? '?' : '${m['name']}'.trim()[0];
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: Brand.tealBg,
      foregroundImage: photo != null && photo.isNotEmpty ? NetworkImage(photo) : null,
      child: Text(initial, style: TextStyle(color: Brand.teal, fontWeight: FontWeight.w800, fontSize: size / 2.6)),
    );
  }
}

class _MentorCard extends StatelessWidget {
  const _MentorCard({required this.m, required this.isMine});
  final Map<String, dynamic> m;
  final bool isMine;

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MentorDetailScreen(m: m, isMine: isMine))),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _Avatar(m),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text('${m['name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                    if (isMine) const StatusPill('Your mentor', tone: 'green'),
                  ]),
                  Text([m['degree'], m['college']].where((e) => e != null).join(', '), style: const TextStyle(color: Brand.muted)),
                  if (m['achievement'] != null) ...[const SizedBox(height: 4), Text('🏆 ${m['achievement']}', style: const TextStyle(fontWeight: FontWeight.w600))],
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    if (m['exam'] != null) Pill('${m['exam']}', tone: Brand.tealBg, text: Brand.teal),
                    ...strList(m['subjects']).take(3).map((s) => Pill(s)),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      );
}

class MentorDetailScreen extends StatelessWidget {
  const MentorDetailScreen({super.key, required this.m, required this.isMine});
  final Map<String, dynamic> m;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final highlights = strList(m['highlights']);
    final langs = strList(m['languages']);
    return Scaffold(
      appBar: AppBar(),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Center(child: _Avatar(m, size: 96)),
        const SizedBox(height: 12),
        Text('${m['name']}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        Text([m['degree'], m['college']].where((e) => e != null).join(', '), textAlign: TextAlign.center, style: const TextStyle(color: Brand.muted)),
        if (m['achievement'] != null) ...[
          const SizedBox(height: 8),
          Text('🏆 ${m['achievement']}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
        if (isMine) ...[const SizedBox(height: 10), const Center(child: StatusPill('Your mentor — active plan', tone: 'green'))],
        if (m['bio'] != null) ...[const SectionTitle('About'), Text('${m['bio']}')],
        if (m['experience'] != null) ...[const SectionTitle('Experience'), Text('${m['experience']}')],
        if (highlights.isNotEmpty) ...[
          const SectionTitle('What you get'),
          ...highlights.map((h) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.check_circle, color: Brand.green, size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text(h)),
                ]),
              )),
        ],
        if (strList(m['subjects']).isNotEmpty || langs.isNotEmpty) ...[
          const SectionTitle('Subjects & languages'),
          Wrap(spacing: 6, runSpacing: 6, children: [
            ...strList(m['subjects']).map((s) => Pill(s, tone: Brand.tealBg, text: Brand.teal)),
            ...langs.map((s) => Pill(s)),
          ]),
        ],
        const SectionTitle('Plans'),
        if (m['offers_one_on_one'] == true)
          _PlanCard(
            m: m,
            plan: 'one_on_one',
            name: 'One-on-one',
            price: m['price_one_on_one'] as num? ?? 0,
            detail: '${m['one_on_one_sessions'] ?? 4} personal sessions ${m['duration_label'] ?? 'per month'}',
            productId: m['play_product_one_on_one'] as String?,
            renew: isMine,
          ),
        if (m['offers_group'] == true)
          _PlanCard(
            m: m,
            plan: 'group',
            name: 'Group',
            price: m['price_group'] as num? ?? 0,
            detail: '${m['group_sessions'] ?? 4} group sessions ${m['duration_label'] ?? 'per month'} · max ${m['group_size'] ?? 15} students',
            productId: m['play_product_group'] as String?,
            renew: isMine,
          ),
        const SizedBox(height: 8),
        const Text('Not sure? Request a free call and our team will help you choose.', style: TextStyle(color: Brand.muted)),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: () => showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              builder: (_) => MentorshipRequestSheet(mentorName: '${m['name']}', exam: m['exam'] as String?),
            ),
            child: Text(isMine ? 'Message the Nextute team' : 'Request a call'),
          ),
        ),
      ),
    );
  }
}

/// Free mentorship enquiry → mentorship_requests (same table as the website form).
class MentorshipRequestSheet extends StatefulWidget {
  const MentorshipRequestSheet({super.key, this.mentorName, this.exam});
  final String? mentorName;
  final String? exam;
  @override
  State<MentorshipRequestSheet> createState() => _MentorshipRequestSheetState();
}

class _MentorshipRequestSheetState extends State<MentorshipRequestSheet> {
  final _name = TextEditingController(), _phone = TextEditingController(), _cls = TextEditingController();
  late final _exam = TextEditingController(text: widget.exam ?? '');
  late final _msg = TextEditingController(text: widget.mentorName != null ? 'I want guidance from ${widget.mentorName}.' : '');
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    loadMyProfile().then((p) {
      if (!mounted || p == null) return;
      _name.text = (p['full_name'] ?? '') as String;
      _phone.text = (p['phone'] ?? '') as String;
      _cls.text = (p['class_level'] ?? '') as String;
    });
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _cls, _exam, _msg]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    if (_name.text.trim().isEmpty || _phone.text.trim().length < 10) {
      toast(context, 'Please enter your name and a 10-digit phone number', error: true);
      return;
    }
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final user = supa.auth.currentUser!;
    try {
      await supa.from('mentorship_requests').insert({
        'user_id': user.id,
        'name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'email': user.email,
        'exam': _exam.text.trim(),
        'class_level': _cls.text.trim(),
        'message': _msg.text.trim(),
      });
      if (!mounted) return;
      Navigator.pop(context);
      showToast(messenger, 'Request sent! Our team will call you soon.');
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      showToast(messenger, errMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Talk to a mentor', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Free call. We\'ll understand your goal and suggest the right mentor.', style: TextStyle(color: Brand.muted)),
            const SizedBox(height: 16),
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Your name')),
            const SizedBox(height: 10),
            TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone')),
            const SizedBox(height: 10),
            TextField(controller: _exam, decoration: const InputDecoration(labelText: 'Target exam (JEE, NEET, BPSC…)')),
            const SizedBox(height: 10),
            TextField(controller: _cls, decoration: const InputDecoration(labelText: 'Class')),
            const SizedBox(height: 10),
            TextField(controller: _msg, maxLines: 3, decoration: const InputDecoration(labelText: 'What do you need help with?')),
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy ? null : _send, child: Text(_busy ? 'Sending…' : 'Send request')),
          ]),
        ),
      );
}


class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.m, required this.plan, required this.name, required this.price, required this.detail, required this.productId, required this.renew});
  final Map<String, dynamic> m;
  final String plan, name, detail;
  final num price;
  final String? productId;
  final bool renew;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(detail, style: const TextStyle(color: Brand.muted)),
                const SizedBox(height: 4),
                Text('${inr(price)} ${m['duration_label'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w900, color: Brand.teal)),
              ]),
            ),
            FilledButton(
              onPressed: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (_) => CheckoutSheet.mentorship(
                  title: '$name mentorship with ${m['name']}',
                  amount: price,
                  productId: productId,
                  mentorId: '${m['id']}',
                  plan: plan,
                ),
              ),
              child: Text(renew ? 'Renew' : 'Buy'),
            ),
          ]),
        ),
      );
}
