import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/material.dart';

import '../../config.dart';
import '../../profile_service.dart';
import '../../supa.dart';
import '../../theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../classroom_screen.dart' show openStorageFile;
import '../institute_detail_screen.dart';
import 'growth_screen.dart';
import 'listing_form_page.dart';
import 'tests_manager.dart';

/// Institute owner dashboard (Dashboard.jsx). Admin can open any institute via [instituteId].
class InstituteDashboard extends StatefulWidget {
  const InstituteDashboard({super.key, this.instituteId, this.embedded = false});
  final String? instituteId;
  final bool embedded; // true when shown as a bottom-nav tab (no back button)
  @override
  State<InstituteDashboard> createState() => _InstituteDashboardState();
}

class _InstituteDashboardState extends State<InstituteDashboard> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  String? _sel;

  Future<List<Map<String, dynamic>>> _load() => widget.instituteId != null
      ? supa.from('institutes').select().eq('id', widget.instituteId!)
      : supa.from('institutes').select().eq('owner_id', supa.auth.currentUser!.id).order('created_at');

  void _reload() => setState(() => _f = _load());

  Future<void> _create() async {
    final p = await loadMyProfile();
    if (!mounted) return;
    final row = await Navigator.push<Map<String, dynamic>>(context, MaterialPageRoute(builder: (_) => ListingFormPage(profile: p)));
    if (row != null) {
      _sel = row['id'] as String;
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
        future: _f,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          if (snap.hasError) {
            return Scaffold(appBar: AppBar(title: const Text('Dashboard')), body: AsyncView<void>(future: Future.error(snap.error!), onRetry: _reload, builder: (_) => const SizedBox()));
          }
          final list = snap.data!;
          if (list.isEmpty) {
            return Scaffold(
              appBar: AppBar(title: const Text('Dashboard')),
              body: EmptyState(
                icon: Icons.storefront_outlined,
                title: 'List your institute',
                body: 'Free listing on Nextute. Add your details, then manage students, lectures, notes, planner and tests from here.',
                action: FilledButton(onPressed: _create, child: const Text('Create listing')),
              ),
            );
          }
          final inst = list.firstWhere((x) => x['id'] == _sel, orElse: () => list.first);
          return _Dash(
            key: ValueKey(inst['id']),
            inst: inst,
            all: list,
            isAdmin: widget.instituteId != null,
            onSwitch: (id) => setState(() => _sel = id),
            onAddBranch: _create,
            onChanged: _reload,
          );
        },
      );
}

class _Dash extends StatelessWidget {
  const _Dash({super.key, required this.inst, required this.all, required this.isAdmin, required this.onSwitch, required this.onAddBranch, required this.onChanged});
  final Map<String, dynamic> inst;
  final List<Map<String, dynamic>> all;
  final bool isAdmin;
  final ValueChanged<String> onSwitch;
  final VoidCallback onAddBranch, onChanged;

  String get id => inst['id'] as String;

