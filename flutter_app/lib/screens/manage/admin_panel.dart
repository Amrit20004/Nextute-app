import 'package:flutter/material.dart';

import '../../supa.dart';
import '../../theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../institute_detail_screen.dart';
import 'course_content_manager.dart';
import 'institute_dashboard.dart';
import 'mentor_dashboard.dart' show MentorFormPage, mentorLoginEmail, planName;

/// Nextute admin (Admin.jsx + AdminExtra.jsx).
class AdminPanel extends StatefulWidget {
  const AdminPanel({super.key});
  @override
  State<AdminPanel> createState() => _AdminPanelState();
}

class _AdminPanelState extends State<AdminPanel> {
  late Future<Map<String, dynamic>> _stats = _loadStats();
  Future<Map<String, dynamic>> _loadStats() async {
    final r = await supa.rpc('admin_stats');
    return r is Map ? Map<String, dynamic>.from(r) : {};
  }

  void _reloadStats() => setState(() => _stats = _loadStats());

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
        future: _stats,
        builder: (context, snap) {
          final s = snap.data ?? {};
          String badge(String label, Object? n) => (n is num && n > 0) ? '$label ($n)' : label;
          return DefaultTabController(
            length: 8,
            child: Scaffold(
              appBar: AppBar(
                title: const Text('Nextute Admin', style: TextStyle(fontWeight: FontWeight.w800)),
                bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
                  const Tab(text: 'Overview'),
                  Tab(text: badge('Institutes', s['pending'])),
                  const Tab(text: 'Mentors'),
                  const Tab(text: 'Mentorship sales'),
                  const Tab(text: 'Courses'),
                  Tab(text: badge('Call requests', s['mentorship_new'])),
                  const Tab(text: 'Users'),
                  Tab(text: badge('Support', s['tickets_open'])),
                ]),
              ),
              body: TabBarView(children: [
                _Overview(snap: snap, onRetry: _reloadStats),
                _Institutes(onChange: _reloadStats),
                const _Mentors(),
                const _Sales(),
                const _Courses(),
                _CallRequests(onChange: _reloadStats),
                const _Users(),
                _Support(onChange: _reloadStats),
              ]),
            ),
          );
        },
      );
}

class _Overview extends StatelessWidget {
  const _Overview({required this.snap, required this.onRetry});
  final AsyncSnapshot<Map<String, dynamic>> snap;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
    if (snap.hasError) return EmptyState(icon: Icons.error_outline, title: errMsg(snap.error!), action: OutlinedButton(onPressed: onRetry, child: const Text('Try again')));
    final s = snap.data!;
    final ctl = DefaultTabController.of(context);
    return RefreshIndicator(
      onRefresh: () async => onRetry(),
      child: ListView(padding: const EdgeInsets.all(16), children: [
        StatGrid([
          StatTile('Students', s['students'], onTap: () => ctl.animateTo(6)),
          StatTile('Live institutes', s['institutes'], note: (s['pending'] ?? 0) > 0 ? '${s['pending']} pending' : null, onTap: () => ctl.animateTo(1)),
          StatTile('Active mentors', s['mentors'] ?? 0, onTap: () => ctl.animateTo(2)),
          StatTile('Active mentorships', s['mentorship_active'] ?? 0, note: '${inr(s['mentorship_revenue'] as num? ?? 0)} revenue', onTap: () => ctl.animateTo(3)),
          StatTile('Paid enrolments', s['enrollments'], note: '${inr(s['course_revenue'] as num? ?? 0)} revenue', onTap: () => ctl.animateTo(4)),
          StatTile('Classroom students', s['members']),
          StatTile('Open tickets', s['tickets_open'] ?? 0, onTap: () => ctl.animateTo(7)),
        ]),
      ]),
    );
  }
}

/// Filter chips row used by several tabs.
class _Filter extends StatelessWidget {
  const _Filter({required this.values, required this.value, required this.onChanged, this.labels = const {}});
  final List<String> values;
  final String value;
  final ValueChanged<String> onChanged;
  final Map<String, String> labels;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: values
              .map((v) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(label: Text(labels[v] ?? v[0].toUpperCase() + v.substring(1)), selected: v == value, onSelected: (_) => onChanged(v)),
                  ))
              .toList(),
        ),
      );
}

