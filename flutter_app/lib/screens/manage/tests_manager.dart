import 'package:flutter/material.dart';

import '../../supa.dart';
import '../../theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';

const _letters = 'ABCDEFGH';

/// Institute tests or Nextute course tests share this editor (DashTests.jsx).
class TestCfg {
  TestCfg._(this.tests, this.q, this.keys, this.att, this.ownerCol, this.ownerVal, this.hasSubject, this.notesCol);
  final String tests, q, keys, att, ownerCol, ownerVal, notesCol;
  final bool hasSubject;

  factory TestCfg.institute(String instituteId) => TestCfg._('inst_tests', 'inst_test_questions', 'inst_test_keys',
      'inst_test_attempts', 'institute_id', instituteId, true, 'instructions');
  factory TestCfg.course(String slug) =>
      TestCfg._('course_tests', 'test_questions', 'test_keys', 'test_attempts', 'course_slug', slug, false, 'syllabus');

  bool get isInstitute => tests == 'inst_tests';

  Future<List<Map<String, dynamic>>> results(String testId) async {
    if (isInstitute) {
      final r = await supa.rpc('inst_test_results', params: {'p_test': testId});
      return (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    final att = await supa.from('test_attempts').select().eq('test_id', testId).not('submitted_at', 'is', null).order('score', ascending: false);
    final enr = await supa.from('course_enrollments').select('user_id,name,phone').eq('course_slug', ownerVal).eq('status', 'paid');
    final who = {for (final e in enr) e['user_id']: e};
    var rank = 0;
    Object? prev;
    final out = <Map<String, dynamic>>[];
    for (var i = 0; i < att.length; i++) {
      final a = att[i];
      if (a['score'] != prev) {
        rank = i + 1;
        prev = a['score'];
      }
      out.add({...a, 'rank': rank, 'name': who[a['user_id']]?['name'] ?? 'Student', 'phone': who[a['user_id']]?['phone'] ?? ''});
    }
    return out;
  }
}

/// List of tests with "Create test".
class TestsManager extends StatefulWidget {
  const TestsManager({super.key, required this.cfg});
  final TestCfg cfg;
  @override
  State<TestsManager> createState() => _TestsManagerState();
}

class _TestsManagerState extends State<TestsManager> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  TestCfg get cfg => widget.cfg;

  Future<List<Map<String, dynamic>>> _load() => supa
      .from(cfg.tests)
      .select('*, ${cfg.q}(count), ${cfg.att}(count)')
      .eq(cfg.ownerCol, cfg.ownerVal)
      .order('created_at', ascending: false);

  int _count(dynamic v) => v is List && v.isNotEmpty ? ((v.first as Map)['count'] as num? ?? 0).toInt() : 0;

  Future<void> _create() async {
    final t = await Navigator.push<Map<String, dynamic>>(context, MaterialPageRoute(builder: (_) => TestSettingsPage(cfg: cfg)));
    if (t != null && mounted) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => TestEditorPage(cfg: cfg, test: t)));
    }
    if (mounted) setState(() => _f = _load());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.add), label: const Text('Create test')),
        body: AsyncView<List<Map<String, dynamic>>>(
          future: _f,
          onRetry: () => setState(() => _f = _load()),
          builder: (rows) => RefreshIndicator(
            onRefresh: () async => setState(() => _f = _load()),
            child: rows.isEmpty
                ? ListView(children: const [
                    EmptyState(
                      icon: Icons.quiz_outlined,
                      title: 'No tests yet',
                      body: 'Create a test, add MCQs (or paste them in bulk), then publish. Students get instant results with rank.',
                    )
                  ])
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                    children: rows
                        .map((t) => RowCard(
                              title: '${t['title']}',
                              lines: [
                                [t['subject'], t['batch'], '${t['duration_min']} min', '${_count(t[cfg.q])} questions', '${_count(t[cfg.att])} attempts']
                                    .where((e) => e != null && '$e'.isNotEmpty)
                                    .join(' · '),
                                '${t['starts_at'] != null ? 'Opens ${fmtDateTime(t['starts_at'])}' : 'Opens when published'}${t['ends_at'] != null ? ' · Closes ${fmtDateTime(t['ends_at'])}' : ''}',
                              ],
                              trailing: StatusPill(t['is_published'] == true ? 'Published' : 'Draft', tone: t['is_published'] == true ? 'green' : 'gray'),
                              onTap: () async {
                                await Navigator.push(context, MaterialPageRoute(builder: (_) => TestEditorPage(cfg: cfg, test: t)));
                                if (mounted) setState(() => _f = _load());
                              },
                            ))
                        .toList(),
                  ),
          ),
        ),
      );
}

