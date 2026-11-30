import 'dart:async';

import 'package:flutter/material.dart';

import '../supa.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Timed MCQ test for an institute test ('inst') or a course test ('course').
/// Scoring happens on the server (RPCs start/submit); the app never sees the answer key
/// until the attempt is submitted (enforced by row-level security). Mirrors TakeTest.jsx.
class TestKind {
  const TestKind(this.tests, this.questions, this.keys, this.attempts, this.start, this.submit, this.summary);
  final String tests, questions, keys, attempts, start, submit, summary;

  static const inst = TestKind('inst_tests', 'inst_test_questions', 'inst_test_keys', 'inst_test_attempts',
      'inst_start_test', 'inst_submit_test', 'inst_test_summary');
  static const course = TestKind('course_tests', 'test_questions', 'test_keys', 'test_attempts', 'start_test',
      'submit_test', 'test_summary');
}

/// Same rules as testState() on the website.
({String label, String tone, String? can}) testState(Map<String, dynamic> t, Map<String, dynamic>? att) {
  final now = DateTime.now();
  final starts = DateTime.tryParse('${t['starts_at'] ?? ''}');
  final ends = DateTime.tryParse('${t['ends_at'] ?? ''}');
  if (att?['submitted_at'] != null) return (label: 'Completed', tone: 'green', can: 'result');
  if (starts != null && starts.isAfter(now)) return (label: 'Starts ${fmtDateTime(t['starts_at'])}', tone: 'amber', can: null);
  if (ends != null && ends.isBefore(now) && att == null) return (label: 'Closed', tone: 'red', can: null);
  if (att != null) return (label: 'In progress', tone: 'amber', can: 'resume');
  return (label: 'Live now', tone: 'teal', can: 'start');
}

class TakeTestScreen extends StatefulWidget {
  const TakeTestScreen({super.key, required this.kind, required this.testId});
  final TestKind kind;
  final String testId;

  @override
  State<TakeTestScreen> createState() => _TakeTestScreenState();
}

class _TakeTestScreenState extends State<TakeTestScreen> {
  static const _letters = 'ABCDEFGH';
  Map<String, dynamic>? _test;
  Map<String, dynamic>? _att;
  bool _loaded = false;
  String? _error;
  List<Map<String, dynamic>> _qs = [];
  final Map<String, int> _ans = {};
  final Set<String> _marked = {};
  int _cur = 0;
  bool _busy = false;
  int? _left;
  Timer? _timer;
  bool _submitted = false;
  // result
  Map<String, Map<String, dynamic>> _keys = {};
  Map<String, dynamic>? _summary;