Future<String?> _askText(BuildContext context, String title, {String initial = '', String? hint, int lines = 3}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true, maxLines: lines, decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
      ],
    ),
  );
}

String _p10(Object? phone) {
  final d = '${phone ?? ''}'.replaceAll(RegExp(r'\D'), '');
  return d.length > 10 ? d.substring(d.length - 10) : d;
}

// ---------------- Institutes ----------------
class _Institutes extends StatefulWidget {
  const _Institutes({required this.onChange});
  final VoidCallback onChange;
  @override
  State<_Institutes> createState() => _InstitutesState();
}

class _InstitutesState extends State<_Institutes> {
  String _filter = 'pending';
  late Future<List<Map<String, dynamic>>> _f = _load();

  Future<List<Map<String, dynamic>>> _load() {
    var q = supa.from('institutes').select('id,slug,name,area,city,status,is_verified,is_featured,contact_name,phone,email,created_at,rejection_reason,views,review_count');
    if (_filter != 'all') q = q.eq('status', _filter);
    return q.order('created_at', ascending: false);
  }

  void _reload() => setState(() => _f = _load());

  Future<void> _upd(Map i, Map<String, dynamic> patch, [String? msg]) async {
    try {
      await supa.from('institutes').update(patch).eq('id', i['id']);
      if (msg != null && mounted) toast(context, msg);
      _reload();
      widget.onChange();
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: _Filter(values: const ['pending', 'approved', 'rejected', 'all'], value: _filter, onChanged: (v) => setState(() { _filter = v; _f = _load(); })),
        ),
        Expanded(
          child: AsyncView<List<Map<String, dynamic>>>(
            future: _f,
            onRetry: _reload,
            builder: (rows) => rows.isEmpty
                ? EmptyState(icon: Icons.storefront_outlined, title: 'No $_filter institutes')
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: rows.map((i) {
                      final st = '${i['status']}';
                      return RowCard(
                        title: '${i['name']}',
                        lines: [
                          '${i['area']}, ${i['city']} · ${fmtDateTime(i['created_at'])}',
                          [i['contact_name'], i['phone'], i['email']].where((e) => e != null).join(' · '),
                          if (i['rejection_reason'] != null) 'Reason: ${i['rejection_reason']}',
                        ],
                        trailing: StatusPill(st, tone: statusTone(st)),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => InstituteDetailScreen(slug: '${i['slug']}'))),
                        below: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Wrap(spacing: 8, children: [
                            FilterChip(label: const Text('Verified'), selected: i['is_verified'] == true, onSelected: (v) => _upd(i, {'is_verified': v})),
                            FilterChip(label: const Text('Featured'), selected: i['is_featured'] == true, onSelected: (v) => _upd(i, {'is_featured': v})),
                          ]),
                          const SizedBox(height: 6),
                          Wrap(spacing: 6, runSpacing: 6, children: [
                            if (st != 'approved') FilledButton(onPressed: () => _upd(i, {'status': 'approved', 'rejection_reason': null}, '${i['name']} is now live'), child: const Text('Approve')),
                            if (st != 'rejected')
                              OutlinedButton(
                                onPressed: () async {
                                  final r = await _askText(context, 'Reject ${i['name']}', hint: 'Reason shown to the institute, e.g. Please add full address');
                                  if (r != null) _upd(i, {'status': 'rejected', 'rejection_reason': r.isEmpty ? null : r}, 'Listing rejected');
                                },
                                child: const Text('Reject'),
                              ),
                            OutlinedButton.icon(
                              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => InstituteDashboard(instituteId: '${i['id']}'))),
                              icon: const Icon(Icons.dashboard_outlined),
                              label: const Text('Dashboard'),
                            ),
                          ]),
                        ]),
                      );
                    }).toList(),
                  ),
          ),
        ),
      ]);
}

// ---------------- Mentors ----------------
class _Mentors extends StatefulWidget {
  const _Mentors();
  @override
  State<_Mentors> createState() => _MentorsState();
}

