import 'package:flutter/material.dart';

import '../supa.dart';
import '../theme.dart';
import '../widgets/async_view.dart';
import '../widgets/common.dart';
import 'classroom_screen.dart' show TestList, openStorageFile;
import 'take_test_screen.dart';

/// Content of a course the student is enrolled in: Videos (recorded + live), Notes, Tests.
/// Access is enforced by row-level security (only paid enrolments can read these rows).
class CoursePageScreen extends StatelessWidget {
  const CoursePageScreen({super.key, required this.course});
  final Map<String, dynamic> course;

  String get slug => course['slug'] as String;

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: Text('${course['title']}', maxLines: 1, overflow: TextOverflow.ellipsis),
            bottom: const TabBar(tabs: [Tab(text: 'Videos'), Tab(text: 'Notes'), Tab(text: 'Tests')]),
          ),
          body: TabBarView(children: [
            _Videos(slug),
            _Notes(slug),
            TestList(kind: TestKind.course, filterCol: 'course_slug', filterVal: slug),
          ]),
        ),
      );
}

class _Videos extends StatefulWidget {
  const _Videos(this.slug);
  final String slug;
  @override
  State<_Videos> createState() => _VideosState();
}

class _VideosState extends State<_Videos> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() =>
      supa.from('course_videos').select().eq('course_slug', widget.slug).order('created_at', ascending: false);

  @override
  Widget build(BuildContext context) => AsyncView<List<Map<String, dynamic>>>(
        future: _f,
        onRetry: () => setState(() => _f = _load()),
        builder: (rows) {
          if (rows.isEmpty) return const EmptyState(icon: Icons.ondemand_video_outlined, title: 'No videos yet', body: 'Your mentor will add classes here.');
          final live = rows.where((r) => r['kind'] == 'live').toList()
            ..sort((a, b) => '${a['starts_at']}'.compareTo('${b['starts_at']}'));
          final rec = rows.where((r) => r['kind'] != 'live').toList();
          return ListView(padding: const EdgeInsets.all(16), children: [
            if (live.isNotEmpty) ...[
              const Text('Live classes', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 8),
              ...live.map((r) => _VideoTile(r, live: true)),
              const SizedBox(height: 12),
            ],
            if (rec.isNotEmpty) ...[
              const Text('Recorded', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 8),
              ...rec.map((r) => _VideoTile(r)),
            ],
          ]);
        },
      );
}

class _VideoTile extends StatelessWidget {
  const _VideoTile(this.r, {this.live = false});
  final Map<String, dynamic> r;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final yt = r['youtube_id'] as String?;
    final sub = [
      if (live && r['starts_at'] != null) fmtDateTime(r['starts_at']),
      if (r['chapter'] != null) '${r['chapter']}',
      if (r['duration_min'] != null) '${r['duration_min']} min',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: yt == null || yt.isEmpty
              ? () => toast(context, live ? 'The link will appear when the class starts' : 'Video not available yet')
              : () => openUrl('https://www.youtube.com/watch?v=$yt'),
          child: Row(children: [
            SizedBox(
              width: 120,
              height: 72,
              child: yt == null || yt.isEmpty
                  ? Container(color: Brand.tealBg, child: const Icon(Icons.play_circle_outline, color: Brand.teal))
                  : Stack(fit: StackFit.expand, children: [
                      Image.network('https://img.youtube.com/vi/$yt/mqdefault.jpg', fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(color: Brand.tealBg)),
                      const Center(child: Icon(Icons.play_circle_fill, color: Colors.white, size: 32)),
                    ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (live) const StatusPill('LIVE', tone: 'red'),
                  Text('${r['title']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (sub.isNotEmpty) Text(sub, style: const TextStyle(color: Brand.muted, fontSize: 12)),
                ]),
              ),
            ),
            const SizedBox(width: 8),
          ]),
        ),
      ),
    );
  }
}

class _Notes extends StatefulWidget {
  const _Notes(this.slug);
  final String slug;
  @override
  State<_Notes> createState() => _NotesState();
}

class _NotesState extends State<_Notes> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() =>
      supa.from('course_notes').select().eq('course_slug', widget.slug).order('created_at', ascending: false);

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
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.picture_as_pdf_outlined, color: Brand.red),
                      title: Text('${r['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: r['chapter'] == null ? null : Text('${r['chapter']}'),
                      trailing: const Icon(Icons.open_in_new),
                      onTap: () => openStorageFile(context, 'course-files', '${r['file_path']}'),
                    ),
                  );
                },
              ),
      );
}