  @override
  Widget build(BuildContext context) {
    final status = '${inst['status']}';
    final tabs = const ['Overview', 'Students', 'Planner', 'Lectures', 'Notes', 'Tests', 'Enquiries', 'Grow'];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${inst['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            Text(status == 'approved' ? 'Live on Nextute' : status == 'pending' ? 'Under review' : 'Changes needed',
                style: TextStyle(fontSize: 12, color: status == 'approved' ? Brand.green : status == 'pending' ? const Color(0xFF8A5A12) : Brand.red)),
          ]),
          actions: [
            IconButton(
              tooltip: 'Edit listing',
              icon: const Icon(Icons.edit_note),
              onPressed: () async {
                final r = await Navigator.push<Map<String, dynamic>>(context, MaterialPageRoute(builder: (_) => ListingFormPage(inst: inst)));
                if (r != null) onChanged();
              },
            ),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'add') {
                  onAddBranch();
                } else if (v == 'view') {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => InstituteDetailScreen(slug: '${inst['slug']}')));
                } else if (v.startsWith('sw:')) {
                  onSwitch(v.substring(3));
                }
              },
              itemBuilder: (_) => [
                if (status == 'approved') const PopupMenuItem(value: 'view', child: Text('View public page')),
                if (!isAdmin) const PopupMenuItem(value: 'add', child: Text('Add branch')),
                if (all.length > 1) ...all.where((x) => x['id'] != id).map((x) => PopupMenuItem(value: 'sw:${x['id']}', child: Text('Switch to ${x['name']}'))),
              ],
            ),
          ],
          bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: tabs.map((t) => Tab(text: t)).toList()),
        ),
        body: Column(children: [
          if (status == 'rejected')
            _Banner('Your listing needs changes${inst['rejection_reason'] != null ? ': ${inst['rejection_reason']}' : '.'} Tap ✎ to edit and re-submit.', error: true),
          if (status == 'pending') const _Banner('Your listing is under review. You can already add lectures, notes, planner and tests – students can join once it\'s live.'),
          Expanded(
            child: TabBarView(children: [
              _Overview(inst: inst),
              _Students(instId: id, instName: '${inst['name']}'),
              _Planner(instId: id),
              _Uploads(instId: id, lecture: true),
              _Uploads(instId: id, lecture: false),
              TestsManager(cfg: TestCfg.institute(id)),
              _Enquiries(instId: id),
              GrowthScreen(inst: inst, onChanged: onChanged),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner(this.text, {this.error = false});
  final String text;
  final bool error;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        color: error ? const Color(0xFFFDECEC) : const Color(0xFFFDF3E1),
        child: Text(text, style: TextStyle(color: error ? Brand.red : const Color(0xFF8A5A12), fontSize: 13)),
      );
}

// ---------------- Overview ----------------
class _Overview extends StatefulWidget {
  const _Overview({required this.inst});
  final Map<String, dynamic> inst;
  @override
  State<_Overview> createState() => _OverviewState();
}

class _OverviewState extends State<_Overview> {
  late Future<Map<String, dynamic>> _f = _load();

  Future<int> _count(String table, [String? col, String? val]) async {
    var q = supa.from(table).select('id').eq('institute_id', widget.inst['id']);
    if (col != null) q = q.eq(col, val!);
    final r = await q.count();
    return r.count;
  }

  Future<Map<String, dynamic>> _load() async {
    final c = await Future.wait([
      _count('institute_members', 'status', 'approved'),
      _count('institute_members', 'status', 'pending'),
      _count('inst_lectures'),
      _count('inst_notes'),
      _count('inst_tests'),
      _count('queries', 'status', 'new'),
    ]);
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final today = await supa
        .from('inst_planner')
        .select()
        .eq('institute_id', widget.inst['id'])
        .gte('starts_at', start.toUtc().toIso8601String())
        .lt('starts_at', start.add(const Duration(days: 1)).toUtc().toIso8601String())
        .order('starts_at');
    return {'students': c[0], 'pending': c[1], 'lectures': c[2], 'notes': c[3], 'tests': c[4], 'enquiries': c[5], 'today': today};
  }

  @override
  Widget build(BuildContext context) {
    final inst = widget.inst;
    final share = '${AppConfig.website}/#/institute/${inst['slug']}';
    return AsyncView<Map<String, dynamic>>(
      future: _f,
      onRetry: () => setState(() => _f = _load()),
      builder: (d) {
        final ctl = DefaultTabController.of(context);
        final today = d['today'] as List;
        return RefreshIndicator(
          onRefresh: () async => setState(() => _f = _load()),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            StatGrid([
              StatTile('Students', d['students'], note: (d['pending'] as int) > 0 ? '${d['pending']} pending' : null, onTap: () => ctl.animateTo(1)),
              StatTile('Lectures', d['lectures'], onTap: () => ctl.animateTo(3)),
              StatTile('Notes', d['notes'], onTap: () => ctl.animateTo(4)),
              StatTile('Tests', d['tests'], onTap: () => ctl.animateTo(5)),
              StatTile('New enquiries', d['enquiries'], onTap: () => ctl.animateTo(6)),
              StatTile('Profile views', inst['views'] ?? 0, onTap: () => ctl.animateTo(7)),
            ]),
            const SectionTitle("Today's lectures"),
            if (today.isEmpty) const Text('Nothing planned for today.', style: TextStyle(color: Brand.muted)),
            ...today.map((x) => RowCard(
                  title: '${x['title']}',
                  lines: [[x['subject'], x['batch'], x['teacher']].where((e) => e != null).join(' · ')],
                  trailing: Text(fmtDateTime(x['starts_at']).split(', ').last, style: const TextStyle(fontWeight: FontWeight.w800)),
                )),
            const SectionTitle('Invite your students'),
            const Text('Share this link. Students sign up, tap "join classroom", and you approve them under Students.', style: TextStyle(color: Brand.muted)),
            const SizedBox(height: 8),
            SelectableText(share, style: const TextStyle(color: Brand.teal)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              FilledButton.icon(
                onPressed: () => openUrl('https://wa.me/?text=${Uri.encodeComponent('Join ${inst['name']} on Nextute to get lectures, notes, planner and tests: $share')}'),
                icon: const Icon(Icons.chat),
                label: const Text('Share on WhatsApp'),
              ),
              OutlinedButton.icon(onPressed: () => shareText(share), icon: const Icon(Icons.share), label: const Text('Share')),
            ]),
          ]),
        );
      },
    );
  }
}