class _MentorsState extends State<_Mentors> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => supa.from('mentors').select('*, mentor_logins(email)').order('sort_order').order('created_at');
  void _reload() => setState(() => _f = _load());

  Future<void> _edit([Map<String, dynamic>? m]) async {
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => MentorFormPage(mentor: m, admin: true)));
    if (ok == true) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add), label: const Text('Add mentor')),
        body: AsyncView<List<Map<String, dynamic>>>(
          future: _f,
          onRetry: _reload,
          builder: (rows) => rows.isEmpty
              ? const EmptyState(icon: Icons.people_outline, title: 'No mentors yet', body: 'Add your first mentor; students see active mentors on the Mentors tab.')
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                  children: rows.map((m) {
                    final email = mentorLoginEmail(m);
                    return RowCard(
                      leading: CircleAvatar(backgroundImage: m['photo_url'] != null ? NetworkImage('${m['photo_url']}') : null, child: m['photo_url'] == null ? Text('${m['name']}'[0]) : null),
                      title: '${m['name']}',
                      lines: [
                        [m['exam'], m['college'], m['achievement']].where((e) => e != null).join(' · '),
                        [if (m['offers_one_on_one'] == true) '1:1 ${inr(m['price_one_on_one'] as num?)}', if (m['offers_group'] == true) 'Group ${inr(m['price_group'] as num?)}', m['duration_label']]
                            .where((e) => e != null)
                            .join(' · '),
                        email == null ? 'No login email' : '$email · ${m['user_id'] != null ? 'Linked' : 'Waiting for sign-up'}',
                      ],
                      trailing: Switch(
                        value: m['is_active'] == true,
                        onChanged: (v) async {
                          try {
                            await supa.from('mentors').update({'is_active': v}).eq('id', m['id']);
                            _reload();
                          } catch (e) {
                            if (context.mounted) toast(context, errMsg(e), error: true);
                          }
                        },
                      ),
                      onTap: () => _edit(m),
                    );
                  }).toList(),
                ),
        ),
      );
}

// ---------------- Mentorship sales ----------------
class _Sales extends StatefulWidget {
  const _Sales();
  @override
  State<_Sales> createState() => _SalesState();
}

class _SalesState extends State<_Sales> {
  String _status = 'active';
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() {
    var q = supa.from('mentorship_subscriptions').select('*, mentors(name)');
    if (_status != 'all') q = q.eq('status', _status);
    return q.order('created_at', ascending: false).limit(300);
  }

  void _reload() => setState(() => _f = _load());

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: _Filter(
            values: const ['active', 'expired', 'created', 'cancelled', 'all'],
            labels: const {'created': 'Unpaid'},
            value: _status,
            onChanged: (v) => setState(() { _status = v; _f = _load(); }),
          ),
        ),
        Expanded(
          child: AsyncView<List<Map<String, dynamic>>>(
            future: _f,
            onRetry: _reload,
            builder: (rows) {
              if (rows.isEmpty) return const EmptyState(icon: Icons.auto_awesome_outlined, title: 'No mentorship purchases here');
              final revenue = rows.where((s) => ['active', 'expired'].contains(s['status'])).fold<num>(0, (a, s) => a + (s['amount'] as num? ?? 0));
              return ListView(padding: const EdgeInsets.all(16), children: [
                if (revenue > 0) Text('Revenue in view: ${inr(revenue)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                ...rows.map((s) => RowCard(
                      title: '${s['student_name'] ?? 'Student'}',
                      lines: [
                        '${(s['mentors'] ?? {})['name'] ?? ''} · ${planName(s['plan'] as String?)} · ${inr(s['amount'] as num?)}',
                        [s['student_phone'], s['student_email']].where((e) => e != null).join(' · '),
                        s['starts_at'] != null ? 'Valid ${fmtDate(s['starts_at'])} – ${fmtDate(s['ends_at'])}' : 'Created ${fmtDateTime(s['created_at'])}',
                        if (s['razorpay_payment_id'] != null) '${s['razorpay_payment_id']}',
                        if (s['goal'] != null) '"${s['goal']}"',
                      ],
                      below: DropdownButton<String>(
                        value: ['created', 'active', 'expired', 'cancelled', 'failed'].contains(s['status']) ? s['status'] as String : 'created',
                        items: ['created', 'active', 'expired', 'cancelled', 'failed'].map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(),
                        onChanged: (v) async {
                          if (v == null) return;
                          try {
                            await supa.from('mentorship_subscriptions').update({'status': v}).eq('id', s['id']);
                            _reload();
                          } catch (e) {
                            if (context.mounted) toast(context, errMsg(e), error: true);
                          }
                        },
                      ),
                    )),
              ]);
            },
          ),
        ),
      ]);
}