/// Create / edit test settings. Pops with the saved row.
class TestSettingsPage extends StatefulWidget {
  const TestSettingsPage({super.key, required this.cfg, this.test});
  final TestCfg cfg;
  final Map<String, dynamic>? test;
  @override
  State<TestSettingsPage> createState() => _TestSettingsPageState();
}

class _TestSettingsPageState extends State<TestSettingsPage> {
  final _key = GlobalKey<FormState>();
  late final t = widget.test ?? {};
  late final _title = TextEditingController(text: '${t['title'] ?? ''}');
  late final _subject = TextEditingController(text: '${t['subject'] ?? ''}');
  late final _batch = TextEditingController(text: '${t['batch'] ?? ''}');
  late final _notes = TextEditingController(text: '${t[widget.cfg.notesCol] ?? ''}');
  late final _dur = TextEditingController(text: '${t['duration_min'] ?? 60}');
  late final _plus = TextEditingController(text: '${t['marks_correct'] ?? 4}');
  late final _minus = TextEditingController(text: '${t['marks_wrong'] ?? 1}');
  late DateTime? _starts = parseLocal(t['starts_at']);
  late DateTime? _ends = parseLocal(t['ends_at']);
  bool _busy = false;

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    final cfg = widget.cfg;
    setState(() => _busy = true);
    final row = <String, dynamic>{
      'title': _title.text.trim(),
      cfg.ownerCol: cfg.ownerVal,
      'duration_min': int.tryParse(_dur.text) ?? 60,
      'marks_correct': num.tryParse(_plus.text) ?? 4,
      'marks_wrong': num.tryParse(_minus.text) ?? 1,
      'starts_at': toIso(_starts),
      'ends_at': toIso(_ends),
      cfg.notesCol: nullIfEmpty(_notes.text),
    };
    if (cfg.hasSubject) {
      row['subject'] = nullIfEmpty(_subject.text);
      row['batch'] = nullIfEmpty(_batch.text);
    }
    try {
      final saved = widget.test?['id'] != null
          ? await supa.from(cfg.tests).update(row).eq('id', widget.test!['id']).select().single()
          : await supa.from(cfg.tests).insert(row).select().single();
      if (!mounted) return;
      toast(context, widget.test?['id'] != null ? 'Test updated' : 'Test created – now add questions');
      Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toast(context, errMsg(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) => FormPage(
        title: widget.test?['id'] != null ? 'Test settings' : 'Create a test',
        formKey: _key,
        busy: _busy,
        onSave: _save,
        children: [
          Fld(_title, 'Test name', hint: 'e.g. Weekly Test 4 – Physics', required: true),
          if (widget.cfg.hasSubject) ...[Fld(_subject, 'Subject'), Fld(_batch, 'Batch', hint: 'Blank = all students')],
          Fld(_dur, 'Duration (min)', number: true, required: true),
          Row(children: [
            Expanded(child: Fld(_plus, '+ Correct', number: true)),
            const SizedBox(width: 10),
            Expanded(child: Fld(_minus, '− Wrong', number: true)),
          ]),
          DateTimeFld(label: 'Opens at (optional)', value: _starts, onChanged: (v) => setState(() => _starts = v)),
          DateTimeFld(label: 'Closes at (optional)', value: _ends, onChanged: (v) => setState(() => _ends = v)),
          Fld(_notes, widget.cfg.hasSubject ? 'Instructions' : 'Syllabus / instructions', lines: 3),
        ],
      );
}

/// Questions + results for one test, publish/unpublish, delete.
class TestEditorPage extends StatefulWidget {
  const TestEditorPage({super.key, required this.cfg, required this.test});
  final TestCfg cfg;
  final Map<String, dynamic> test;
  @override
  State<TestEditorPage> createState() => _TestEditorPageState();
}

class _TestEditorPageState extends State<TestEditorPage> {
  late Map<String, dynamic> test = widget.test;
  late Future<List<Map<String, dynamic>>> _qs = _loadQs();
  List<Map<String, dynamic>> _list = [];
  TestCfg get cfg => widget.cfg;

  Future<List<Map<String, dynamic>>> _loadQs() async {
    final q = await supa.from(cfg.q).select().eq('test_id', test['id']).order('position').order('created_at');
    final ids = q.map((x) => x['id']).toList();
    final keys = ids.isEmpty ? <Map<String, dynamic>>[] : await supa.from(cfg.keys).select().inFilter('question_id', ids);
    final km = {for (final k in keys) k['question_id']: k};
    _list = q.map((x) => {...x, 'correct': km[x['id']]?['correct'], 'explanation': km[x['id']]?['explanation']}).toList();
    return _list;
  }

  void _reload() => setState(() => _qs = _loadQs());

  Future<void> _publish(bool v) async {
    if (v && _list.isEmpty) return toast(context, 'Add at least one question first', error: true);
    if (v && _list.any((q) => q['correct'] == null)) return toast(context, 'Every question needs a correct answer', error: true);
    try {
      final d = await supa.from(cfg.tests).update({'is_published': v}).eq('id', test['id']).select().single();
      setState(() => test = d);
      if (mounted) toast(context, v ? 'Test published to students' : 'Test moved to draft');
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
  }

  Future<void> _deleteTest() async {
    if (!await confirm(context, 'Delete test and all results?')) return;
    try {
      await supa.from(cfg.tests).delete().eq('id', test['id']);
      if (!mounted) return;
      toast(context, 'Test deleted');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
  }

  Future<void> _editQ(Map<String, dynamic>? q) async {
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => QuestionPage(cfg: cfg, testId: test['id'] as String, q: q, nextPos: _list.length)));
    if (ok == true) _reload();
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: Text('${test['title']}', maxLines: 1, overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                tooltip: 'Settings',
                icon: const Icon(Icons.tune),
                onPressed: () async {
                  final t = await Navigator.push<Map<String, dynamic>>(context, MaterialPageRoute(builder: (_) => TestSettingsPage(cfg: cfg, test: test)));
                  if (t != null) setState(() => test = t);
                },
              ),
              PopupMenuButton<String>(
                onSelected: (v) => v == 'delete' ? _deleteTest() : null,
                itemBuilder: (_) => const [PopupMenuItem(value: 'delete', child: Text('Delete test'))],
              ),
            ],
            bottom: const TabBar(tabs: [Tab(text: 'Questions'), Tab(text: 'Results')]),
          ),
          body: TabBarView(children: [
            AsyncView<List<Map<String, dynamic>>>(
              future: _qs,
              onRetry: _reload,
              builder: (list) => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
                Text([test['subject'], test['batch'], '${test['duration_min']} min', '+${test['marks_correct']} / −${test['marks_wrong']}'].where((e) => e != null).join(' · '),
                    style: const TextStyle(color: Brand.muted)),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(onPressed: () => _editQ(null), icon: const Icon(Icons.add), label: const Text('Add question')),
                  OutlinedButton(
                    onPressed: () async {
                      final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => BulkQuestionsPage(cfg: cfg, testId: test['id'] as String, nextPos: list.length)));
                      if (ok == true) _reload();
                    },
                    child: const Text('Paste in bulk'),
                  ),
                ]),
                const SizedBox(height: 12),
                if (list.isEmpty) const EmptyState(icon: Icons.quiz_outlined, title: 'No questions yet', body: 'Add MCQs one by one or paste many at once.'),
                ...List.generate(list.length, (i) {
                  final q = list[i];
                  final opts = strList(q['options']);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text('Q${i + 1}${q['chapter'] != null ? ' · ${q['chapter']}' : ''}', style: const TextStyle(fontWeight: FontWeight.w800))),
                            IconButton(icon: const Icon(Icons.edit_outlined), tooltip: 'Edit', onPressed: () => _editQ(q)),
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              tooltip: 'Delete',
                              onPressed: () async {
                                if (!await confirm(context, 'Delete this question?')) return;
                                try {
                                  await supa.from(cfg.q).delete().eq('id', q['id']);
                                  _reload();
                                } catch (e) {
                                  if (context.mounted) toast(context, errMsg(e), error: true);
                                }
                              },
                            ),
                          ]),
                          Text('${q['question']}'),
                          const SizedBox(height: 8),
                          ...List.generate(opts.length, (k) => Container(
                                margin: const EdgeInsets.only(bottom: 4),
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: k == q['correct'] ? const Color(0xFFE6F6ED) : null,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Brand.line),
                                ),
                                child: Text('${_letters[k]}. ${opts[k]}'),
                              )),
                          if (q['correct'] == null) const Text('No correct answer set', style: TextStyle(color: Brand.red, fontWeight: FontWeight.w700)),
                          if (q['explanation'] != null) Text('Explanation: ${q['explanation']}', style: const TextStyle(color: Brand.ink2)),
                        ]),
                      ),
                    ),
                  );
                }),
              ]),
            ),
            _Results(cfg: cfg, test: test, total: _list.length * ((test['marks_correct'] ?? 0) as num)),
          ]),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: test['is_published'] == true
                  ? OutlinedButton(onPressed: () => _publish(false), child: const Text('Unpublish (move to draft)'))
                  : FilledButton(onPressed: () => _publish(true), child: const Text('Publish to students')),
            ),
          ),
        ),
      );
}

