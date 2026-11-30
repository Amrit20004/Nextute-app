import 'package:flutter/material.dart';

import '../config.dart';
import '../models/institute.dart';
import '../supa.dart';
import '../theme.dart';
import '../widgets/async_view.dart';
import '../widgets/common.dart';
import '../widgets/institute_card.dart';
import 'classroom_screen.dart';
import 'course_page_screen.dart';
import 'courses_screen.dart';
import 'institute_detail_screen.dart';

/// "My learning": my institutes (classroom), upcoming classes, my courses,
/// shortlist, my enquiries and mentorship requests. Same data as Learn.jsx.
class LearnScreen extends StatefulWidget {
  const LearnScreen({super.key, required this.onExplore});
  final VoidCallback onExplore;
  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnData {
  _LearnData(this.members, this.courses, this.upcoming, this.saved, this.queries, this.mentorship);
  final List<Map<String, dynamic>> members, courses, upcoming, queries, mentorship;
  final List<Institute> saved;
}

class _LearnScreenState extends State<LearnScreen> {
  late Future<_LearnData> _f = _load();

  Future<_LearnData> _load() async {
    final uid = supa.auth.currentUser!.id;
    final results = await Future.wait<List<Map<String, dynamic>>>([
      supa.from('institute_members').select('*, institutes(id,name,slug,area,city,cover_image)').eq('student_id', uid).order('created_at', ascending: false),
      supa.from('course_enrollments').select('*, courses(*)').eq('user_id', uid).eq('status', 'paid'),
      supa.from('shortlists').select('institutes(${AppConfig.instituteCardColumns})').eq('student_id', uid),
      supa.from('queries').select('*, institutes(name,slug)').eq('student_id', uid).order('created_at', ascending: false).limit(20),
      supa.from('mentorship_requests').select().eq('user_id', uid).order('created_at', ascending: false).limit(10),
    ]);
    final members = results[0];
    final approved = members.where((m) => m['status'] == 'approved').map((m) => m['institute_id'] as String).toList();
    var upcoming = <Map<String, dynamic>>[];
    if (approved.isNotEmpty) {
      upcoming = await supa
          .from('inst_planner')
          .select('*, institutes(name)')
          .inFilter('institute_id', approved)
          .gte('starts_at', DateTime.now().toUtc().toIso8601String())
          .order('starts_at')
          .limit(5);
    }
    final saved = results[2].where((r) => r['institutes'] != null).map((r) => Institute(Map<String, dynamic>.from(r['institutes'] as Map))).toList();
    return _LearnData(members, results[1], upcoming, saved, results[3], results[4]);
  }

  Future<void> _refresh() async {
    setState(() => _f = _load());
    await _f;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('My learning', style: TextStyle(fontWeight: FontWeight.w800))),
        body: RefreshIndicator(
          onRefresh: _refresh,
          child: AsyncView<_LearnData>(
            future: _f,
            onRetry: _refresh,
            builder: (d) => ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
              const SectionTitle('My institutes'),
              if (d.members.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Study at a coaching institute?', style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      const Text('Find it on Explore and tap "join classroom" to get its planner, notes, lectures and tests here.', style: TextStyle(color: Brand.muted)),
                      const SizedBox(height: 10),
                      OutlinedButton(onPressed: widget.onExplore, child: const Text('Find my institute')),
                    ]),
                  ),
                )
              else
                ...d.members.map((m) {
                  final inst = (m['institutes'] ?? {}) as Map;
                  final status = '${m['status']}';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: ListTile(
                        leading: CircleAvatar(backgroundColor: Brand.tealBg, child: Text('${inst['name'] ?? '?'}'.substring(0, 1), style: const TextStyle(color: Brand.teal, fontWeight: FontWeight.w800))),
                        title: Text('${inst['name'] ?? 'Institute'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text([inst['area'], inst['city']].where((e) => e != null).join(', ')),
                        trailing: status == 'approved' ? const Icon(Icons.chevron_right) : StatusPill(status == 'pending' ? 'Pending' : status, tone: statusTone(status)),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => status == 'approved'
                                ? ClassroomScreen(instituteId: '${m['institute_id']}', name: '${inst['name']}')
                                : InstituteDetailScreen(slug: '${inst['slug']}'),
                          ),
                        ).then((_) => _refresh()),
                      ),
                    ),
                  );
                }),
              if (d.upcoming.isNotEmpty) ...[
                const SectionTitle('Upcoming classes'),
                ...d.upcoming.map((p) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          leading: const Icon(Icons.event, color: Brand.teal),
                          title: Text('${p['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('${fmtDateTime(p['starts_at'])} · ${(p['institutes'] ?? {})['name'] ?? ''}'),
                          trailing: p['meeting_url'] != null ? IconButton(icon: const Icon(Icons.videocam_outlined), tooltip: 'Join', onPressed: () => openUrl('${p['meeting_url']}')) : null,
                        ),
                      ),
                    )),
              ],
              Row(children: [
                const Expanded(child: SectionTitle('My courses')),
                TextButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CoursesScreen())).then((_) => _refresh()),
                  child: const Text('All courses'),
                ),
              ]),
              if (d.courses.isEmpty)
                const Text('You haven\'t enrolled in a course yet.', style: TextStyle(color: Brand.muted))
              else
                ...d.courses.where((e) => e['courses'] != null).map((e) {
                  final c = Map<String, dynamic>.from(e['courses'] as Map);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: ListTile(
                        leading: const Icon(Icons.play_circle_fill, color: Brand.green, size: 36),
                        title: Text('${c['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: c['mentor_name'] != null ? Text('Mentor: ${c['mentor_name']}') : null,
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CoursePageScreen(course: c))),
                      ),
                    ),
                  );
                }),
              if (d.saved.isNotEmpty) ...[
                const SectionTitle('Saved institutes'),
                ...d.saved.map((i) => Padding(padding: const EdgeInsets.only(bottom: 12), child: InstituteCard(i: i))),
              ],
              if (d.queries.isNotEmpty) ...[
                const SectionTitle('My enquiries'),
                ...d.queries.map((q) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          title: Text('${(q['institutes'] ?? {})['name'] ?? 'Institute'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text([fmtDate(q['created_at']), if (q['institute_note'] != null) 'Reply: ${q['institute_note']}'].join('\n')),
                          trailing: StatusPill('${q['status'] ?? 'new'}', tone: statusTone('${q['status']}')),
                        ),
                      ),
                    )),
              ],
              if (d.mentorship.isNotEmpty) ...[
                const SectionTitle('Mentorship requests'),
                ...d.mentorship.map((m) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          title: Text('${m['exam'] ?? 'Mentorship'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text([fmtDate(m['created_at']), if (m['admin_note'] != null) '${m['admin_note']}'].join('\n')),
                          trailing: StatusPill('${m['status'] ?? 'new'}', tone: statusTone('${m['status']}')),
                        ),
                      ),
                    )),
              ],
            ]),
          ),
        ),
      );
}