// ---------------- Students ----------------
class _Students extends StatefulWidget {
  const _Students({required this.instId, required this.instName});
  final String instId, instName;
  @override
  State<_Students> createState() => _StudentsState();
}

class _StudentsState extends State<_Students> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  String _filter = 'all';
  String _q = '';

  Future<List<Map<String, dynamic>>> _load() =>
      supa.from('institute_members').select().eq('institute_id', widget.instId).order('created_at', ascending: false);
  void _reload() => setState(() => _f = _load());

  Future<void> _upd(Map m, Map<String, dynamic> patch) async {
    try {
      await supa.from('institute_members').update(patch).eq('id', m['id']);
      _reload();
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
  }

  Future<void> _batch(Map m) async {
    final c = TextEditingController(text: '${m['batch'] ?? ''}');
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Assign batch'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(labelText: 'Batch')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (v != null) _upd(m, {'batch': v.isEmpty ? null : v});
  }

  @override
  Widget build(BuildContext context) => AsyncView<List<Map<String, dynamic>>>(
        future: _f,
        onRetry: _reload,
        builder: (all) {
          final pending = all.where((m) => m['status'] == 'pending').toList();
          final list = all
              .where((m) => _filter == 'all' ? m['status'] != 'rejected' : m['status'] == _filter)
              .where((m) => _q.isEmpty || '${m['student_name']} ${m['student_phone']} ${m['student_email']} ${m['batch']}'.toLowerCase().contains(_q.toLowerCase()))
              .toList();
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<String>(
                  segments: [
                    const ButtonSegment(value: 'all', label: Text('All')),
                    ButtonSegment(value: 'pending', label: Text('Requests (${pending.length})')),
                    const ButtonSegment(value: 'approved', label: Text('Approved')),
                    const ButtonSegment(value: 'rejected', label: Text('Rejected')),
                  ],
                  selected: {_filter},
                  onSelectionChanged: (s) => setState(() => _filter = s.first),
                ),
              ),
              const SizedBox(height: 10),
              TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search students'), onChanged: (v) => setState(() => _q = v)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, children: [
                if (pending.isNotEmpty)
                  FilledButton(
                    onPressed: () async {
                      try {
                        await supa.from('institute_members').update({'status': 'approved'}).eq('institute_id', widget.instId).eq('status', 'pending');
                        if (context.mounted) toast(context, '${pending.length} students approved');
                        _reload();
                      } catch (e) {
                        if (context.mounted) toast(context, errMsg(e), error: true);
                      }
                    },
                    child: const Text('Approve all requests'),
                  ),
                if (all.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () => shareCsv('${widget.instName}-students', [
                      ['Name', 'Phone', 'Email', 'Class', 'Batch', 'Status', 'Joined'],
                      ...all.map((m) => [m['student_name'], m['student_phone'], m['student_email'], m['class_level'], m['batch'], m['status'], fmtDate(m['created_at'])]),
                    ]),
                    icon: const Icon(Icons.download),
                    label: const Text('CSV'),
                  ),
              ]),
              const SizedBox(height: 10),
              if (list.isEmpty)
                EmptyState(
                  icon: Icons.people_outline,
                  title: _filter == 'pending' ? 'No pending requests' : 'No students yet',
                  body: 'Share your institute link from Overview so students can send join requests.',
                ),
              ...list.map((m) {
                final st = '${m['status']}';
                return RowCard(
                  title: '${m['student_name'] ?? 'Student'}',
                  lines: [
                    [m['class_level'], if (m['batch'] != null) 'Batch: ${m['batch']}'].where((e) => e != null).join(' · '),
                    [m['student_phone'], m['student_email']].where((e) => e != null).join(' · '),
                    if (m['message'] != null) '"${m['message']}"',
                  ],
                  trailing: StatusPill(st, tone: statusTone(st)),
                  below: Wrap(spacing: 6, runSpacing: 6, children: [
                    if (st != 'approved') FilledButton(onPressed: () => _upd(m, {'status': 'approved'}), child: const Text('Approve')),
                    if (st == 'pending') OutlinedButton(onPressed: () => _upd(m, {'status': 'rejected'}), child: const Text('Reject')),
                    OutlinedButton(onPressed: () => _batch(m), child: const Text('Batch')),
                    if (m['student_phone'] != null) IconButton(icon: const Icon(Icons.call), tooltip: 'Call', onPressed: () => openUrl('tel:${m['student_phone']}')),
                    if (st == 'approved')
                      IconButton(
                        icon: const Icon(Icons.person_remove_outlined),
                        tooltip: 'Remove',
                        onPressed: () async {
                          if (!await confirm(context, 'Remove ${m['student_name']}?', yes: 'Remove')) return;
                          try {
                            await supa.from('institute_members').delete().eq('id', m['id']);
                            if (context.mounted) toast(context, 'Student removed');
                            _reload();
                          } catch (e) {
                            if (context.mounted) toast(context, errMsg(e), error: true);
                          }
                        },
                      ),
                  ]),
                );
              }),
            ]),
          );
        },
      );
}

