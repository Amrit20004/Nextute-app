import 'package:flutter/material.dart';

import '../supa.dart';
import '../theme.dart';
import '../widgets/async_view.dart';
import '../widgets/institute_card.dart' show Pill;
import 'course_page_screen.dart';
import '../widgets/checkout_sheet.dart';

/// Course catalogue with "Enrolled" badges.
/// Buying uses Google Play billing (with Razorpay as a user-choice option in India).
class CoursesScreen extends StatefulWidget {
  const CoursesScreen({super.key});

  @override
  State<CoursesScreen> createState() => _CoursesScreenState();
}

class _Courses {
  _Courses(this.courses, this.enrolled);
  final List<Map<String, dynamic>> courses;
  final Set<String> enrolled;
}

class _CoursesScreenState extends State<CoursesScreen> {
  late Future<_Courses> _future = _load();

  Future<_Courses> _load() async {
    final uid = supa.auth.currentUser!.id;
    final courses = await supa.from('courses').select().eq('is_active', true).order('created_at', ascending: false);
    final mine = await supa.from('course_enrollments').select('course_slug').eq('user_id', uid).eq('status', 'paid');
    return _Courses(courses, mine.map((e) => e['course_slug'] as String).toSet());
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Courses', style: TextStyle(fontWeight: FontWeight.w800))),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: AsyncView<_Courses>(
          future: _future,
          onRetry: _refresh,
          builder: (d) {
            if (d.courses.isEmpty) {
              return ListView(padding: const EdgeInsets.all(32), children: const [
                Icon(Icons.play_circle_outline, size: 48, color: Brand.muted),
                SizedBox(height: 12),
                Text('New courses coming soon', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700)),
              ]);
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: d.courses.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, k) {
                final c = d.courses[k];
                final enrolled = d.enrolled.contains(c['slug']);
                final cover = c['cover_image'] as String?;
                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                  onTap: enrolled
                      ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => CoursePageScreen(course: c)))
                      : () => showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            builder: (_) => DraggableScrollableSheet(
                              expand: false,
                              initialChildSize: 0.6,
                              builder: (_, sc) => ListView(controller: sc, padding: const EdgeInsets.all(20), children: [
                                Text('${c['title']}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                                const SizedBox(height: 6),
                                Text([c['exam'], c['duration_label'], c['language'], if (c['batch_start'] != null) 'Starts ${c['batch_start']}'].where((e) => e != null).join(' · '),
                                    style: const TextStyle(color: Brand.muted)),
                                if (c['description'] != null) ...[const SizedBox(height: 12), Text('${c['description']}')],
                                ...strList(c['highlights']).map((h) => Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        const Icon(Icons.check_circle, color: Brand.green, size: 20),
                                        const SizedBox(width: 8),
                                        Expanded(child: Text(h)),
                                      ]),
                                    )),
                              ]),
                            ),
                          ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (cover != null && cover.isNotEmpty)
                      AspectRatio(aspectRatio: 16 / 7, child: Image.network(cover, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Wrap(spacing: 6, children: [
                          Pill(enrolled ? 'Enrolled' : (c['batch_start'] != null ? 'Starts ${c['batch_start']}' : 'Open'),
                              tone: const Color(0xFFE6F6ED), text: Brand.green),
                          if (c['exam'] != null) Pill('${c['exam']}', tone: Brand.tealBg, text: Brand.teal),
                        ]),
                        const SizedBox(height: 8),
                        Text('${c['title']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        if (c['mentor_name'] != null) Text('Mentor: ${c['mentor_name']}', style: const TextStyle(color: Brand.muted)),
                        const SizedBox(height: 10),
                        if (enrolled)
                          const Text('Tap to open your videos, notes and tests.', style: TextStyle(color: Brand.muted, fontSize: 13))
                        else
                          Row(children: [
                            Text(inr(c['price'] as num?), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                            if ((c['original_price'] ?? 0) > (c['price'] ?? 0)) ...[
                              const SizedBox(width: 6),
                              Text(inr(c['original_price'] as num?), style: const TextStyle(color: Brand.muted, decoration: TextDecoration.lineThrough)),
                            ],
                            const Spacer(),
                            FilledButton(
                              onPressed: () async {
                                final ok = await showModalBottomSheet<bool>(
                                  context: context,
                                  isScrollControlled: true,
                                  builder: (_) => CheckoutSheet.course(
                                    title: '${c['title']}',
                                    amount: (c['price'] ?? 0) as num,
                                    productId: c['play_product_id'] as String?,
                                    courseSlug: '${c['slug']}',
                                  ),
                                );
                                if (ok == true) _refresh();
                              },
                              child: const Text('Enroll'),
                            ),
                          ]),
                      ]),
                    ),
                  ]),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
