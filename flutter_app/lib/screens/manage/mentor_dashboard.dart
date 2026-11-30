import 'dart:math';

import 'package:flutter/material.dart';

import '../../supa.dart';
import '../../theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import 'course_content_manager.dart';

String planName(String? p) => p == 'group' ? 'Group' : 'One-on-one';

/// mentor_logins comes back as an object (one-to-one) or a list, depending on the relation.
String? mentorLoginEmail(Map m) {
  final l = m['mentor_logins'];
  if (l is Map) return l['email'] as String?;
  if (l is List && l.isNotEmpty) return (l.first as Map)['email'] as String?;
  return null;
}

/// Mentor dashboard (MentorDash.jsx): overview, students, sessions, my courses, profile.
class MentorDashboard extends StatefulWidget {
  const MentorDashboard({super.key});
  @override
  State<MentorDashboard> createState() => _MentorDashboardState();
}

class _MentorDashboardState extends State<MentorDashboard> {
  late Future<Map<String, dynamic>?> _f = _load();
  Future<Map<String, dynamic>?> _load() => supa.from('mentors').select().eq('user_id', supa.auth.currentUser!.id).maybeSingle();

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
        future: _f,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          final m = snap.data;
          if (m == null) {
            return Scaffold(
              appBar: AppBar(title: const Text('Mentor dashboard')),
              body: ListView(children: [
                Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFFDF3E1), borderRadius: BorderRadius.circular(12)),
                  child: Text(
                    "Your mentor profile isn't linked yet. Ask the Nextute team to add you as a mentor with this email (${supa.auth.currentUser?.email}); it links automatically the next time you log in.",
                    style: const TextStyle(color: Color(0xFF8A5A12)),
                  ),
                ),
                const SizedBox(height: 400, child: _MyCourses()),
              ]),
            );
          }
          return DefaultTabController(
            length: 5,
            child: Scaffold(
              appBar: AppBar(
                title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${m['name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                  Text([m['degree'], m['college']].where((e) => e != null).join(' · '), style: const TextStyle(fontSize: 12, color: Brand.muted)),
                ]),
                bottom: const TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
                  Tab(text: 'Overview'),
                  Tab(text: 'Students'),
                  Tab(text: 'Sessions'),
                  Tab(text: 'My courses'),
                  Tab(text: 'My profile'),
                ]),
              ),
              body: TabBarView(children: [
                _Overview(m: m),
                _Students(m: m),
                _Sessions(m: m),
                const _MyCourses(),
                _ProfileTab(m: m, onSaved: () => setState(() => _f = _load())),
              ]),
            ),
          );
        },
      );
}

Future<List<Map<String, dynamic>>> _subs(String mentorId) => supa
    .from('mentorship_subscriptions')
    .select()
    .eq('mentor_id', mentorId)
    .inFilter('status', ['active', 'expired'])
    .order('created_at', ascending: false);

bool _live(Map s) => s['status'] == 'active' && (DateTime.tryParse('${s['ends_at']}')?.isAfter(DateTime.now()) ?? false);

class _Overview extends StatelessWidget {
  const _Overview({required this.m});
  final Map<String, dynamic> m;

  Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)> _load() async {
    final subs = await _subs(m['id'] as String);
    final sess = await supa
        .from('mentorship_sessions')
        .select()
        .eq('mentor_id', m['id'])
        .gte('starts_at', DateTime.now().subtract(const Duration(hours: 1)).toUtc().toIso8601String())
        .neq('status', 'cancelled')
        .order('starts_at')
        .limit(8);
    return (subs, sess);
  }

  @override
  Widget build(BuildContext context) => AsyncView(
        future: _load(),
        builder: (data) {
          final (subs, sess) = data;
          final active = subs.where(_live).toList();
          final expiring = active.where((s) => DateTime.parse('${s['ends_at']}').difference(DateTime.now()).inDays < 7).length;
          final ctl = DefaultTabController.of(context);
          return ListView(padding: const EdgeInsets.all(16), children: [
            StatGrid([
              StatTile('Active 1:1 students', active.where((s) => s['plan'] == 'one_on_one').length, onTap: () => ctl.animateTo(1)),
              StatTile('Group students', active.where((s) => s['plan'] == 'group').length, onTap: () => ctl.animateTo(1)),
              StatTile('Upcoming sessions', sess.length, onTap: () => ctl.animateTo(2)),
              StatTile('Renewals due (7 days)', expiring),
            ]),
            const SectionTitle('Upcoming sessions'),
            if (sess.isEmpty) const Text('No sessions scheduled. Plan your next session for your students.', style: TextStyle(color: Brand.muted)),
            ...sess.map((x) => RowCard(
                  title: '${x['title']}',
                  lines: ['${x['kind'] == 'group' ? 'Group session' : '1:1 session'} · ${fmtDateTime(x['starts_at'])}'],
                  trailing: x['meeting_url'] != null ? FilledButton(onPressed: () => openUrl('${x['meeting_url']}'), child: const Text('Join')) : null,
                )),
          ]);
        },
      );
}