// ---------------- Planner ----------------
class _Planner extends StatefulWidget {
  const _Planner({required this.instId});
  final String instId;
  @override
  State<_Planner> createState() => _PlannerState();
}

class _PlannerState extends State<_Planner> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => supa.from('inst_planner').select().eq('institute_id', widget.instId).order('starts_at');
  void _reload() => setState(() => _f = _load());

  Future<void> _set(Map x, Map<String, dynamic> patch) async {
    try {
      await supa.from('inst_planner').update(patch).eq('id', x['id']);
      _reload();
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
  }

  Future<void> _edit([Map<String, dynamic>? item]) async {
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => _PlannerForm(instId: widget.instId, item: item)));
    if (ok == true) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add), label: const Text('Plan a lecture')),
        body: AsyncView<List<Map<String, dynamic>>>(
          future: _f,
          onRetry: _reload,
          builder: (rows) => rows.isEmpty
              ? const EmptyState(icon: Icons.event_note_outlined, title: 'Nothing planned yet', body: 'Plan lectures so students see the schedule in their app.')
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                  children: rows.map((x) {
                    final st = '${x['status'] ?? 'planned'}';
                    return RowCard(
                      title: '${x['title']}',
                      lines: [
                        '${fmtDateTime(x['starts_at'])} · ${x['duration_min'] ?? 60} min',
                        [x['subject'], x['chapter'], x['batch'], x['teacher'], x['location']].where((e) => e != null && '$e'.isNotEmpty).join(' · '),
                      ],
                      trailing: StatusPill(st, tone: st == 'done' ? 'green' : st == 'cancelled' ? 'red' : 'teal'),
                      below: Wrap(spacing: 4, children: [
                        if (st == 'planned') TextButton.icon(onPressed: () => _set(x, {'status': 'done'}), icon: const Icon(Icons.check), label: const Text('Done')),
                        if (st == 'planned') TextButton(onPressed: () => _set(x, {'status': 'cancelled'}), child: const Text('Cancel')),
                        if (st != 'planned') TextButton(onPressed: () => _set(x, {'status': 'planned'}), child: const Text('Reopen')),
                        IconButton(icon: const Icon(Icons.edit_outlined), tooltip: 'Edit', onPressed: () => _edit(x)),
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          tooltip: 'Delete',
                          onPressed: () async {
                            if (!await confirm(context, 'Delete this lecture from the planner?')) return;
                            try {
                              await supa.from('inst_planner').delete().eq('id', x['id']);
                              _reload();
                            } catch (e) {
                              if (context.mounted) toast(context, errMsg(e), error: true);
                            }
                          },
                        ),
                      ]),
                    );
                  }).toList(),
                ),
        ),
      );
}

