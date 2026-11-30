import 'package:flutter/material.dart';

import '../models/institute.dart';
import '../profile_service.dart';
import '../supa.dart';
import '../theme.dart';
import '../widgets/async_view.dart';
import '../widgets/institute_card.dart' show Pill;
import 'classroom_screen.dart';

/// Institute detail: listing, faculty, batches, results, reviews, shortlist and enquiry.
/// Phase 1 adds: join institute, write review (see InstituteDetail.jsx).
class InstituteDetailScreen extends StatefulWidget {
  const InstituteDetailScreen({super.key, required this.slug});
  final String slug;

  @override
  State<InstituteDetailScreen> createState() => _InstituteDetailScreenState();
}

class _Detail {
  _Detail(this.inst, this.reviews, this.saved, this.member);
  final Institute inst;
  final List<Map<String, dynamic>> reviews;
  bool saved;
  Map<String, dynamic>? member; // institute_members row for me (pending/approved/rejected)
}

class _InstituteDetailScreenState extends State<InstituteDetailScreen> {
  late Future<_Detail> _future = _load();

  Future<_Detail> _load() async {
    final row = await supa.from('institutes').select().eq('slug', widget.slug).maybeSingle();
    if (row == null) throw Exception('Institute not found');
    final inst = Institute(row);
    final reviews = await supa.from('reviews').select().eq('institute_id', inst.id).order('created_at', ascending: false);
    final uid = supa.auth.currentUser?.id;
    var saved = false;
    Map<String, dynamic>? member;
    if (uid != null) {
      final s = await supa.from('shortlists').select('institute_id').eq('institute_id', inst.id).eq('student_id', uid).maybeSingle();
      saved = s != null;
      member = await supa.from('institute_members').select().eq('institute_id', inst.id).eq('student_id', uid).maybeSingle();
    }
    // Counts a view (same RPC the website calls). Errors here should not block the screen.
    supa.rpc('increment_views', params: {'iid': inst.id}).catchError((_) => null);
    return _Detail(inst, reviews, saved, member);
  }

  Future<void> _toggleSave(_Detail d) async {
    final uid = supa.auth.currentUser!.id;
    try {
      if (d.saved) {
        await supa.from('shortlists').delete().eq('institute_id', d.inst.id).eq('student_id', uid);
      } else {
        await supa.from('shortlists').insert({'institute_id': d.inst.id, 'student_id': uid});
      }
      setState(() => d.saved = !d.saved);
      if (mounted) toast(context, d.saved ? 'Saved to your shortlist' : 'Removed from shortlist');
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: AsyncView<_Detail>(
        future: _future,
        onRetry: () => setState(() => _future = _load()),
        builder: (d) {
          final i = d.inst;
          return ListView(
            padding: const EdgeInsets.only(bottom: 100),
            children: [
              if (i.coverImage != null && i.coverImage!.isNotEmpty)
                AspectRatio(aspectRatio: 16 / 8, child: Image.network(i.coverImage!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(i.name, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800))),
                    if (i.isVerified) const Icon(Icons.verified, color: Brand.teal, semanticLabel: 'Verified by Nextute'),
                  ]),
                  if (i.place.isNotEmpty) Text(i.place, style: const TextStyle(color: Brand.muted)),
                  if (i.tagline != null) ...[const SizedBox(height: 8), Text(i.tagline!)],
                  const SizedBox(height: 12),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    ...i.exams.map((e) => Pill(e, tone: Brand.tealBg, text: Brand.teal)),
                    if (i.mode != null) Pill(i.mode!),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    if (i.reviewCount > 0) ...[
                      const Icon(Icons.star_rounded, color: Color(0xFFF5A623)),
                      Text(' ${i.rating.toStringAsFixed(1)} (${i.reviewCount} reviews)'),
                    ] else
                      const Text('New on Nextute', style: TextStyle(color: Brand.muted)),
                    const Spacer(),
                    if (i.feeLabel.isNotEmpty) Text(i.feeLabel, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  ]),
                  if (i.feeNote != null) Text(i.feeNote!, style: const TextStyle(color: Brand.muted, fontSize: 12)),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _toggleSave(d),
                        icon: Icon(d.saved ? Icons.bookmark : Icons.bookmark_border),
                        label: Text(d.saved ? 'Saved' : 'Shortlist'),
                      ),
                    ),
                    if (i.phone != null && i.phone!.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(onPressed: () => openUrl('tel:${i.phone}'), icon: const Icon(Icons.call), label: const Text('Call')),
                      ),
                    ],
                  ]),
                  const SizedBox(height: 8),
                  _JoinBox(d: d, onChanged: () => setState(() => _future = _load())),
                  _Section('About', i.description),
                  if (i.subjects.isNotEmpty) _ChipSection('Subjects', i.subjects),
                  if (i.classes.isNotEmpty) _ChipSection('Classes', i.classes),
                  if (i.facilities.isNotEmpty) _ChipSection('Facilities', i.facilities),
                  _Section('Timings', i.timings),
                  _Section('Address', i.address),
                  if (i.mapUrl != null && i.mapUrl!.isNotEmpty)
                    TextButton.icon(onPressed: () => openUrl(i.mapUrl!), icon: const Icon(Icons.map_outlined), label: const Text('Open in Maps')),
                  if (i.batches.isNotEmpty) ...[const _Heading('Batches'), _JsonList(i.batches)],
                  if (i.faculty.isNotEmpty) ...[const _Heading('Faculty'), _JsonList(i.faculty)],
                  if (i.results.isNotEmpty) ...[const _Heading('Results'), _JsonList(i.results)],
                  Row(children: [
                    const Expanded(child: _Heading('Reviews')),
                    TextButton.icon(
                      onPressed: () async {
                        final done = await showModalBottomSheet<bool>(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => _ReviewSheet(inst: i, existing: d.reviews.where((r) => r['student_id'] == supa.auth.currentUser?.id).firstOrNull),
                        );
                        if (done == true) setState(() => _future = _load());
                      },
                      icon: const Icon(Icons.rate_review_outlined),
                      label: const Text('Write review'),
                    ),
                  ]),
                  if (d.reviews.isEmpty)
                    const Text('No reviews yet.', style: TextStyle(color: Brand.muted))
                  else
                    ...d.reviews.map((r) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Row(children: [
                            Text('${r['student_name'] ?? 'Student'}'),
                            const SizedBox(width: 8),
                            ...List.generate(5, (k) => Icon(k < ((r['rating'] ?? 0) as num) ? Icons.star_rounded : Icons.star_border_rounded, size: 16, color: const Color(0xFFF5A623))),
                          ]),
                          subtitle: r['comment'] != null ? Text('${r['comment']}') : null,
                        )),
                ]),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: FutureBuilder<_Detail>(
        future: _future,
        builder: (context, snap) => snap.hasData
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton(
                    onPressed: () => showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => _EnquirySheet(inst: snap.data!.inst),
                    ),
                    child: const Text('Send enquiry'),
                  ),
                ),
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}