class QuestionPage extends StatefulWidget {
  const QuestionPage({super.key, required this.cfg, required this.testId, this.q, required this.nextPos});
  final TestCfg cfg;
  final String testId;
  final Map<String, dynamic>? q;
  final int nextPos;
  @override
  State<QuestionPage> createState() => _QuestionPageState();
}

class _QuestionPageState extends State<QuestionPage> {
  late final _question = TextEditingController(text: '${widget.q?['question'] ?? ''}');
  late final _chapter = TextEditingController(text: '${widget.q?['chapter'] ?? ''}');
  late final _exp = TextEditingController(text: '${widget.q?['explanation'] ?? ''}');
  late final List<TextEditingController> _opts = (strList(widget.q?['options']).isEmpty ? ['', '', '', ''] : strList(widget.q?['options']))
      .map((o) => TextEditingController(text: o))
      .toList();
  late int? _correct = (widget.q?['correct'] as num?)?.toInt();
  bool _busy = false;

  Future<void> _save() async {
    final options = _opts.map((c) => c.text.trim()).toList();
    if (_question.text.trim().isEmpty) return toast(context, 'Write the question', error: true);
    if (options.any((o) => o.isEmpty)) return toast(context, 'Fill all options or remove empty ones', error: true);
    if (_correct == null || _correct! >= options.length) return toast(context, 'Select the correct answer', error: true);
    setState(() => _busy = true);
    final cfg = widget.cfg;
    try {
      var id = widget.q?['id'];
      final row = {'question': _question.text.trim(), 'options': options, 'chapter': nullIfEmpty(_chapter.text)};
      if (id != null) {
        await supa.from(cfg.q).update(row).eq('id', id);
      } else {
        final d = await supa.from(cfg.q).insert({...row, 'test_id': widget.testId, 'position': widget.nextPos}).select().single();
        id = d['id'];
      }
      await supa.from(cfg.keys).upsert({'question_id': id, 'correct': _correct, 'explanation': nullIfEmpty(_exp.text)});
      if (!mounted) return;
      toast(context, 'Question saved');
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
        title: widget.q?['id'] != null ? 'Edit question' : 'Add question',
        busy: _busy,
        onSave: _save,
        saveLabel: 'Save question',
        children: [
          Fld(_question, 'Question', lines: 4),
          const Text('Options – tap the letter to mark the correct answer', style: TextStyle(color: Brand.muted)),
          const SizedBox(height: 8),
          ...List.generate(_opts.length, (k) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  InkWell(
                    onTap: () => setState(() => _correct = k),
                    child: CircleAvatar(
                      radius: 18,
                      backgroundColor: _correct == k ? Brand.green : Brand.tealBg,
                      child: _correct == k ? const Icon(Icons.check, color: Colors.white, size: 18) : Text(_letters[k], style: const TextStyle(color: Brand.teal, fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: _opts[k], decoration: InputDecoration(hintText: 'Option ${_letters[k]}'))),
                  if (_opts.length > 2)
                    IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: 'Remove option',
                      onPressed: () => setState(() {
                        _opts.removeAt(k);
                        if (_correct == k) {
                          _correct = null;
                        } else if (_correct != null && _correct! > k) {
                          _correct = _correct! - 1;
                        }
                      }),
                    ),
                ]),
              )),
          if (_opts.length < 6)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(onPressed: () => setState(() => _opts.add(TextEditingController())), icon: const Icon(Icons.add), label: const Text('Add option')),
            ),
          const SizedBox(height: 8),
          Fld(_chapter, 'Chapter (optional)'),
          Fld(_exp, 'Explanation (optional)', lines: 2),
        ],
      );
}

