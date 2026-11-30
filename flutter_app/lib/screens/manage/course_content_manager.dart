import 'package:flutter/material.dart';

import '../../supa.dart';
import '../../theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../classroom_screen.dart' show openStorageFile;
import 'tests_manager.dart';

/// Course content manager for mentors (assigned courses) and admin (CourseContent.jsx).
class CourseContentManager extends StatelessWidget {
  const CourseContentManager({super.key, required this.slug, this.title});
  final String slug;
  final String? title;

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 4,
        child: Scaffold(
          appBar: AppBar(
            title: Text(title ?? slug, maxLines: 1, overflow: TextOverflow.ellipsis),
            bottom: const TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
              Tab(text: 'Lectures'),
              Tab(text: 'Notes'),
              Tab(text: 'Tests'),
              Tab(text: 'Students'),
            ]),
          ),
          body: TabBarView(children: [
            _Videos(slug),
            _Notes(slug),
            TestsManager(cfg: TestCfg.course(slug)),
            _Students(slug),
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
  Future<List<Map<String, dynamic>>> _load() => supa
      .from('course_videos')
      .select()
      .eq('course_slug', widget.slug)
      .order('starts_at', ascending: false, nullsFirst: false)
      .order('created_at', ascending: false);
  void _reload() => setState(() => _f = _load());

  Future<void> _edit([Map<String, dynamic>? v]) async {
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => _VideoForm(slug: widget.slug, item: v)));
    if (ok == true) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add), label: const Text('Add lecture')),
        body: AsyncView<List<Map<String, dynamic>>>(
          future: _f,
          onRetry: _reload,
          builder: (rows) => rows.isEmpty
              ? const EmptyState(icon: Icons.ondemand_video_outlined, title: 'No lectures yet', body: 'Add live classes (YouTube Live link) or recorded lectures (unlisted YouTube links).')
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                  children: rows
                      .map((v) => RowCard(
                            leading: Icon(v['kind'] == 'live' ? Icons.sensors : Icons.play_circle_fill, color: v['kind'] == 'live' ? Brand.red : Brand.teal, size: 32),
                            title: '${v['title']}',
                            lines: [
                              [v['kind'] == 'live' ? 'Live' : 'Recorded', v['chapter'], if (v['starts_at'] != null) fmtDateTime(v['starts_at']), '${v['duration_min'] ?? 60} min']
                                  .where((e) => e != null)
                                  .join(' · '),
                            ],
                            onTap: v['youtube_id'] != null ? () => openUrl('https://www.youtube.com/watch?v=${v['youtube_id']}') : null,
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              IconButton(icon: const Icon(Icons.edit_outlined), tooltip: 'Edit', onPressed: () => _edit(v)),
                              IconButton(
                                icon: const Icon(Icons.delete_outline),
                                tooltip: 'Delete',
                                onPressed: () async {
                                  if (!await confirm(context, 'Delete "${v['title']}"?')) return;
                                  try {
                                    await supa.from('course_videos').delete().eq('id', v['id']);
                                    _reload();
                                  } catch (e) {
                                    if (context.mounted) toast(context, errMsg(e), error: true);
                                  }
                                },
                              ),
                            ]),
                          ))
                      .toList(),
                ),
        ),
      );
}

class _VideoForm extends StatefulWidget {
  const _VideoForm({required this.slug, this.item});
  final String slug;
  final Map<String, dynamic>? item;
  @override
  State<_VideoForm> createState() => _VideoFormState();
}

class _VideoFormState extends State<_VideoForm> {
  final _key = GlobalKey<FormState>();
  late final i = widget.item ?? {};
  late final _title = TextEditingController(text: '${i['title'] ?? ''}');
  late final _chapter = TextEditingController(text: '${i['chapter'] ?? ''}');
  late final _desc = TextEditingController(text: '${i['description'] ?? ''}');
  late final _url = TextEditingController(text: i['youtube_id'] != null ? 'https://youtu.be/${i['youtube_id']}' : '');
  late final _dur = TextEditingController(text: '${i['duration_min'] ?? 60}');
  late String _kind = '${i['kind'] ?? 'recorded'}';
  late DateTime? _at = parseLocal(i['starts_at']);
  bool _busy = false;

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    final yid = youtubeId(_url.text.trim());
    if (yid == null) return toast(context, 'Paste a valid YouTube link', error: true);
    setState(() => _busy = true);
    final row = {
      'course_slug': widget.slug,
      'title': _title.text.trim(),
      'chapter': nullIfEmpty(_chapter.text),
      'description': nullIfEmpty(_desc.text),
      'youtube_id': yid,
      'kind': _kind,
      'starts_at': toIso(_at),
      'duration_min': int.tryParse(_dur.text) ?? 60,
    };
    try {
      if (widget.item?['id'] != null) {
        await supa.from('course_videos').update(row).eq('id', widget.item!['id']);
      } else {
        await supa.from('course_videos').insert(row);
      }
      if (!mounted) return;
      toast(context, 'Lecture saved');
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
        title: widget.item?['id'] != null ? 'Edit lecture' : 'Add lecture',
        formKey: _key,
        busy: _busy,
        onSave: _save,
        children: [
          Fld(_title, 'Title', required: true),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'recorded', label: Text('Recorded')), ButtonSegment(value: 'live', label: Text('Live class'))],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
          const SizedBox(height: 12),
          Fld(_chapter, 'Chapter'),
          Fld(_url, 'YouTube link', hint: 'https://youtu.be/…', required: true),
          DateTimeFld(label: _kind == 'live' ? 'Live at (optional)' : 'Published at (optional)', value: _at, onChanged: (v) => setState(() => _at = v)),
          Fld(_dur, 'Duration (min)', number: true),
          Fld(_desc, 'Description', lines: 2),
        ],
      );
}