// ---------------- Courses ----------------
class _Courses extends StatefulWidget {
  const _Courses();
  @override
  State<_Courses> createState() => _CoursesState();
}

class _CoursesState extends State<_Courses> {
  late Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)> _f = _load();
  Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)> _load() async {
    final c = await supa.from('courses').select().order('created_at', ascending: false);
    final e = await supa.from('course_enrollments').select('course_slug,amount').eq('status', 'paid');
    return (c, e);
  }

  void _reload() => setState(() => _f = _load());

  Future<void> _edit([Map<String, dynamic>? c]) async {
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => _CourseForm(course: c)));
    if (ok == true) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add), label: const Text('New course')),
        body: AsyncView(
          future: _f,
          onRetry: _reload,
          builder: (data) {
            final (courses, enr) = data;
            if (courses.isEmpty) return const EmptyState(icon: Icons.play_circle_outline, title: 'No courses');
            final stats = <String, (int, num)>{};
            for (final e in enr) {
              final k = '${e['course_slug']}';
              final cur = stats[k] ?? (0, 0);
              stats[k] = (cur.$1 + 1, cur.$2 + (e['amount'] as num? ?? 0));
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
              children: courses.map((c) {
                final st = stats[c['slug']] ?? (0, 0);
                return RowCard(
                  title: '${c['title']}',
                  lines: [
                    [c['exam'], if (c['batch_start'] != null) 'starts ${c['batch_start']}', c['mentor_name']].where((e) => e != null).join(' · '),
                    '${inr(c['price'] as num?)}${(c['original_price'] ?? 0) > (c['price'] ?? 0) ? ' (was ${inr(c['original_price'] as num?)})' : ''} · ${st.$1} enrolled · ${inr(st.$2)}',
                  ],
                  trailing: StatusPill(c['is_active'] == true ? 'Active' : 'Hidden', tone: c['is_active'] == true ? 'green' : 'gray'),
                  below: Wrap(spacing: 8, children: [
                    FilledButton.tonal(
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CourseContentManager(slug: '${c['slug']}', title: c['title'] as String?))),
                      child: const Text('Content'),
                    ),
                    OutlinedButton.icon(onPressed: () => _edit(c), icon: const Icon(Icons.edit_outlined), label: const Text('Edit')),
                  ]),
                );
              }).toList(),
            );
          },
        ),
      );
}

class _CourseForm extends StatefulWidget {
  const _CourseForm({this.course});
  final Map<String, dynamic>? course;
  @override
  State<_CourseForm> createState() => _CourseFormState();
}

class _CourseFormState extends State<_CourseForm> {
  final _key = GlobalKey<FormState>();
  late final c0 = widget.course ?? {};
  late final c = <String, TextEditingController>{
    for (final k in ['title', 'slug', 'price', 'original_price', 'mentor_name', 'mentor_photo', 'batch_start', 'duration_label', 'exam', 'language', 'description', 'play_product_id'])
      k: TextEditingController(text: '${c0[k] ?? ''}'),
    'highlights': TextEditingController(text: strList(c0['highlights']).join('\n')),
  };
  late String? _cover = c0['cover_image'] as String?;
  late bool _active = c0['is_active'] as bool? ?? true;
  List<Map<String, dynamic>> _mentors = [];
  Set<String> _assigned = {};
  bool _busy = false, _up = false;