class _PlannerForm extends StatefulWidget {
  const _PlannerForm({required this.instId, this.item});
  final String instId;
  final Map<String, dynamic>? item;
  @override
  State<_PlannerForm> createState() => _PlannerFormState();
}

class _PlannerFormState extends State<_PlannerForm> {
  final _key = GlobalKey<FormState>();
  late final i = widget.item ?? {};
  late final _title = TextEditingController(text: '${i['title'] ?? ''}');
  late final _subject = TextEditingController(text: '${i['subject'] ?? ''}');
  late final _chapter = TextEditingController(text: '${i['chapter'] ?? ''}');
  late final _batch = TextEditingController(text: '${i['batch'] ?? ''}');
  late final _teacher = TextEditingController(text: '${i['teacher'] ?? ''}');
  late final _dur = TextEditingController(text: '${i['duration_min'] ?? 60}');
  late final _loc = TextEditingController(text: '${i['location'] ?? ''}');
  late final _url = TextEditingController(text: '${i['meeting_url'] ?? ''}');
  late final _notes = TextEditingController(text: '${i['notes'] ?? ''}');
  late DateTime? _starts = parseLocal(i['starts_at']) ??
      () {
        final d = DateTime.now().add(const Duration(days: 1));
        return DateTime(d.year, d.month, d.day, 16);
      }();
  int _repeat = 1;
  bool _busy = false;

