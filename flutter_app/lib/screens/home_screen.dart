import 'package:flutter/material.dart';

import '../config.dart';
import '../models/institute.dart';
import '../supa.dart';
import '../theme.dart';
import '../widgets/async_view.dart';
import '../widgets/institute_card.dart';
import '../widgets/logo.dart';
import 'courses_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onExplore});
  final VoidCallback onExplore;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeData {
  _HomeData(this.institutes, this.stats);
  final List<Institute> institutes;
  final Map<String, dynamic> stats;
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<_HomeData> _future = _load();

  Future<_HomeData> _load() async {
    final rows = await supa.from('institutes').select(AppConfig.instituteCardColumns).eq('status', 'approved').limit(60);
    final list = rows.map((r) => Institute(r)).toList()..sort(Institute.compareTop);
    Map<String, dynamic> stats = {};
    try {
      final s = await supa.rpc('platform_stats');
      if (s is Map) stats = Map<String, dynamic>.from(s);
    } catch (_) {/* stats are optional */}
    return _HomeData(list.take(6).toList(), stats);
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const NextuteLogo(height: 22)),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: AsyncView<_HomeData>(
          future: _future,
          onRetry: _refresh,
          builder: (d) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Brand.navy, Brand.teal]),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Find the right coaching near you',
                      style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  const Text('Compare institutes, learn from IIT & AIIMS mentors and take tests.',
                      style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Brand.navy),
                    onPressed: widget.onExplore,
                    icon: const Icon(Icons.search),
                    label: const Text('Explore institutes'),
                  ),
                ]),
              ),
              if (d.stats.isNotEmpty) ...[
                const SizedBox(height: 16),
                Row(children: [
                  _Stat('Institutes', d.stats['institutes']),
                  const SizedBox(width: 10),
                  _Stat('Areas', d.stats['areas']),
                  const SizedBox(width: 10),
                  _Stat('Students', d.stats['students']),
                ]),
              ],
              const SizedBox(height: 16),
              Card(
                child: ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFFE6F6ED), child: Icon(Icons.play_circle_fill, color: Brand.green)),
                  title: const Text('Courses by top mentors', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Live + recorded classes, notes and tests'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CoursesScreen())),
                ),
              ),
              const SizedBox(height: 24),
              Row(children: [
                Text('Top institutes', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                const Spacer(),
                TextButton(onPressed: widget.onExplore, child: const Text('See all')),
              ]),
              const SizedBox(height: 8),
              if (d.institutes.isEmpty)
                const Text('Institutes are coming soon.', style: TextStyle(color: Brand.muted))
              else
                ...d.institutes.map((i) => Padding(padding: const EdgeInsets.only(bottom: 12), child: InstituteCard(i: i))),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final dynamic value;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${value ?? 0}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Brand.teal)),
              Text(label, style: const TextStyle(color: Brand.muted, fontSize: 12)),
            ]),
          ),
        ),
      );
}