  @override
  void initState() {
    super.initState();
    supa.from('mentors').select('id,name,user_id').not('user_id', 'is', null).order('name').then((r) {
      if (mounted) setState(() => _mentors = r);
    });
    if (c0['slug'] != null) {
      supa.from('course_mentors').select('mentor_id').eq('course_slug', c0['slug']).then((r) {
        if (mounted) setState(() => _assigned = r.map((x) => '${x['mentor_id']}').toSet());
      });
    }
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    setState(() => _busy = true);
    final row = <String, dynamic>{
      'title': c['title']!.text.trim(),
      'price': int.tryParse(c['price']!.text.trim()) ?? 0,
      'original_price': int.tryParse(c['original_price']!.text.trim()),
      'mentor_name': nullIfEmpty(c['mentor_name']!.text),
      'mentor_photo': nullIfEmpty(c['mentor_photo']!.text),
      'batch_start': nullIfEmpty(c['batch_start']!.text),
      'duration_label': nullIfEmpty(c['duration_label']!.text),
      'exam': nullIfEmpty(c['exam']!.text),
      'language': nullIfEmpty(c['language']!.text),
      'cover_image': _cover,
      'description': nullIfEmpty(c['description']!.text),
      'highlights': c['highlights']!.text.split('\n').map((x) => x.trim()).where((x) => x.isNotEmpty).toList(),
      'is_active': _active,
    };
    // Google Play product ID (only sent when used, so saving works before the payments migration)
    if (c['play_product_id']!.text.trim().isNotEmpty || c0['play_product_id'] != null) row['play_product_id'] = nullIfEmpty(c['play_product_id']!.text);
    try {
      var slug = c0['slug'] as String?;
      if (slug != null) {
        await supa.from('courses').update(row).eq('slug', slug);
      } else {
        slug = c['slug']!.text.trim().isEmpty ? slugify(row['title'] as String) : slugify(c['slug']!.text);
        await supa.from('courses').insert({...row, 'slug': slug});
      }
      final cur = await supa.from('course_mentors').select('mentor_id').eq('course_slug', slug);
      final have = cur.map((x) => '${x['mentor_id']}').toSet();
      final add = _assigned.difference(have);
      final rem = have.difference(_assigned);
      if (add.isNotEmpty) await supa.from('course_mentors').insert(add.map((m) => {'course_slug': slug, 'mentor_id': m}).toList());
      for (final r in rem) {
        await supa.from('course_mentors').delete().eq('course_slug', slug).eq('mentor_id', r);
      }
      if (!mounted) return;
      toast(context, 'Course saved');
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
        title: c0['slug'] != null ? 'Edit course' : 'New course',
        formKey: _key,
        busy: _busy || _up,
        saveLabel: 'Save course',
        onSave: _save,
        children: [
          Fld(c['title']!, 'Title', required: true),
          if (c0['slug'] == null) Fld(c['slug']!, 'URL slug', hint: 'Auto from title if blank'),
          Row(children: [
            Expanded(child: Fld(c['price']!, 'Price (₹)', number: true, required: true)),
            const SizedBox(width: 10),
            Expanded(child: Fld(c['original_price']!, 'Original price (₹)', number: true)),
          ]),
          Fld(c['exam']!, 'Exam', hint: 'NDA / JEE / NEET'),
          Fld(c['batch_start']!, 'Batch starts', hint: 'April 2027'),
          Fld(c['duration_label']!, 'Duration', hint: '6 months'),
          Fld(c['language']!, 'Language', hint: 'Hinglish'),
          Fld(c['mentor_name']!, 'Mentor name (shown on course)'),
          Fld(c['mentor_photo']!, 'Mentor photo URL'),
          Row(children: [
            if (_cover != null) Padding(padding: const EdgeInsets.only(right: 12), child: ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(_cover!, width: 96, height: 56, fit: BoxFit.cover))),
            OutlinedButton(
              onPressed: _up
                  ? null
                  : () async {
                      setState(() => _up = true);
                      final url = await pickAndUploadImage(context);
                      if (mounted) setState(() { _up = false; if (url != null) _cover = url; });
                    },
              child: Text(_up ? 'Uploading…' : 'Upload cover'),
            ),
          ]),
          const SizedBox(height: 12),
          Fld(c['description']!, 'Description', lines: 4),
          Fld(c['highlights']!, 'What students get', hint: 'One per line', lines: 3),
          Fld(c['play_product_id']!, 'Google Play product ID', hint: 'Same ID as the in-app product in Play Console, e.g. course_nda_2027'),
          const Text("Mentors who manage this course's content", style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          if (_mentors.isEmpty)
            const Text('No mentor accounts linked yet. Add a mentor with a login email, then ask them to sign up.', style: TextStyle(color: Brand.muted))
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _mentors
                  .map((m) => FilterChip(
                        label: Text('${m['name']}'),
                        selected: _assigned.contains(m['user_id']),
                        onSelected: (v) => setState(() => v ? _assigned.add('${m['user_id']}') : _assigned.remove('${m['user_id']}')),
                      ))
                  .toList(),
            ),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Visible to students'), value: _active, onChanged: (v) => setState(() => _active = v)),
        ],
      );
}