class _Students extends StatefulWidget {
  const _Students({required this.m});
  final Map<String, dynamic> m;
  @override
  State<_Students> createState() => _StudentsState();
}

class _StudentsState extends State<_Students> {
  late final Future<List<Map<String, dynamic>>> _f = _subs(widget.m['id'] as String);
  String _plan = '';

  @override
  Widget build(BuildContext context) => AsyncView<List<Map<String, dynamic>>>(
        future: _f,
        builder: (all) {
          if (all.isEmpty) return const EmptyState(icon: Icons.people_outline, title: 'No students yet', body: 'Students who buy your mentorship appear here.');
          final list = all.where((s) => _plan.isEmpty || s['plan'] == _plan).toList();
          return ListView(padding: const EdgeInsets.all(16), children: [
            SegmentedButton<String>(
              segments: const [ButtonSegment(value: '', label: Text('All')), ButtonSegment(value: 'one_on_one', label: Text('1:1')), ButtonSegment(value: 'group', label: Text('Group'))],
              selected: {_plan},
              onSelectionChanged: (s) => setState(() => _plan = s.first),
            ),
            const SizedBox(height: 12),
            ...list.map((s) {
              final live = _live(s);
              final p = '${s['student_phone'] ?? ''}'.replaceAll(RegExp(r'\D'), '');
              final p10 = p.length > 10 ? p.substring(p.length - 10) : p;
              return RowCard(
                title: '${s['student_name'] ?? 'Student'}',
                lines: [
                  [planName(s['plan'] as String?), s['class_level']].where((e) => e != null).join(' · '),
                  if (s['goal'] != null) '"${s['goal']}"',
                  [s['student_phone'], s['student_email']].where((e) => e != null).join(' · '),
                ],
                trailing: StatusPill(live ? 'Till ${fmtDate(s['ends_at'])}' : 'Expired', tone: live ? 'green' : 'red'),
                below: p10.isEmpty
                    ? null
                    : Wrap(spacing: 8, children: [
                        OutlinedButton.icon(onPressed: () => openUrl('tel:$p10'), icon: const Icon(Icons.call), label: const Text('Call')),
                        OutlinedButton(onPressed: () => openUrl('https://wa.me/91$p10'), child: const Text('WhatsApp')),
                      ]),
              );
            }),
          ]);
        },
      );
}

class _Sessions extends StatefulWidget {
  const _Sessions({required this.m});
  final Map<String, dynamic> m;
  @override
  State<_Sessions> createState() => _SessionsState();
}

