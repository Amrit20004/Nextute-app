import 'package:flutter/material.dart';

import '../supa.dart';
import '../theme.dart';
import '../widgets/async_view.dart';
import '../widgets/common.dart';
import 'take_test_screen.dart';

/// Institute classroom for an approved student: Planner, Lectures, Notes, Tests.
/// Row-level security only returns rows for institutes where I'm an approved member.
class ClassroomScreen extends StatelessWidget {
  const ClassroomScreen({super.key, required this.instituteId, required this.name});
  final String instituteId;
  final String name;

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 4,
        child: Scaffold(
          appBar: AppBar(
            title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            bottom: const TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
              Tab(text: 'Planner'),
              Tab(text: 'Lectures'),
              Tab(text: 'Notes'),
              Tab(text: 'Tests'),
            ]),
          ),
          body: TabBarView(children: [
            _Planner(instituteId),
            _Lectures(instituteId),
            _Notes(instituteId),
            _Tests(instituteId),
          ]),
        ),
      );
}

/// Opens a private file from a storage bucket with a short-lived signed link.
Future<void> openStorageFile(BuildContext context, String bucket, String path) async {
  try {
    final url = await supa.storage.from(bucket).createSignedUrl(path, 60 * 10);
    await openUrl(url);
  } catch (e) {
    if (context.mounted) toast(context, errMsg(e), error: true);
  }
}

class _Planner extends StatefulWidget {
  const _Planner(this.iid);
  final String iid;
  @override
  State<_Planner> createState() => _PlannerState();
}

class _PlannerState extends State<_Planner> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => supa
      .from('inst_planner')
      .select()
      .eq('institute_id', widget.iid)
      .gte('starts_at', DateTime.now().subtract(const Duration(days: 1)).toUtc().toIso8601String())
      .order('starts_at')
      .limit(100);

  @override
  Widget build(BuildContext context) => AsyncView<List<Map<String, dynamic>>>(
        future: _f,
        onRetry: () => setState(() => _f = _load()),
        builder: (rows) => RefreshIndicator(
          onRefresh: () async => setState(() => _f = _load()),
          child: rows.isEmpty
              ? ListView(children: const [EmptyState(icon: Icons.event_note_outlined, title: 'No upcoming classes', body: 'Your institute hasn\'t scheduled anything yet.')])
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final r = rows[i];
                    final sub = [r['subject'], r['chapter'], r['teacher'], r['batch']].where((e) => e != null && '$e'.isNotEmpty).join(' · ');
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text('${r['title']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                            if (r['status'] != null) StatusPill('${r['status']}', tone: statusTone('${r['status']}')),
                          ]),
                          const SizedBox(height: 4),
                          Text('${fmtDateTime(r['starts_at'])}${r['duration_min'] != null ? ' · ${r['duration_min']} min' : ''}', style: const TextStyle(color: Brand.teal, fontWeight: FontWeight.w600)),
                          if (sub.isNotEmpty) Text(sub, style: const TextStyle(color: Brand.muted)),
                          if (r['location'] != null) Text('📍 ${r['location']}', style: const TextStyle(color: Brand.muted)),
                          if (r['notes'] != null) ...[const SizedBox(height: 6), Text('${r['notes']}')],
                          if (r['meeting_url'] != null && '${r['meeting_url']}'.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            OutlinedButton.icon(onPressed: () => openUrl('${r['meeting_url']}'), icon: const Icon(Icons.videocam_outlined), label: const Text('Join online class')),
                          ],
                        ]),
                      ),
                    );
                  },
                ),
        ),
      );
}

class _Lectures extends StatefulWidget {
  const _Lectures(this.iid);
  final String iid;
  @override
  State<_Lectures> createState() => _LecturesState();
}

class _LecturesState extends State<_Lectures> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() =>
      supa.from('inst_lectures').select().eq('institute_id', widget.iid).order('created_at', ascending: false);

  @override
  Widget build(BuildContext context) => AsyncView<List<Map<String, dynamic>>>(
        future: _f,
        onRetry: () => setState(() => _f = _load()),
        builder: (rows) => rows.isEmpty
            ? const EmptyState(icon: Icons.ondemand_video_outlined, title: 'No lectures yet')
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: rows.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final r = rows[i];
                  final sub = [r['subject'], r['chapter'], r['batch']].where((e) => e != null && '$e'.isNotEmpty).join(' · ');
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.play_circle_fill, color: Brand.teal, size: 36),
                      title: Text('${r['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text([if (sub.isNotEmpty) sub, if (r['description'] != null) '${r['description']}'].join('\n')),
                      isThreeLine: r['description'] != null,
                      onTap: () {
                        if (r['video_url'] != null && '${r['video_url']}'.isNotEmpty) {
                          openUrl('${r['video_url']}');
                        } else if (r['file_path'] != null) {
                          openStorageFile(context, 'institute-files', '${r['file_path']}');
                        } else {
                          toast(context, 'No video attached to this lecture');
                        }
                      },
                    ),
                  );
                },
              ),
      );
}