  Future<void> _save() async {
    if (!_key.currentState!.validate() || _starts == null) return;
    setState(() => _busy = true);
    final base = {
      'institute_id': widget.instId,
      'title': _title.text.trim(),
      'subject': nullIfEmpty(_subject.text),
      'chapter': nullIfEmpty(_chapter.text),
      'batch': nullIfEmpty(_batch.text),
      'teacher': nullIfEmpty(_teacher.text),
      'duration_min': int.tryParse(_dur.text) ?? 60,
      'location': nullIfEmpty(_loc.text),
      'meeting_url': nullIfEmpty(_url.text),
      'notes': nullIfEmpty(_notes.text),
    };
    try {
      if (widget.item?['id'] != null) {
        await supa.from('inst_planner').update({...base, 'starts_at': toIso(_starts)}).eq('id', widget.item!['id']);
      } else {
        await supa.from('inst_planner').insert(List.generate(_repeat, (k) => {...base, 'starts_at': toIso(_starts!.add(Duration(days: 7 * k)))}));
      }
      if (!mounted) return;
      toast(context, widget.item?['id'] != null ? 'Lecture updated' : _repeat > 1 ? '$_repeat weekly lectures planned' : 'Lecture planned');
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
        title: widget.item?['id'] != null ? 'Edit lecture' : 'Plan a lecture',
        formKey: _key,
        busy: _busy,
        onSave: _save,
        children: [
          Fld(_title, 'Topic / title', hint: 'e.g. Rotational Motion – Part 2', required: true),
          Fld(_subject, 'Subject'),
          Fld(_chapter, 'Chapter'),
          DateTimeFld(label: 'Date & time', value: _starts, optional: false, onChanged: (v) => setState(() => _starts = v)),
          Fld(_dur, 'Duration (min)', number: true),
          Fld(_batch, 'Batch', hint: 'Leave blank for all students'),
          Fld(_teacher, 'Teacher'),
          Fld(_loc, 'Room / location'),
          Fld(_url, 'Online class link', hint: 'Google Meet / Zoom'),
          Fld(_notes, 'Notes for students', lines: 2),
          if (widget.item?['id'] == null)
            DropdownButtonFormField<int>(
              value: _repeat,
              decoration: const InputDecoration(labelText: 'Repeat weekly', helperText: 'Creates the same lecture for the next N weeks'),
              items: [1, 2, 4, 8, 12, 16].map((n) => DropdownMenuItem(value: n, child: Text(n == 1 ? "Don't repeat" : '$n weeks'))).toList(),
              onChanged: (v) => setState(() => _repeat = v ?? 1),
            ),
        ],
      );
}

// ---------------- Lectures & Notes ----------------
class _Uploads extends StatefulWidget {
  const _Uploads({required this.instId, required this.lecture});
  final String instId;
  final bool lecture;
  @override
  State<_Uploads> createState() => _UploadsState();
}

class _UploadsState extends State<_Uploads> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  String get table => widget.lecture ? 'inst_lectures' : 'inst_notes';
  Future<List<Map<String, dynamic>>> _load() => supa.from(table).select().eq('institute_id', widget.instId).order('created_at', ascending: false);
  void _reload() => setState(() => _f = _load());

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () async {
            final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => UploadForm.institute(instId: widget.instId, lecture: widget.lecture)));
            if (ok == true) _reload();
          },
          icon: const Icon(Icons.add),
          label: Text(widget.lecture ? 'Add lecture' : 'Upload notes'),
        ),
        body: AsyncView<List<Map<String, dynamic>>>(
          future: _f,
          onRetry: _reload,
          builder: (rows) => rows.isEmpty
              ? EmptyState(icon: widget.lecture ? Icons.ondemand_video_outlined : Icons.description_outlined, title: widget.lecture ? 'No lectures yet' : 'No notes yet')
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                  children: rows
                      .map((r) => RowCard(
                            leading: Icon(widget.lecture ? Icons.play_circle_fill : Icons.picture_as_pdf_outlined, color: widget.lecture ? Brand.teal : Brand.red, size: 32),
                            title: '${r['title']}',
                            lines: [
                              [r['subject'], r['chapter'], r['batch']].where((e) => e != null && '$e'.isNotEmpty).join(' · '),
                              [fmtDate(r['created_at']), bytesLabel(r['size_bytes'] as num?)].where((e) => e.isNotEmpty).join(' · '),
                            ],
                            onTap: () {
                              final link = r['video_url'] ?? r['link_url'];
                              if (link != null && '$link'.isNotEmpty) {
                                openUrl('$link');
                              } else if (r['file_path'] != null) {
                                openStorageFile(context, 'institute-files', '${r['file_path']}');
                              }
                            },
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline),
                              tooltip: 'Delete',
                              onPressed: () async {
                                if (!await confirm(context, 'Delete "${r['title']}"?')) return;
                                try {
                                  if (r['file_path'] != null) await supa.storage.from('institute-files').remove(['${r['file_path']}']);
                                  await supa.from(table).delete().eq('id', r['id']);
                                  if (context.mounted) toast(context, widget.lecture ? 'Lecture deleted' : 'Notes deleted');
                                  _reload();
                                } catch (e) {
                                  if (context.mounted) toast(context, errMsg(e), error: true);
                                }
                              },
                            ),
                          ))
                      .toList(),
                ),
        ),
      );
}