class _SessionsState extends State<_Sessions> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => supa
      .from('mentorship_sessions')
      .select('*, mentorship_subscriptions(student_name)')
      .eq('mentor_id', widget.m['id'])
      .order('starts_at', ascending: false)
      .limit(200);
  void _reload() => setState(() => _f = _load());

  Future<void> _upd(Map x, Map<String, dynamic> patch) async {
    try {
      await supa.from('mentorship_sessions').update(patch).eq('id', x['id']);
      _reload();
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
  }

  Future<void> _edit([Map<String, dynamic>? item]) async {
    final subs = (await _subs(widget.m['id'] as String)).where((s) => s['status'] == 'active').toList();
    if (!mounted) return;
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => _SessionForm(m: widget.m, subs: subs, item: item)));
    if (ok == true) _reload();
  }

  Widget _row(Map<String, dynamic> x) {
    final st = '${x['status'] ?? 'planned'}';
    return RowCard(
      title: '${x['title']}',
      lines: [
        '${fmtDateTime(x['starts_at'])} · ${x['duration_min']} min',
        x['kind'] == 'group' ? 'Group' : '1:1 · ${(x['mentorship_subscriptions'] ?? {})['student_name'] ?? ''}',
        if (x['notes'] != null) '${x['notes']}',
      ],
      trailing: st != 'planned' ? StatusPill(st, tone: st == 'done' ? 'green' : 'red') : null,
      below: Wrap(spacing: 4, children: [
        if (x['meeting_url'] != null) TextButton.icon(onPressed: () => openUrl('${x['meeting_url']}'), icon: const Icon(Icons.videocam_outlined), label: const Text('Join')),
        if (st == 'planned') TextButton.icon(onPressed: () => _upd(x, {'status': 'done'}), icon: const Icon(Icons.check), label: const Text('Done')),
        if (st == 'planned') TextButton(onPressed: () => _upd(x, {'status': 'cancelled'}), child: const Text('Cancel')),
        IconButton(icon: const Icon(Icons.edit_outlined), tooltip: 'Edit', onPressed: () => _edit(x)),
        IconButton(
          icon: const Icon(Icons.delete_outline),
          tooltip: 'Delete',
          onPressed: () async {
            if (!await confirm(context, 'Delete this session?')) return;
            try {
              await supa.from('mentorship_sessions').delete().eq('id', x['id']);
              _reload();
            } catch (e) {
              if (mounted) toast(context, errMsg(e), error: true);
            }
          },
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add), label: const Text('Schedule session')),
        body: AsyncView<List<Map<String, dynamic>>>(
          future: _f,
          onRetry: _reload,
          builder: (all) {
            final now = DateTime.now();
            bool isUp(Map x) => DateTime.parse('${x['starts_at']}').add(Duration(minutes: (x['duration_min'] as num? ?? 60).toInt())).isAfter(now);
            final upcoming = all.where(isUp).toList().reversed.toList();
            final past = all.where((x) => !isUp(x)).take(30).toList();
            return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 90), children: [
              const SectionTitle('Upcoming'),
              if (upcoming.isEmpty) const Text('Nothing scheduled.', style: TextStyle(color: Brand.muted)),
              ...upcoming.map(_row),
              if (past.isNotEmpty) ...[const SectionTitle('Past'), ...past.map(_row)],
            ]);
          },
        ),
      );
}

class _SessionForm extends StatefulWidget {
  const _SessionForm({required this.m, required this.subs, this.item});
  final Map<String, dynamic> m;
  final List<Map<String, dynamic>> subs;
  final Map<String, dynamic>? item;
  @override
  State<_SessionForm> createState() => _SessionFormState();
}

class _SessionFormState extends State<_SessionForm> {
  final _key = GlobalKey<FormState>();
  late final i = widget.item ?? {};
  late String _kind = '${i['kind'] ?? 'one_on_one'}';
  late String? _sub = i['subscription_id'] as String?;
  late final _title = TextEditingController(text: '${i['title'] ?? 'Mentorship session'}');
  late final _dur = TextEditingController(text: '${i['duration_min'] ?? 60}');
  late final _url = TextEditingController(text: '${i['meeting_url'] ?? ''}');
  late final _notes = TextEditingController(text: '${i['notes'] ?? ''}');
  late DateTime? _at = parseLocal(i['starts_at']) ??
      () {
        final d = DateTime.now().add(const Duration(days: 1));
        return DateTime(d.year, d.month, d.day, 18);
      }();
  bool _busy = false;