  TestKind get k => widget.kind;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final t = await supa.from(k.tests).select().eq('id', widget.testId).maybeSingle();
      if (t == null) throw Exception('Test not found or not available to you');
      final uid = supa.auth.currentUser!.id;
      final rows = await supa.from(k.attempts).select().eq('test_id', widget.testId).eq('user_id', uid)
          .order('started_at', ascending: false).limit(1);
      final a = rows.isEmpty ? null : rows.first;
      _test = t;
      _att = a;
      if (a != null && a['submitted_at'] != null) {
        await _loadResult();
      } else if (a != null) {
        await _loadQuestions();
        _restoreAnswers(a);
        _startTimer();
      }
    } catch (e) {
      _error = errMsg(e);
    }
    if (mounted) setState(() => _loaded = true);
  }

  void _restoreAnswers(Map<String, dynamic> a) {
    final saved = a['answers'];
    if (saved is Map) {
      saved.forEach((q, v) {
        final n = int.tryParse('$v');
        if (n != null) _ans['$q'] = n;
      });
    }
  }

  Future<void> _loadQuestions() async {
    _qs = await supa.from(k.questions).select().eq('test_id', widget.testId).order('position').order('created_at');
  }

  Future<void> _loadResult() async {
    await _loadQuestions();
    final ids = _qs.map((q) => q['id'] as String).toList();
    if (ids.isNotEmpty) {
      final keys = await supa.from(k.keys).select().inFilter('question_id', ids);
      _keys = {for (final r in keys) r['question_id'] as String: r};
    }
    try {
      final s = await supa.rpc(k.summary, params: {'p_test': widget.testId});
      if (s is Map) _summary = Map<String, dynamic>.from(s);
    } catch (_) {/* rank is optional */}
  }

  void _startTimer() {
    final t = _test!, a = _att!;
    final started = DateTime.parse('${a['started_at']}');
    var end = started.add(Duration(minutes: ((t['duration_min'] ?? 60) as num).toInt()));
    final ends = DateTime.tryParse('${t['ends_at'] ?? ''}');
    if (ends != null && ends.isBefore(end)) end = ends;
    void tick() {
      final s = end.difference(DateTime.now()).inSeconds;
      if (!mounted) return;
      setState(() => _left = s < 0 ? 0 : s);
      if (s <= 0) _submit(auto: true);
    }
    tick();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    try {
      final a = await supa.rpc(k.start, params: {'p_test': widget.testId});
      _att = Map<String, dynamic>.from(a as Map);
      await _loadQuestions();
      _startTimer();
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _submit({bool auto = false}) async {
    if (_submitted) return;
    _submitted = true;
    _timer?.cancel();
    setState(() => _busy = true);
    try {
      final payload = _ans.map((q, v) => MapEntry(q, '$v'));
      final a = await supa.rpc(k.submit, params: {'p_test': widget.testId, 'p_answers': payload});
      _att = Map<String, dynamic>.from(a as Map);
      await _loadResult();
      if (mounted) toast(context, auto ? 'Time up! Your test was submitted.' : 'Test submitted');
    } catch (e) {
      _submitted = false;
      if (mounted) toast(context, errMsg(e), error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _confirmSubmit() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Submit test?'),
        content: Text('You answered ${_ans.length} of ${_qs.length} questions.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep going')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Submit')),
        ],
      ),
    );
    if (ok == true) _submit();
  }

  @override
  Widget build(BuildContext context) {
    final title = (_test?['title'] ?? 'Test') as String;
    if (!_loaded) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_error != null) {
      return Scaffold(appBar: AppBar(), body: EmptyState(icon: Icons.quiz_outlined, title: "Can't open this test", body: _error));
    }
    final att = _att;
    if (att != null && att['submitted_at'] != null) return _result(title);
    if (att == null) return _intro(title);
    return _attempt(title);
  }

  Widget _intro(String title) {
    final t = _test!;
    final st = testState(t, null);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Icon(Icons.quiz_outlined, size: 48, color: Brand.teal),
        const SizedBox(height: 12),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 16),
        Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
          _Info('Duration', '${t['duration_min']} min'),
          _Info('Correct', '+${t['marks_correct']}'),
          _Info('Wrong', '−${t['marks_wrong']}'),
          if (t['ends_at'] != null) _Info('Closes', fmtDateTime(t['ends_at'])),
        ]),
        if ((t['instructions'] ?? t['syllabus']) != null) ...[
          const SizedBox(height: 16),
          Text('${t['instructions'] ?? t['syllabus']}', style: const TextStyle(color: Brand.muted)),
        ],
        const SizedBox(height: 16),
        const Text('• The timer starts as soon as you begin and can\'t be paused.\n'
            '• Your answers are saved as you submit.\n'
            '• The test auto-submits when time runs out.'),
        const SizedBox(height: 24),
        if (st.can == 'start')
          FilledButton(onPressed: _busy ? null : _start, child: Text(_busy ? 'Starting…' : 'Start test'))
        else
          Center(child: StatusPill(st.label, tone: st.tone)),
      ]),
    );
  }

  Widget _attempt(String title) {
    if (_qs.isEmpty) {
      return Scaffold(appBar: AppBar(title: Text(title)), body: const EmptyState(icon: Icons.quiz_outlined, title: 'This test has no questions yet'));
    }
    final q = _qs[_cur];
    final id = q['id'] as String;
    final opts = strList(q['options']);
    final left = _left;
    final mm = left == null ? '--' : (left ~/ 60).toString().padLeft(2, '0');
    final ss = left == null ? '--' : (left % 60).toString().padLeft(2, '0');
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) toast(context, 'Submit the test to leave. The timer keeps running.');
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            Center(
              child: Text('$mm:$ss',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: (left ?? 999) < 120 ? Brand.red : Brand.ink)),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(onPressed: _busy ? null : _confirmSubmit, child: const Text('Submit')),
            ),
          ],
        ),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Row(children: [
            Text('Question ${_cur + 1} of ${_qs.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const Spacer(),
            if (q['chapter'] != null) StatusPill('${q['chapter']}'),
          ]),
          const SizedBox(height: 12),
          Text('${q['question']}', style: const TextStyle(fontSize: 16, height: 1.4)),
          if (q['image_url'] != null) ...[const SizedBox(height: 12), Image.network('${q['image_url']}')],
          const SizedBox(height: 16),
          ...List.generate(opts.length, (i) {
            final sel = _ans[id] == i;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() => _ans[id] = i),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: sel ? Brand.tealBg : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: sel ? Brand.teal : Brand.line, width: sel ? 2 : 1),
                  ),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_letters[i], style: TextStyle(fontWeight: FontWeight.w800, color: sel ? Brand.teal : Brand.muted)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(opts[i])),
                  ]),
                ),
              ),
            );
          }),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton(onPressed: _cur == 0 ? null : () => setState(() => _cur--), child: const Text('Prev')),
            OutlinedButton(onPressed: () => setState(() => _ans.remove(id)), child: const Text('Clear')),
            OutlinedButton(
              onPressed: () => setState(() => _marked.contains(id) ? _marked.remove(id) : _marked.add(id)),
              child: Text(_marked.contains(id) ? 'Marked' : 'Mark for review'),
            ),
            FilledButton(onPressed: _cur == _qs.length - 1 ? null : () => setState(() => _cur++), child: const Text('Next')),
          ]),
          const SectionTitle('All questions'),
          Wrap(spacing: 8, runSpacing: 8, children: List.generate(_qs.length, (i) {
            final qid = _qs[i]['id'] as String;
            final done = _ans.containsKey(qid);
            final mark = _marked.contains(qid);
            return InkWell(
              onTap: () => setState(() => _cur = i),
              child: Container(
                width: 44, height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: mark ? const Color(0xFFFDF3E1) : done ? Brand.tealBg : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: i == _cur ? Brand.teal : Brand.line, width: i == _cur ? 2 : 1),
                ),
                child: Text('${i + 1}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            );
          })),
        ]),
      ),
    );
  }

  Widget _result(String title) {
    final a = _att!;
    final s = _summary ?? {};
    final total = _qs.length * ((_test!['marks_correct'] ?? 0) as num);
    final answers = a['answers'] is Map ? Map<String, dynamic>.from(a['answers'] as Map) : <String, dynamic>{};
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              const Text('Your result', style: TextStyle(color: Brand.muted)),
              const SizedBox(height: 6),
              Text('${a['score']} / $total', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Brand.teal)),
              const SizedBox(height: 12),
              Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
                _Info('Correct', '${a['correct'] ?? 0}'),
                _Info('Wrong', '${a['wrong'] ?? 0}'),
                _Info('Skipped', '${a['skipped'] ?? 0}'),
                if (s['my_rank'] != null) _Info('Rank', '#${s['my_rank']} of ${s['participants']}'),
              ]),
              if ((s['participants'] ?? 0) is num && (s['participants'] ?? 0) > 0) ...[
                const SizedBox(height: 10),
                Text('Topper: ${s['topper']} · Average: ${s['average']}', style: const TextStyle(color: Brand.muted)),
              ],
            ]),
          ),
        ),
        const SectionTitle('Solutions'),
        ...List.generate(_qs.length, (i) {
          final q = _qs[i];
          final key = _keys[q['id']];
          final correct = (key?['correct'] as num?)?.toInt();
          final mine = int.tryParse('${answers[q['id']] ?? ''}');
          final opts = strList(q['options']);
          final verdict = mine == null ? ('Skipped', 'gray') : mine == correct ? ('Correct', 'green') : ('Wrong', 'red');
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Text('Q${i + 1}.', style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(width: 8), StatusPill(verdict.$1, tone: verdict.$2)]),
                  const SizedBox(height: 8),
                  Text('${q['question']}'),
                  const SizedBox(height: 8),
                  ...List.generate(opts.length, (j) {
                    final right = j == correct;
                    final wrongPick = j == mine && !right;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: right ? const Color(0xFFE6F6ED) : wrongPick ? const Color(0xFFFDECEC) : Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Brand.line),
                      ),
                      child: Row(children: [Text(_letters[j], style: const TextStyle(fontWeight: FontWeight.w700)), const SizedBox(width: 10), Expanded(child: Text(opts[j]))]),
                    );
                  }),
                  if (key?['explanation'] != null) ...[
                    const SizedBox(height: 6),
                    Text('Explanation: ${key!['explanation']}', style: const TextStyle(color: Brand.ink2)),
                  ],
                ]),
              ),
            ),
          );
        }),
      ]),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Brand.line)),
        child: Column(children: [
          Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(label, style: const TextStyle(color: Brand.muted, fontSize: 12)),
        ]),
      );
}