/// Add a lecture (link or video file) or notes (file or link). Used by institutes; course
/// content uses [UploadForm.course] with its own table/bucket.
class UploadForm extends StatefulWidget {
  const UploadForm._({required this.lecture, required this.table, required this.bucket, required this.folder, required this.extra, required this.course});
  factory UploadForm.institute({required String instId, required bool lecture}) => UploadForm._(
        lecture: lecture,
        table: lecture ? 'inst_lectures' : 'inst_notes',
        bucket: 'institute-files',
        folder: '$instId/${lecture ? 'lectures' : 'notes'}',
        extra: {'institute_id': instId},
        course: false,
      );
  final bool lecture, course;
  final String table, bucket, folder;
  final Map<String, dynamic> extra;
  @override
  State<UploadForm> createState() => _UploadFormState();
}

class _UploadFormState extends State<UploadForm> {
  final _key = GlobalKey<FormState>();
  final _title = TextEditingController(), _subject = TextEditingController(), _chapter = TextEditingController(),
      _batch = TextEditingController(), _desc = TextEditingController(), _url = TextEditingController();
  late bool _link = widget.lecture;
  PickedFile? _file;
  bool _busy = false;

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    if (!_link && _file == null) return toast(context, 'Choose a file to upload', error: true);
    if (_link && _url.text.trim().isEmpty) return toast(context, 'Paste a link', error: true);
    setState(() => _busy = true);
    try {
      final path = _link ? null : await uploadPicked(widget.bucket, widget.folder, _file!);
      final common = {
        ...widget.extra,
        'title': _title.text.trim(),
        'subject': nullIfEmpty(_subject.text),
        'chapter': nullIfEmpty(_chapter.text),
        'batch': nullIfEmpty(_batch.text),
      };
      final row = widget.lecture
          ? {...common, 'description': nullIfEmpty(_desc.text), 'video_url': _link ? _url.text.trim() : null, 'file_path': path, 'file_name': _file?.name}
          : {...common, 'file_path': path, 'file_name': _file?.name, 'size_bytes': _file?.size, 'link_url': _link ? _url.text.trim() : null};
      await supa.from(widget.table).insert(row);
      if (!mounted) return;
      toast(context, widget.lecture ? 'Lecture added' : 'Notes uploaded');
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
        title: widget.lecture ? 'Add a lecture' : 'Upload class notes',
        formKey: _key,
        busy: _busy,
        saveLabel: _busy ? 'Uploading…' : 'Save',
        onSave: _save,
        children: [
          Fld(_title, 'Title', hint: widget.lecture ? 'e.g. Electrostatics L-3' : 'e.g. Organic Chemistry – GOC notes', required: true),
          Fld(_subject, 'Subject'),
          Fld(_chapter, 'Chapter'),
          Fld(_batch, 'Batch', hint: 'Leave blank for all students'),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: true, label: Text(widget.lecture ? 'YouTube / video link' : 'Drive / web link')),
              const ButtonSegment(value: false, label: Text('Upload file')),
            ],
            selected: {_link},
            onSelectionChanged: (s) => setState(() => _link = s.first),
          ),
          const SizedBox(height: 12),
          if (_link)
            Fld(_url, widget.lecture ? 'Video link' : 'Link', hint: widget.lecture ? 'Unlisted YouTube links work best for long lectures' : null)
          else
            OutlinedButton.icon(
              onPressed: () async {
                final f = await pickFile(
                  type: widget.lecture ? FileType.video : FileType.any,
                  ext: widget.lecture ? null : const ['pdf', 'jpg', 'jpeg', 'png', 'doc', 'docx', 'ppt', 'pptx'],
                );
                if (f != null) setState(() => _file = f);
              },
              icon: const Icon(Icons.attach_file),
              label: Text(_file == null ? (widget.lecture ? 'Choose video file (max 50 MB)' : 'Choose PDF / image / doc (max 50 MB)') : '${_file!.name} · ${bytesLabel(_file!.size)}'),
            ),
          if (widget.lecture) ...[const SizedBox(height: 12), Fld(_desc, 'Description', lines: 2)],
        ],
      );
}