class _Notes extends StatefulWidget {
  const _Notes(this.iid);
  final String iid;
  @override
  State<_Notes> createState() => _NotesState();
}

class _NotesState extends State<_Notes> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() =>
      supa.from('inst_notes').select().eq('institute_id', widget.iid).order('created_at', ascending: false);

  @override
  Widget build(BuildContext context) => AsyncView<List<Map<String, dynamic>>>(
        future: _f,
        onRetry: () => setState(() => _f = _load()),
        builder: (rows) => rows.isEmpty
            ? const EmptyState(icon: Icons.description_outlined, title: 'No notes yet')
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: rows.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final r = rows[i];
                  final sub = [r['subject'], r['chapter'], r['batch']].where((e) => e != null && '$e'.isNotEmpty).join(' · ');
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.picture_as_pdf_outlined, color: Brand.red),
                      title: Text('${r['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: sub.isEmpty ? null : Text(sub),
                      trailing: const Icon(Icons.open_in_new),
                      onTap: () {
                        if (r['file_path'] != null) {
                          openStorageFile(context, 'institute-files', '${r['file_path']}');
                        } else if (r['link_url'] != null) {
                          openUrl('${r['link_url']}');
                        }
                      },
                    ),
                  );
                },
              ),
      );
}

/// Shared list of tests (institute or course) with live/closed/completed state.
class TestList extends StatefulWidget {
  const TestList({super.key, required this.kind, required this.filterCol, required this.filterVal});
  final TestKind kind;
  final String filterCol;
  final String filterVal;
  @override
  State<TestList> createState() => _TestListState();
}

class _TestListState extends State<TestList> {
  late Future<(List<Map<String, dynamic>>, Map<String, Map<String, dynamic>>)> _f = _load();

  Future<(List<Map<String, dynamic>>, Map<String, Map<String, dynamic>>)> _load() async {
    final k = widget.kind;
    final tests = await supa.from(k.tests).select().eq(widget.filterCol, widget.filterVal).eq('is_published', true).order('starts_at', ascending: false);
    final ids = tests.map((t) => t['id'] as String).toList();
    final atts = <String, Map<String, dynamic>>{};
    if (ids.isNotEmpty) {
      final rows = await supa.from(k.attempts).select().eq('user_id', supa.auth.currentUser!.id).inFilter('test_id', ids).order('started_at');
      for (final a in rows) {
        atts[a['test_id'] as String] = a; // latest attempt wins
      }
    }
    return (tests, atts);
  }

  @override
  Widget build(BuildContext context) => AsyncView(
        future: _f,
        onRetry: () => setState(() => _f = _load()),
        builder: (data) {
          final (tests, atts) = data;
          if (tests.isEmpty) return const EmptyState(icon: Icons.quiz_outlined, title: 'No tests yet');
          return RefreshIndicator(
            onRefresh: () async => setState(() => _f = _load()),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: tests.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final t = tests[i];
                final a = atts[t['id']];
                final st = testState(t, a);
                return Card(
                  child: ListTile(
                    title: Text('${t['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        StatusPill(st.label, tone: st.tone),
                        Text('${t['duration_min']} min', style: const TextStyle(color: Brand.muted)),
                        if (a?['score'] != null && a?['submitted_at'] != null) Text('Score ${a!['score']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      ]),
                    ),
                    trailing: st.can == null ? null : const Icon(Icons.chevron_right),
                    onTap: st.can == null
                        ? null
                        : () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => TakeTestScreen(kind: widget.kind, testId: t['id'] as String)));
                            if (mounted) setState(() => _f = _load());
                          },
                  ),
                );
              },
            ),
          );
        },
      );
}

class _Tests extends StatelessWidget {
  const _Tests(this.iid);
  final String iid;
  @override
  Widget build(BuildContext context) => TestList(kind: TestKind.inst, filterCol: 'institute_id', filterVal: iid);
}
