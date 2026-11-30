import 'package:flutter/material.dart';

import '../config.dart';
import '../models/institute.dart';
import '../supa.dart';
import '../theme.dart';
import '../widgets/async_view.dart';
import '../widgets/institute_card.dart';

/// Search + filters work on the loaded list, exactly like Explore.jsx on the website.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  late Future<List<Institute>> _future = _load();
  String _q = '';
  String? _exam;
  String? _city;
  String? _mode;
  String _sort = 'top';

  Future<List<Institute>> _load() async {
    final rows = await supa.from('institutes').select(AppConfig.instituteCardColumns).eq('status', 'approved').limit(500);
    return rows.map((r) => Institute(r)).toList();
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future;
  }

  List<Institute> _filter(List<Institute> all) {
    final words = _q.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final r = all.where((i) {
      final hay = [i.name, i.area, i.city, i.tagline, ...i.exams, ...i.subjects, ...i.classes]
          .whereType<String>()
          .join(' ')
          .toLowerCase();
      if (words.any((w) => !hay.contains(w))) return false;
      if (_exam != null && !i.exams.any((e) => e.toLowerCase().contains(_exam!.toLowerCase()))) return false;
      if (_city != null && i.city != _city) return false;
      if (_mode != null && i.mode != _mode) return false;
      return true;
    }).toList();
    switch (_sort) {
      case 'fee':
        r.sort((a, b) => (a.feeMin ?? 1e9).compareTo(b.feeMin ?? 1e9));
      case 'reviews':
        r.sort((a, b) => b.reviewCount - a.reviewCount);
      case 'name':
        r.sort((a, b) => a.name.compareTo(b.name));
      default:
        r.sort(Institute.compareTop);
    }
    return r;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Explore institutes', style: TextStyle(fontWeight: FontWeight.w800))),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: AsyncView<List<Institute>>(
          future: _future,
          onRetry: _refresh,
          builder: (all) {
            final exams = {for (final i in all) ...i.exams}.toList()..sort();
            final cities = {for (final i in all) if (i.city != null) i.city!}.toList()..sort();
            final list = _filter(all);
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search by name, area, exam or subject',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _q = v),
                ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    _Drop(label: 'Exam', value: _exam, options: exams, onChanged: (v) => setState(() => _exam = v)),
                    const SizedBox(width: 8),
                    _Drop(label: 'City', value: _city, options: cities, onChanged: (v) => setState(() => _city = v)),
                    const SizedBox(width: 8),
                    _Drop(label: 'Mode', value: _mode, options: const ['Offline', 'Online', 'Hybrid'], onChanged: (v) => setState(() => _mode = v)),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: _sort,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(value: 'top', child: Text('Sort: Top')),
                        DropdownMenuItem(value: 'fee', child: Text('Sort: Lowest fee')),
                        DropdownMenuItem(value: 'reviews', child: Text('Sort: Most reviews')),
                        DropdownMenuItem(value: 'name', child: Text('Sort: Name')),
                      ],
                      onChanged: (v) => setState(() => _sort = v ?? 'top'),
                    ),
                  ]),
                ),
                const SizedBox(height: 8),
                Text('${list.length} institutes', style: const TextStyle(color: Brand.muted)),
                const SizedBox(height: 8),
                if (list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('No institutes match these filters.', textAlign: TextAlign.center),
                  )
                else
                  ...list.map((i) => Padding(padding: const EdgeInsets.only(bottom: 12), child: InstituteCard(i: i))),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Drop extends StatelessWidget {
  const _Drop({required this.label, required this.value, required this.options, required this.onChanged});
  final String label;
  final String? value;
  final List<String> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButton<String?>(
      value: value,
      hint: Text(label),
      underline: const SizedBox.shrink(),
      items: [
        DropdownMenuItem<String?>(value: null, child: Text('All ${label.toLowerCase()}s')),
        ...options.map((o) => DropdownMenuItem<String?>(value: o, child: Text(o))),
      ],
      onChanged: onChanged,
    );
  }
}