// ---------------- Enquiries ----------------
class _Enquiries extends StatefulWidget {
  const _Enquiries({required this.instId});
  final String instId;
  @override
  State<_Enquiries> createState() => _EnquiriesState();
}

class _EnquiriesState extends State<_Enquiries> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => supa.from('queries').select().eq('institute_id', widget.instId).order('created_at', ascending: false);
  void _reload() => setState(() => _f = _load());

  Future<void> _upd(Map q, Map<String, dynamic> patch) async {
    try {
      await supa.from('queries').update(patch).eq('id', q['id']);
      _reload();
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
  }

  Future<void> _note(Map q) async {
    final c = TextEditingController(text: '${q['institute_note'] ?? ''}');
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Private note'),
        content: TextField(controller: c, autofocus: true, maxLines: 3, decoration: const InputDecoration(hintText: 'e.g. called, visiting Sunday')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (v != null) _upd(q, {'institute_note': v});
  }

  @override
  Widget build(BuildContext context) => AsyncView<List<Map<String, dynamic>>>(
        future: _f,
        onRetry: _reload,
        builder: (rows) => rows.isEmpty
            ? const EmptyState(icon: Icons.inbox_outlined, title: 'No enquiries yet', body: 'Students who enquire from your Nextute page show up here.')
            : RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: rows.map((q) {
                    final phone = '${q['student_phone'] ?? ''}'.replaceAll(RegExp(r'\D'), '');
                    final p10 = phone.length > 10 ? phone.substring(phone.length - 10) : phone;
                    return RowCard(
                      title: '${q['student_name'] ?? 'Student'}',
                      lines: [
                        fmtDateTime(q['created_at']),
                        [q['student_phone'], q['student_email']].where((e) => e != null).join(' · '),
                        [q['class_level'], q['exam_interest'], q['preferred_batch']].where((e) => e != null && '$e'.isNotEmpty).join(' · '),
                        if (q['message'] != null) '"${q['message']}"',
                        if (q['institute_note'] != null && '${q['institute_note']}'.isNotEmpty) 'Note: ${q['institute_note']}',
                      ],
                      below: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        DropdownButton<String>(
                          value: ['new', 'contacted', 'visited', 'admitted', 'closed'].contains(q['status']) ? q['status'] as String : 'new',
                          items: ['new', 'contacted', 'visited', 'admitted', 'closed'].map((s) => DropdownMenuItem(value: s, child: Text(s[0].toUpperCase() + s.substring(1)))).toList(),
                          onChanged: (v) => v == null ? null : _upd(q, {'status': v}),
                        ),
                        if (p10.isNotEmpty) IconButton(icon: const Icon(Icons.call), tooltip: 'Call', onPressed: () => openUrl('tel:$p10')),
                        if (p10.isNotEmpty) OutlinedButton(onPressed: () => openUrl('https://wa.me/91$p10'), child: const Text('WhatsApp')),
                        TextButton(onPressed: () => _note(q), child: const Text('Add note')),
                      ]),
                    );
                  }).toList(),
                ),
              ),
      );
}