/// Same parser as parseBulk() on the website.
({List<Map<String, dynamic>> out, List<String> errors}) parseBulk(String text) {
  final blocks = text.replaceAll('\r', '').split(RegExp(r'\n\s*\n')).map((b) => b.trim()).where((b) => b.isNotEmpty).toList();
  final out = <Map<String, dynamic>>[];
  final errors = <String>[];
  for (var bi = 0; bi < blocks.length; bi++) {
    final lines = blocks[bi].split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty);
    final question = <String>[];
    final options = <String>[];
    int? correct;
    String? explanation, chapter;
    for (final l in lines) {
      RegExpMatch? m;
      if ((m = RegExp(r'^\(?([A-Ha-h])[).:\]]\s*(.+)$').firstMatch(l)) != null && !RegExp(r'^(ans|answer|exp)', caseSensitive: false).hasMatch(l)) {
        options.add(m!.group(2)!);
      } else if ((m = RegExp(r'^(?:ans|answer|correct)\s*[:\-]?\s*\(?([A-Ha-h1-8])\)?', caseSensitive: false).firstMatch(l)) != null) {
        final g = m!.group(1)!;
        correct = RegExp(r'\d').hasMatch(g) ? int.parse(g) - 1 : g.toUpperCase().codeUnitAt(0) - 65;
      } else if ((m = RegExp(r'^(?:exp|explanation|sol|solution)\s*[:\-]\s*(.+)$', caseSensitive: false).firstMatch(l)) != null) {
        explanation = m!.group(1);
      } else if ((m = RegExp(r'^(?:chapter|topic)\s*[:\-]\s*(.+)$', caseSensitive: false).firstMatch(l)) != null) {
        chapter = m!.group(1);
      } else {
        question.add(l.replaceFirst(RegExp(r'^(?:q(?:uestion)?\s*\d*\s*[.:)\-]|\d+\s*[.)])\s*', caseSensitive: false), ''));
      }
    }
    final qText = question.join('\n').trim();
    if (qText.isEmpty || options.length < 2) {
      errors.add('Block ${bi + 1}: needs a question and at least 2 options');
    } else if (correct == null || correct >= options.length || correct < 0) {
      errors.add('Block ${bi + 1}: missing or invalid "Ans:" line');
    } else {
      out.add({'question': qText, 'options': options, 'correct': correct, 'explanation': explanation, 'chapter': chapter});
    }
  }
  return (out: out, errors: errors);
}