/// Batches, faculty and results are free-form JSON lists (JsonList on the website):
/// the first text value is the title, the rest are joined below it.
class _JsonList extends StatelessWidget {
  const _JsonList(this.items);
  final List<Map<String, dynamic>> items;
  @override
  Widget build(BuildContext context) => Column(
        children: items.map((m) {
          final vals = m.values.where((v) => v != null && '$v'.trim().isNotEmpty && v is! Map && v is! List).map((v) => '$v').toList();
          if (vals.isEmpty) return const SizedBox.shrink();
          return ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(vals.first, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: vals.length > 1 ? Text(vals.skip(1).join(' · ')) : null,
          );
        }).toList(),
      );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 6),
        child: Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.body);
  final String title;
  final String? body;
  @override
  Widget build(BuildContext context) {
    if (body == null || body!.trim().isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_Heading(title), Text(body!)]);
  }
}

class _ChipSection extends StatelessWidget {
  const _ChipSection(this.title, this.items);
  final String title;
  final List<String> items;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Heading(title),
        Wrap(spacing: 6, runSpacing: 6, children: items.map((e) => Pill(e)).toList()),
      ]);
}

/// Inserts a row into `queries`, the same fields as EnquireModal on the website.
class _EnquirySheet extends StatefulWidget {
  const _EnquirySheet({required this.inst});
  final Institute inst;
  @override
  State<_EnquirySheet> createState() => _EnquirySheetState();
}

class _EnquirySheetState extends State<_EnquirySheet> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _classLevel = TextEditingController();
  final _exam = TextEditingController();
  final _message = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    loadMyProfile().then((p) {
      if (p == null || !mounted) return;
      _name.text = (p['full_name'] ?? '') as String;
      _phone.text = (p['phone'] ?? '') as String;
      _classLevel.text = (p['class_level'] ?? '') as String;
    });
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _classLevel, _exam, _message]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    if (_name.text.trim().isEmpty || _phone.text.trim().isEmpty) {
      toast(context, 'Enter your name and mobile number', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final user = supa.auth.currentUser!;
      await supa.from('queries').insert({
        'institute_id': widget.inst.id,
        'student_id': user.id,
        'student_name': _name.text.trim(),
        'student_phone': _phone.text.trim(),
        'student_email': user.email,
        'class_level': _classLevel.text.trim(),
        'exam_interest': _exam.text.trim(),
        'message': _message.text.trim(),
      });
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      showToast(messenger, 'Enquiry sent. The institute will contact you soon.');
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
          Text('Enquire at ${widget.inst.name}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Your name')),
          const SizedBox(height: 10),
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile number')),
          const SizedBox(height: 10),
          TextField(controller: _classLevel, decoration: const InputDecoration(labelText: 'Class')),
          const SizedBox(height: 10),
          TextField(controller: _exam, decoration: const InputDecoration(labelText: 'Exam (e.g. JEE, NEET)')),
          const SizedBox(height: 10),
          TextField(controller: _message, maxLines: 3, decoration: const InputDecoration(labelText: 'Message (optional)')),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _send, child: Text(_busy ? 'Sending…' : 'Send enquiry')),
        ]),
      ),
    );
  }
}