  Future<void> _save() async {
    if (!_key.currentState!.validate() || _at == null) return;
    if (_kind == 'one_on_one' && _sub == null) return toast(context, 'Choose the student', error: true);
    setState(() => _busy = true);
    final row = {
      'mentor_id': widget.m['id'],
      'kind': _kind,
      'subscription_id': _kind == 'one_on_one' ? _sub : null,
      'title': _title.text.trim(),
      'starts_at': toIso(_at),
      'duration_min': int.tryParse(_dur.text) ?? 60,
      'meeting_url': nullIfEmpty(_url.text),
      'notes': nullIfEmpty(_notes.text),
    };
    try {
      if (widget.item?['id'] != null) {
        await supa.from('mentorship_sessions').update(row).eq('id', widget.item!['id']);
      } else {
        await supa.from('mentorship_sessions').insert(row);
      }
      if (!mounted) return;
      toast(context, 'Session saved. Students see it in My Learning.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toast(context, errMsg(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final oneOnOne = widget.subs.where((s) => s['plan'] == 'one_on_one').toList();
    return FormPage(
      title: widget.item?['id'] != null ? 'Edit session' : 'Schedule session',
      formKey: _key,
      busy: _busy,
      saveLabel: 'Save session',
      onSave: _save,
      children: [
        SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'one_on_one', label: Text('One-on-one')), ButtonSegment(value: 'group', label: Text('Group (all)'))],
          selected: {_kind},
          onSelectionChanged: (s) => setState(() => _kind = s.first),
        ),
        const SizedBox(height: 12),
        if (_kind == 'one_on_one')
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              value: oneOnOne.any((s) => s['id'] == _sub) ? _sub : null,
              decoration: const InputDecoration(labelText: 'Student'),
              items: oneOnOne.map((s) => DropdownMenuItem(value: s['id'] as String, child: Text('${s['student_name']} · ${s['student_phone'] ?? ''}'))).toList(),
              onChanged: (v) => setState(() => _sub = v),
            ),
          ),
        Fld(_title, 'Title', required: true),
        DateTimeFld(label: 'Date & time', value: _at, optional: false, onChanged: (v) => setState(() => _at = v)),
        Fld(_dur, 'Duration (min)', number: true),
        Fld(_url, 'Meeting link', hint: 'Google Meet / Zoom'),
        Fld(_notes, 'Notes for students', lines: 2),
      ],
    );
  }
}

class _MyCourses extends StatelessWidget {
  const _MyCourses();
  @override
  Widget build(BuildContext context) => AsyncView<List<Map<String, dynamic>>>(
        future: supa.from('course_mentors').select('course_slug, courses(title, batch_start, is_active)').eq('mentor_id', supa.auth.currentUser!.id),
        builder: (rows) => rows.isEmpty
            ? const EmptyState(icon: Icons.play_circle_outline, title: 'No courses assigned yet', body: 'When Nextute assigns you to a course, you can upload its lectures, notes and tests here.')
            : ListView(
                padding: const EdgeInsets.all(16),
                children: rows.map((c) {
                  final course = (c['courses'] ?? {}) as Map;
                  return RowCard(
                    leading: const Icon(Icons.play_circle_fill, color: Brand.teal, size: 32),
                    title: '${course['title'] ?? c['course_slug']}',
                    lines: [if (course['batch_start'] != null) 'Starts ${course['batch_start']}'],
                    trailing: const Text('Manage', style: TextStyle(color: Brand.teal, fontWeight: FontWeight.w700)),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CourseContentManager(slug: '${c['course_slug']}', title: course['title'] as String?))),
                  );
                }).toList(),
              ),
      );
}

class _ProfileTab extends StatelessWidget {
  const _ProfileTab({required this.m, required this.onSaved});
  final Map<String, dynamic> m;
  final VoidCallback onSaved;
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: ListTile(
            leading: CircleAvatar(backgroundImage: m['photo_url'] != null ? NetworkImage('${m['photo_url']}') : null, child: m['photo_url'] == null ? const Icon(Icons.person) : null),
            title: Text('${m['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text([m['exam'], m['achievement']].where((e) => e != null).join(' · ')),
            trailing: const Icon(Icons.edit),
            onTap: () async {
              final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => MentorFormPage(mentor: m, admin: false)));
              if (ok == true) onSaved();
            },
          ),
        ),
        const SizedBox(height: 12),
        Text('Prices and plans are managed by Nextute: one-on-one ${inr(m['price_one_on_one'] as num?)}, group ${inr(m['price_group'] as num?)} ${m['duration_label'] ?? ''}.',
            style: const TextStyle(color: Brand.muted)),
      ]);
}

/// Mentor profile form. Mentor edits own profile; admin also edits plans, pricing, login email and visibility.
class MentorFormPage extends StatefulWidget {
  const MentorFormPage({super.key, this.mentor, required this.admin});
  final Map<String, dynamic>? mentor;
  final bool admin;
  @override
  State<MentorFormPage> createState() => _MentorFormPageState();
}