// ---------------- Call requests ----------------
class _CallRequests extends StatefulWidget {
  const _CallRequests({required this.onChange});
  final VoidCallback onChange;
  @override
  State<_CallRequests> createState() => _CallRequestsState();
}

class _CallRequestsState extends State<_CallRequests> {
  String _filter = 'new';
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() {
    var q = supa.from('mentorship_requests').select();
    if (_filter != 'all') q = q.eq('status', _filter);
    return q.order('created_at', ascending: false);
  }

  Future<void> _upd(Map r, Map<String, dynamic> patch) async {
    try {
      await supa.from('mentorship_requests').update(patch).eq('id', r['id']);
      setState(() => _f = _load());
      widget.onChange();
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: _Filter(values: const ['new', 'contacted', 'converted', 'closed', 'all'], value: _filter, onChanged: (v) => setState(() { _filter = v; _f = _load(); })),
        ),
        Expanded(
          child: AsyncView<List<Map<String, dynamic>>>(
            future: _f,
            onRetry: () => setState(() => _f = _load()),
            builder: (rows) => rows.isEmpty
                ? const EmptyState(icon: Icons.phone_outlined, title: 'No requests here')
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: rows.map((r) {
                      final p = _p10(r['phone']);
                      return RowCard(
                        title: '${r['name']}',
                        lines: [
                          [r['exam'], r['class_level'], fmtDateTime(r['created_at'])].where((e) => e != null).join(' · '),
                          [r['phone'], r['email']].where((e) => e != null).join(' · '),
                          if (r['message'] != null) '"${r['message']}"',
                          if (r['admin_note'] != null && '${r['admin_note']}'.isNotEmpty) 'Note: ${r['admin_note']}',
                        ],
                        below: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          DropdownButton<String>(
                            value: ['new', 'contacted', 'converted', 'closed'].contains(r['status']) ? r['status'] as String : 'new',
                            items: ['new', 'contacted', 'converted', 'closed'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                            onChanged: (v) => v == null ? null : _upd(r, {'status': v}),
                          ),
                          if (p.isNotEmpty) IconButton(icon: const Icon(Icons.call), tooltip: 'Call', onPressed: () => openUrl('tel:$p')),
                          if (p.isNotEmpty) OutlinedButton(onPressed: () => openUrl('https://wa.me/91$p'), child: const Text('WhatsApp')),
                          TextButton(
                            onPressed: () async {
                              final v = await _askText(context, 'Internal note', initial: '${r['admin_note'] ?? ''}', hint: 'Mentor assigned, follow-up date…');
                              if (v != null) _upd(r, {'admin_note': v});
                            },
                            child: const Text('Note'),
                          ),
                        ]),
                      );
                    }).toList(),
                  ),
          ),
        ),
      ]);
}

// ---------------- Users ----------------
class _Users extends StatefulWidget {
  const _Users();
  @override
  State<_Users> createState() => _UsersState();
}

class _UsersState extends State<_Users> {
  String _role = '';
  String _q = '';
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() {
    var x = supa.from('profiles').select();
    if (_role.isNotEmpty) x = x.eq('role', _role);
    return x.order('created_at', ascending: false).limit(300);
  }