class _Notes extends StatefulWidget {
  const _Notes(this.slug);
  final String slug;
  @override
  State<_Notes> createState() => _NotesState();
}

class _NotesState extends State<_Notes> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => supa.from('course_notes').select().eq('course_slug', widget.slug).order('created_at', ascending: false);
  void _reload() => setState(() => _f = _load());

  Future<void> _upload() async {
    final title = TextEditingController(), chapter = TextEditingController();
    PickedFile? file;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Upload notes'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')),
            const SizedBox(height: 8),
            TextField(controller: chapter, decoration: const InputDecoration(labelText: 'Chapter')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final f = await pickFile(ext: const ['pdf', 'jpg', 'jpeg', 'png', 'doc', 'docx', 'ppt', 'pptx']);
                if (f != null) setS(() => file = f);
              },
              icon: const Icon(Icons.attach_file),
              label: Text(file == null ? 'Choose file (max 50 MB)' : '${file!.name} · ${bytesLabel(file!.size)}'),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: title.text.trim().isEmpty || file == null ? null : () => Navigator.pop(ctx, true), child: const Text('Upload')),
          ],
        ),
      ),
    );
    if (go != true || file == null || !mounted) return;
    toast(context, 'Uploading…');
    try {
      final path = await uploadPicked('course-files', widget.slug, file!);
      await supa.from('course_notes').insert({
        'course_slug': widget.slug,
        'title': title.text.trim(),
        'chapter': nullIfEmpty(chapter.text),
        'file_path': path,
        'file_name': file!.name,
        'size_bytes': file!.size,
      });
      if (mounted) toast(context, 'Notes uploaded');
      _reload();
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(onPressed: _upload, icon: const Icon(Icons.upload_file), label: const Text('Upload notes')),
        body: AsyncView<List<Map<String, dynamic>>>(
          future: _f,
          onRetry: _reload,
          builder: (rows) => rows.isEmpty
              ? const EmptyState(icon: Icons.description_outlined, title: 'No notes yet')
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                  children: rows
                      .map((n) => RowCard(
                            leading: const Icon(Icons.picture_as_pdf_outlined, color: Brand.red, size: 30),
                            title: '${n['title']}',
                            lines: [[n['chapter'], fmtDate(n['created_at']), bytesLabel(n['size_bytes'] as num?)].where((e) => e != null && '$e'.isNotEmpty).join(' · ')],
                            onTap: () => openStorageFile(context, 'course-files', '${n['file_path']}'),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline),
                              tooltip: 'Delete',
                              onPressed: () async {
                                if (!await confirm(context, 'Delete "${n['title']}"?')) return;
                                try {
                                  await supa.storage.from('course-files').remove(['${n['file_path']}']);
                                  await supa.from('course_notes').delete().eq('id', n['id']);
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

class _Students extends StatelessWidget {
  const _Students(this.slug);
  final String slug;
  @override
  Widget build(BuildContext context) => AsyncView<List<Map<String, dynamic>>>(
        future: supa.from('course_enrollments').select().eq('course_slug', slug).eq('status', 'paid').order('paid_at', ascending: false),
        builder: (rows) => rows.isEmpty
            ? const EmptyState(icon: Icons.people_outline, title: 'No enrolled students yet')
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => shareCsv('$slug-students', [
                        ['Name', 'Phone', 'Email', 'Enrolled'],
                        ...rows.map((e) => [e['name'], e['phone'], e['email'], fmtDate(e['paid_at'] ?? e['created_at'])]),
                      ]),
                      icon: const Icon(Icons.download),
                      label: const Text('CSV'),
                    ),
                  ),
                  ...rows.map((e) => RowCard(
                        title: '${e['name'] ?? 'Student'}',
                        lines: [[e['phone'], e['email']].where((x) => x != null).join(' · '), 'Enrolled ${fmtDate(e['paid_at'] ?? e['created_at'])}'],
                        trailing: e['phone'] != null ? IconButton(icon: const Icon(Icons.call), tooltip: 'Call', onPressed: () => openUrl('tel:${e['phone']}')) : null,
                      )),
                ],
              ),
      );
}