class _MentorFormPageState extends State<MentorFormPage> {
  final _key = GlobalKey<FormState>();
  late final m = widget.mentor ?? {};
  late final c = <String, TextEditingController>{
    'name': TextEditingController(text: '${m['name'] ?? ''}'),
    'college': TextEditingController(text: '${m['college'] ?? ''}'),
    'degree': TextEditingController(text: '${m['degree'] ?? ''}'),
    'achievement': TextEditingController(text: '${m['achievement'] ?? ''}'),
    'subjects': TextEditingController(text: arrToList(m['subjects'])),
    'languages': TextEditingController(text: m['languages'] == null ? 'Hindi, English' : arrToList(m['languages'])),
    'bio': TextEditingController(text: '${m['bio'] ?? ''}'),
    'highlights': TextEditingController(text: strList(m['highlights']).join('\n')),
    'experience': TextEditingController(text: '${m['experience'] ?? ''}'),
    'price_one_on_one': TextEditingController(text: '${m['price_one_on_one'] ?? 999}'),
    'price_group': TextEditingController(text: '${m['price_group'] ?? 349}'),
    'one_on_one_sessions': TextEditingController(text: '${m['one_on_one_sessions'] ?? 4}'),
    'group_sessions': TextEditingController(text: '${m['group_sessions'] ?? 4}'),
    'group_size': TextEditingController(text: '${m['group_size'] ?? 15}'),
    'duration_days': TextEditingController(text: '${m['duration_days'] ?? 30}'),
    'duration_label': TextEditingController(text: '${m['duration_label'] ?? 'per month'}'),
    'sort_order': TextEditingController(text: '${m['sort_order'] ?? 0}'),
    'login_email': TextEditingController(text: mentorLoginEmail(m) ?? ''),
    'play_product_one_on_one': TextEditingController(text: '${m['play_product_one_on_one'] ?? ''}'),
    'play_product_group': TextEditingController(text: '${m['play_product_group'] ?? ''}'),
  };
  late String _exam = '${m['exam'] ?? 'JEE'}';
  late String? _photo = m['photo_url'] as String?;
  late bool _oneOnOne = m['offers_one_on_one'] as bool? ?? true;
  late bool _group = m['offers_group'] as bool? ?? true;
  late bool _active = m['is_active'] as bool? ?? true;
  bool _busy = false, _up = false;