  Future<void> _upd(Map u, Map<String, dynamic> patch) async {
    try {
      await supa.from('profiles').update(patch).eq('id', u['id']);
      if (mounted) toast(context, 'Updated');
      setState(() => _f = _load());
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(children: [
            _Filter(
              values: const ['', 'student', 'institute', 'mentor', 'admin'],
              labels: const {'': 'All roles'},
              value: _role,
              onChanged: (v) => setState(() { _role = v; _f = _load(); }),
            ),
            const SizedBox(height: 8),
            TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search name, email, phone'), onChanged: (v) => setState(() => _q = v)),
          ]),
        ),
        Expanded(
          child: AsyncView<List<Map<String, dynamic>>>(
            future: _f,
            onRetry: () => setState(() => _f = _load()),
            builder: (all) {
              final list = all.where((u) => _q.isEmpty || '${u['full_name']} ${u['email']} ${u['phone']}'.toLowerCase().contains(_q.toLowerCase())).toList();
              return ListView(padding: const EdgeInsets.all(16), children: [
                Text('${list.length} users', style: const TextStyle(color: Brand.muted)),
                const SizedBox(height: 8),
                ...list.map((u) => RowCard(
                      title: '${u['full_name'] ?? '—'}',
                      lines: [
                        [u['email'], u['phone']].where((e) => e != null).join(' · '),
                        [u['city'], u['class_level']].where((e) => e != null).join(' · '),
                      ],
                      below: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        DropdownButton<String>(
                          value: ['student', 'institute', 'mentor', 'admin'].contains(u['role']) ? u['role'] as String : 'student',
                          items: ['student', 'institute', 'mentor', 'admin'].map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
                          onChanged: (v) async {
                            if (v == null || v == u['role']) return;
                            if (v == 'admin' && !await confirm(context, 'Make ${u['full_name'] ?? 'this user'} an admin?', body: 'Admins can see and change everything.', yes: 'Make admin')) return;
                            _upd(u, {'role': v});
                          },
                        ),
                        u['is_blocked'] == true
                            ? FilledButton(style: FilledButton.styleFrom(backgroundColor: Brand.red), onPressed: () => _upd(u, {'is_blocked': false}), child: const Text('Blocked – unblock'))
                            : OutlinedButton(
                                onPressed: () async {
                                  if (await confirm(context, 'Block ${u['full_name'] ?? 'this user'}?', yes: 'Block')) _upd(u, {'is_blocked': true});
                                },
                                child: const Text('Active – block'),
                              ),
                      ]),
                    )),
              ]);
            },
          ),
        ),
      ]);
}

// ---------------- Support ----------------
class _Support extends StatefulWidget {
  const _Support({required this.onChange});
  final VoidCallback onChange;
  @override
  State<_Support> createState() => _SupportState();
}

class _SupportState extends State<_Support> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => supa.from('support_tickets').select().order('created_at', ascending: false).limit(200);

  Future<void> _upd(Map t, Map<String, dynamic> patch) async {
    try {
      await supa.from('support_tickets').update(patch).eq('id', t['id']);
      setState(() => _f = _load());
      widget.onChange();
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => AsyncView<List<Map<String, dynamic>>>(
        future: _f,
        onRetry: () => setState(() => _f = _load()),
        builder: (rows) => rows.isEmpty
            ? const EmptyState(icon: Icons.inbox_outlined, title: 'No support tickets')
            : RefreshIndicator(
                onRefresh: () async => setState(() => _f = _load()),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: rows.map((t) {
                    final p = _p10(t['phone']);
                    return RowCard(
                      title: '${t['subject'] ?? t['category']}',
                      lines: [
                        '${t['category']} · ${fmtDateTime(t['created_at'])}',
                        [t['name'], t['phone'], t['email']].where((e) => e != null).join(' · '),
                        '${t['message'] ?? ''}',
                        if (t['admin_note'] != null && '${t['admin_note']}'.isNotEmpty) 'Note: ${t['admin_note']}',
                      ],
                      below: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        DropdownButton<String>(
                          value: ['open', 'in_progress', 'resolved'].contains(t['status']) ? t['status'] as String : 'open',
                          items: ['open', 'in_progress', 'resolved'].map((s) => DropdownMenuItem(value: s, child: Text(s.replaceAll('_', ' ')))).toList(),
                          onChanged: (v) => v == null ? null : _upd(t, {'status': v}),
                        ),
                        if (p.isNotEmpty) IconButton(icon: const Icon(Icons.call), tooltip: 'Call', onPressed: () => openUrl('tel:$p')),
                        if (p.isNotEmpty) OutlinedButton(onPressed: () => openUrl('https://wa.me/91$p'), child: const Text('WhatsApp')),
                        TextButton(
                          onPressed: () async {
                            final v = await _askText(context, 'Admin note', initial: '${t['admin_note'] ?? ''}');
                            if (v != null) _upd(t, {'admin_note': v});
                          },
                          child: const Text('Note'),
                        ),
                      ]),
                    );
                  }).toList(),
                ),
              ),
      );
}