const _sample = '''Q1. A body moves with constant velocity. Its acceleration is
A) Zero
B) Constant non-zero
C) Increasing
D) Decreasing
Ans: A
Exp: Constant velocity means no change in velocity.

Q2. SI unit of force is
A) Joule
B) Newton
C) Watt
D) Pascal
Ans: B''';

class BulkQuestionsPage extends StatefulWidget {
  const BulkQuestionsPage({super.key, required this.cfg, required this.testId, required this.nextPos});
  final TestCfg cfg;
  final String testId;
  final int nextPos;
  @override
  State<BulkQuestionsPage> createState() => _BulkQuestionsPageState();
}

class _BulkQuestionsPageState extends State<BulkQuestionsPage> {
  final _text = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  Future<void> _save(List<Map<String, dynamic>> out) async {
    setState(() => _busy = true);
    final cfg = widget.cfg;
    try {
      final data = await supa
          .from(cfg.q)
          .insert(List.generate(out.length, (i) => {
                'test_id': widget.testId,
                'position': widget.nextPos + i,
                'question': out[i]['question'],
                'options': out[i]['options'],
                'chapter': out[i]['chapter'],
              }))
          .select('id,position');
      final sorted = [...data]..sort((a, b) => (a['position'] as num).compareTo(b['position'] as num));
      await supa.from(cfg.keys).insert(List.generate(sorted.length, (i) => {
            'question_id': sorted[i]['id'],
            'correct': out[i]['correct'],
            'explanation': out[i]['explanation'],
          }));
      if (!mounted) return;
      toast(context, '${out.length} questions added');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toast(context, errMsg(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = parseBulk(_text.text);
    return Scaffold(
      appBar: AppBar(title: const Text('Paste questions in bulk')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('One question per block, separated by a blank line. Options start with A) B) C) D). Add an "Ans:" line and optionally "Exp:" and "Chapter:".',
            style: TextStyle(color: Brand.muted)),
        const SizedBox(height: 10),
        TextField(controller: _text, maxLines: 16, minLines: 10, style: const TextStyle(fontFamily: 'monospace', fontSize: 13), decoration: const InputDecoration(hintText: _sample)),
        const SizedBox(height: 8),
        Row(children: [
          Text('${p.out.length} ready', style: const TextStyle(fontWeight: FontWeight.w700)),
          if (p.errors.isNotEmpty) Text('  ·  ${p.errors.length} problem(s)', style: const TextStyle(color: Brand.red)),
          const Spacer(),
          if (_text.text.isEmpty) TextButton(onPressed: () => _text.text = _sample, child: const Text('Try sample')),
        ]),
        ...p.errors.take(5).map((e) => Text('• $e', style: const TextStyle(color: Brand.red, fontSize: 13))),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(onPressed: p.out.isEmpty || _busy ? null : () => _save(p.out), child: Text(_busy ? 'Adding…' : 'Add ${p.out.length} questions')),
        ),
      ),
    );
  }
}

class _Results extends StatefulWidget {
  const _Results({required this.cfg, required this.test, required this.total});
  final TestCfg cfg;
  final Map<String, dynamic> test;
  final num total;
  @override
  State<_Results> createState() => _ResultsState();
}

class _ResultsState extends State<_Results> {
  late Future<List<Map<String, dynamic>>> _f = widget.cfg.results(widget.test['id'] as String);

  @override
  Widget build(BuildContext context) => AsyncView<List<Map<String, dynamic>>>(
        future: _f,
        onRetry: () => setState(() => _f = widget.cfg.results(widget.test['id'] as String)),
        builder: (rows) {
          if (rows.isEmpty) return const EmptyState(icon: Icons.bar_chart, title: 'No submissions yet', body: 'Results appear here as soon as students submit.');
          final avg = rows.fold<num>(0, (s, r) => s + num.parse('${r['score'] ?? 0}')) / rows.length;
          return ListView(padding: const EdgeInsets.all(16), children: [
            StatGrid([
              StatTile('Submitted', rows.length),
              StatTile('Topper', '${rows.first['score']} / ${widget.total}'),
              StatTile('Average', avg.toStringAsFixed(1)),
              StatTile('Export CSV', '⤓', onTap: () => shareCsv('${widget.test['title']}-results', [
                    ['Rank', 'Name', 'Phone', 'Score', 'Correct', 'Wrong', 'Skipped', 'Submitted'],
                    ...rows.map((r) => [r['rank'], r['name'], r['phone'], r['score'], r['correct'], r['wrong'], r['skipped'], fmtDateTime(r['submitted_at'])]),
                  ])),
            ]),
            const SizedBox(height: 12),
            ...rows.map((r) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(backgroundColor: Brand.tealBg, child: Text('${r['rank']}', style: const TextStyle(color: Brand.teal, fontWeight: FontWeight.w800))),
                    title: Text('${r['name'] ?? 'Student'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('✓ ${r['correct']}  ✗ ${r['wrong']}  – ${r['skipped']}${(r['phone'] ?? '') != '' ? '\n${r['phone']}' : ''}'),
                    trailing: Text('${r['score']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                  ),
                )),
          ]);
        },
      );
}