/// Join this institute as a student (institute approves), or open its classroom once approved.
class _JoinBox extends StatelessWidget {
  const _JoinBox({required this.d, required this.onChanged});
  final _Detail d;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final m = d.member;
    final status = m?['status'] as String?;
    if (status == 'approved') {
      return FilledButton.icon(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ClassroomScreen(instituteId: d.inst.id, name: d.inst.name))),
        icon: const Icon(Icons.school_outlined),
        label: const Text('Open classroom'),
      );
    }
    if (status == 'pending') {
      return const Card(child: ListTile(leading: Icon(Icons.hourglass_top, color: Brand.teal), title: Text('Join request sent'), subtitle: Text('The institute will approve you soon.')));
    }
    return OutlinedButton.icon(
      onPressed: () async {
        final ok = await showModalBottomSheet<bool>(context: context, isScrollControlled: true, builder: (_) => _JoinSheet(inst: d.inst, retry: m));
        if (ok == true) onChanged();
      },
      icon: const Icon(Icons.group_add_outlined),
      label: Text(status == 'rejected' ? 'Request to join again' : 'I study here — join classroom'),
    );
  }
}

class _JoinSheet extends StatefulWidget {
  const _JoinSheet({required this.inst, this.retry});
  final Institute inst;
  final Map<String, dynamic>? retry;
  @override
  State<_JoinSheet> createState() => _JoinSheetState();
}

class _JoinSheetState extends State<_JoinSheet> {
  final _name = TextEditingController(), _phone = TextEditingController(), _cls = TextEditingController(),
      _batch = TextEditingController(), _msg = TextEditingController();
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
    for (final c in [_name, _phone, _cls, _batch, _msg]) {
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
      if (widget.retry != null) {
        await supa.from('institute_members').delete().eq('id', widget.retry!['id']);
      }
      await supa.from('institute_members').insert({
        'institute_id': widget.inst.id,
        'student_id': user.id,
        'student_name': _name.text.trim(),
        'student_phone': _phone.text.trim(),
        'student_email': user.email,
        'class_level': _cls.text.trim(),
        'batch': _batch.text.trim(),
        'message': _msg.text.trim(),
      });
      if (!mounted) return;
      Navigator.pop(context, true);
      showToast(messenger, 'Request sent to ${widget.inst.name}');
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
            Text('Join ${widget.inst.name}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Already a student here? Join to see the planner, notes, lectures and tests.', style: TextStyle(color: Brand.muted)),
            const SizedBox(height: 16),
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Your name')),
            const SizedBox(height: 10),
            TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone')),
            const SizedBox(height: 10),
            TextField(controller: _cls, decoration: const InputDecoration(labelText: 'Class')),
            const SizedBox(height: 10),
            TextField(controller: _batch, decoration: const InputDecoration(labelText: 'Batch (optional)')),
            const SizedBox(height: 10),
            TextField(controller: _msg, maxLines: 2, decoration: const InputDecoration(labelText: 'Message (optional)')),
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy ? null : _send, child: Text(_busy ? 'Sending…' : 'Send join request')),
          ]),
        ),
      );
}

class _ReviewSheet extends StatefulWidget {
  const _ReviewSheet({required this.inst, this.existing});
  final Institute inst;
  final Map<String, dynamic>? existing;
  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  late int _rating = ((widget.existing?['rating'] ?? 0) as num).toInt();
  late final _comment = TextEditingController(text: (widget.existing?['comment'] ?? '') as String);
  bool _busy = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_rating == 0) {
      toast(context, 'Please pick a star rating', error: true);
      return;
    }
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final p = await loadMyProfile();
      final row = {
        'institute_id': widget.inst.id,
        'student_id': supa.auth.currentUser!.id,
        'student_name': (p?['full_name'] ?? 'Student') as String,
        'rating': _rating,
        'comment': _comment.text.trim(),
      };
      if (widget.existing != null) {
        await supa.from('reviews').update({'rating': _rating, 'comment': row['comment']}).eq('id', widget.existing!['id']);
      } else {
        await supa.from('reviews').insert(row);
      }
      if (!mounted) return;
      Navigator.pop(context, true);
      showToast(messenger, 'Thanks for your review!');
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      showToast(messenger, errMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.existing != null ? 'Edit your review' : 'Review ${widget.inst.name}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(5, (k) => IconButton(
                onPressed: () => setState(() => _rating = k + 1),
                iconSize: 36,
                icon: Icon(k < _rating ? Icons.star_rounded : Icons.star_border_rounded, color: const Color(0xFFF5A623)),
                tooltip: '${k + 1} star',
              ))),
          const SizedBox(height: 8),
          TextField(controller: _comment, maxLines: 4, decoration: const InputDecoration(labelText: 'What was your experience?')),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Post review')),
        ]),
      );
}