  int _n(String k, [int d = 0]) => int.tryParse(c[k]!.text.trim()) ?? d;

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    setState(() => _busy = true);
    final row = <String, dynamic>{
      'name': c['name']!.text.trim(),
      'photo_url': _photo,
      'college': nullIfEmpty(c['college']!.text),
      'degree': nullIfEmpty(c['degree']!.text),
      'exam': _exam,
      'achievement': nullIfEmpty(c['achievement']!.text),
      'subjects': listToArr(c['subjects']!.text),
      'languages': listToArr(c['languages']!.text),
      'bio': nullIfEmpty(c['bio']!.text),
      'highlights': c['highlights']!.text.split('\n').map((x) => x.trim()).where((x) => x.isNotEmpty).toList(),
      'experience': nullIfEmpty(c['experience']!.text),
    };
    if (widget.admin) {
      row.addAll({
        'price_one_on_one': _n('price_one_on_one'),
        'price_group': _n('price_group'),
        'duration_days': _n('duration_days', 30),
        'duration_label': c['duration_label']!.text.trim().isEmpty ? 'per month' : c['duration_label']!.text.trim(),
        'one_on_one_sessions': _n('one_on_one_sessions'),
        'group_sessions': _n('group_sessions'),
        'group_size': _n('group_size'),
        'offers_one_on_one': _oneOnOne,
        'offers_group': _group,
        'is_active': _active,
        'sort_order': _n('sort_order'),
      });
      for (final k in ['play_product_one_on_one', 'play_product_group']) {
        if (c[k]!.text.trim().isNotEmpty || m[k] != null) row[k] = nullIfEmpty(c[k]!.text);
      }
    }
    try {
      var id = m['id'];
      if (id != null) {
        await supa.from('mentors').update(row).eq('id', id);
      } else {
        final rnd = Random().nextInt(1 << 20).toRadixString(36);
        final d = await supa.from('mentors').insert({...row, 'slug': '${slugify(row['name'] as String)}-$rnd'}).select().single();
        id = d['id'];
      }
      if (widget.admin) {
        final email = c['login_email']!.text.trim().toLowerCase();
        if (email.isNotEmpty) {
          await supa.from('mentor_logins').upsert({'mentor_id': id, 'email': email});
        } else if (mentorLoginEmail(m) != null) {
          await supa.from('mentor_logins').delete().eq('mentor_id', id);
        }
      }
      if (!mounted) return;
      toast(context, widget.admin ? 'Mentor saved' : 'Profile updated');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toast(context, errMsg(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) => FormPage(
        title: widget.admin ? (m['id'] != null ? 'Edit mentor' : 'Add mentor') : 'My profile',
        formKey: _key,
        busy: _busy || _up,
        onSave: _save,
        children: [
          Row(children: [
            CircleAvatar(radius: 32, backgroundImage: _photo != null ? NetworkImage(_photo!) : null, child: _photo == null ? const Icon(Icons.person) : null),
            const SizedBox(width: 12),
            OutlinedButton(
              onPressed: _up
                  ? null
                  : () async {
                      setState(() => _up = true);
                      final url = await pickAndUploadImage(context);
                      if (mounted) setState(() { _up = false; if (url != null) _photo = url; });
                    },
              child: Text(_up ? 'Uploading…' : 'Upload photo'),
            ),
          ]),
          const SizedBox(height: 16),
          Fld(c['name']!, 'Mentor name', required: true),
          Fld(c['college']!, 'College', hint: 'IIT Patna / AIIMS Delhi'),
          Fld(c['degree']!, 'Degree / branch', hint: 'B.Tech CSE / MBBS'),
          DropFld(label: 'Mentor for', value: _exam, items: const ['JEE', 'NEET', 'Boards', 'Other'], onChanged: (v) => setState(() => _exam = v)),
          Fld(c['achievement']!, 'Achievement', hint: 'e.g. JEE Adv AIR 1203'),
          Fld(c['subjects']!, 'Subjects', hint: 'Comma separated'),
          Fld(c['languages']!, 'Languages', hint: 'Comma separated'),
          Fld(c['bio']!, 'About the mentor', lines: 4),
          Fld(c['highlights']!, 'Highlights', hint: 'One per line', lines: 3),
          Fld(c['experience']!, 'Mentoring experience', lines: 2),
          if (widget.admin) ...[
            const SectionTitle('Plans & pricing'),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Offers one-on-one'), value: _oneOnOne, onChanged: (v) => setState(() => _oneOnOne = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Offers group'), value: _group, onChanged: (v) => setState(() => _group = v)),
            Row(children: [
              Expanded(child: Fld(c['price_one_on_one']!, '1:1 price (₹)', number: true)),
              const SizedBox(width: 10),
              Expanded(child: Fld(c['price_group']!, 'Group price (₹)', number: true)),
            ]),
            Row(children: [
              Expanded(child: Fld(c['one_on_one_sessions']!, '1:1 sessions', number: true)),
              const SizedBox(width: 10),
              Expanded(child: Fld(c['group_sessions']!, 'Group sessions', number: true)),
            ]),
            Fld(c['group_size']!, 'Group size (max students)', number: true),
            Row(children: [
              Expanded(child: Fld(c['duration_days']!, 'Duration (days)', number: true)),
              const SizedBox(width: 10),
              Expanded(child: Fld(c['duration_label']!, 'Duration label')),
            ]),
            Fld(c['sort_order']!, 'Display order', hint: 'Lower shows first', number: true),
            const SectionTitle('Google Play product IDs'),
            Fld(c['play_product_one_on_one']!, '1:1 plan product ID', hint: 'e.g. mentor_rahul_1on1 (create it in Play Console with the same price)'),
            Fld(c['play_product_group']!, 'Group plan product ID', hint: 'e.g. mentor_rahul_group'),
            const SectionTitle('Mentor login'),
            Fld(c['login_email']!, "Mentor's login email", hint: 'When the mentor signs up or logs in with this email, they get the mentor dashboard'),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Visible to students'), value: _active, onChanged: (v) => setState(() => _active = v)),
          ],
        ],
      );
}
