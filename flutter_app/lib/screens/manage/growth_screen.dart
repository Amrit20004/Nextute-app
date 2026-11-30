import 'package:flutter/material.dart';

import '../../config.dart';
import '../../profile_service.dart';
import '../../supa.dart';
import '../../theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';

const _req = {'website': 'Website request', 'competitor': 'Competitor analysis', 'contact': 'Institute contact'};

/// "Grow" tab (InstituteGrowth.jsx): visitors, website, competitor analysis, contact, delete listing.
class GrowthScreen extends StatefulWidget {
  const GrowthScreen({super.key, required this.inst, required this.onChanged});
  final Map<String, dynamic> inst;
  final VoidCallback onChanged;
  @override
  State<GrowthScreen> createState() => _GrowthScreenState();
}

class _GrowthScreenState extends State<GrowthScreen> {
  late Future<Map<String, dynamic>> _f = _load();

  Future<Map<String, dynamic>> _load() async {
    final r = await supa.rpc('institute_analytics', params: {'iid': widget.inst['id']});
    return r is Map ? Map<String, dynamic>.from(r) : <String, dynamic>{};
  }

  @override
  Widget build(BuildContext context) {
    final inst = widget.inst;
    return AsyncView<Map<String, dynamic>>(
      future: _f,
      onRetry: () => setState(() => _f = _load()),
      builder: (d) {
        final days = (d['daily'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final maxV = days.fold<num>(1, (m, x) => (x['views'] as num? ?? 0) > m ? (x['views'] as num) : m);
        return RefreshIndicator(
          onRefresh: () async => setState(() => _f = _load()),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            if (inst['status'] != 'approved')
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text("Your listing isn't live yet, so students can't visit it. Visitor numbers start once Nextute approves it.", style: TextStyle(color: Color(0xFF8A5A12))),
              ),
            StatGrid([
              StatTile('Visits (30 days)', d['views_30d'] ?? 0),
              StatTile('Unique visitors (30d)', d['visitors_30d'] ?? 0),
              StatTile('Total profile views', d['total_views'] ?? 0),
              StatTile('Enquiries (30 days)', d['enquiries_30d'] ?? 0, note: '${d['enquiries_total'] ?? 0} total'),
              StatTile('Saved by students', d['shortlisted'] ?? 0),
              StatTile('Students on app', d['members'] ?? 0),
            ]),
            const SectionTitle('Daily visits – last 30 days'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: SizedBox(
                  height: 120,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: days
                        .map((x) => Expanded(
                              child: Tooltip(
                                message: '${fmtDate(x['day'])}: ${x['views']} visits',
                                child: Container(
                                  margin: const EdgeInsets.symmetric(horizontal: 1),
                                  height: 4 + 112 * ((x['views'] as num? ?? 0) / maxV),
                                  decoration: BoxDecoration(color: Brand.teal, borderRadius: BorderRadius.circular(3)),
                                ),
                              ),
                            ))
                        .toList(),
                  ),
                ),
              ),
            ),
            const SectionTitle('Get more students'),
            const Text('• Add a cover photo, faculty and timings: complete listings get more enquiries.\n'
                '• Ask current students to review you on Nextute.\n'
                '• Reply to enquiries within a day from the Enquiries tab.'),
            const SectionTitle('Nextute services'),
            _ServiceTile(icon: Icons.language, title: 'Get a website built by Nextute', kind: 'website', inst: inst),
            _ServiceTile(icon: Icons.search, title: 'Free competitor analysis', kind: 'competitor', inst: inst),
            _ServiceTile(icon: Icons.mail_outline, title: 'Contact the Nextute team', kind: 'contact', inst: inst),
            const _MyRequests(),
            const SectionTitle('Danger zone'),
            Card(
              color: const Color(0xFFFDECEC),
              child: ListTile(
                leading: const Icon(Icons.delete_forever, color: Brand.red),
                title: const Text('Delete listing', style: TextStyle(color: Brand.red, fontWeight: FontWeight.w700)),
                subtitle: Text('Removes ${inst['name']} with its enquiries, reviews, students, lectures, notes, planner and tests. Cannot be undone.'),
                onTap: () => _delete(context),
              ),
            ),
          ]),
        );
      },
    );
  }

  Future<void> _delete(BuildContext context) async {
    final name = '${widget.inst['name']}'.trim();
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Delete listing'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Type the institute name "$name" to confirm.'),
            const SizedBox(height: 8),
            TextField(controller: c, onChanged: (_) => setS(() {})),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Brand.red),
              onPressed: c.text.trim() == name ? () => Navigator.pop(ctx, true) : null,
              child: const Text('Delete permanently'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await supa.rpc('delete_my_institute', params: {'iid': widget.inst['id']});
      if (!context.mounted) return;
      toast(context, 'Listing deleted');
      widget.onChanged();
    } catch (e) {
      if (context.mounted) toast(context, errMsg(e), error: true);
    }
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.icon, required this.title, required this.kind, required this.inst});
  final IconData icon;
  final String title, kind;
  final Map<String, dynamic> inst;
  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: CircleAvatar(backgroundColor: Brand.tealBg, child: Icon(icon, color: Brand.teal)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => RequestFormPage(kind: kind, inst: inst))),
        ),
      );
}

class RequestFormPage extends StatefulWidget {
  const RequestFormPage({super.key, required this.kind, required this.inst});
  final String kind;
  final Map<String, dynamic> inst;
  @override
  State<RequestFormPage> createState() => _RequestFormPageState();
}

class _RequestFormPageState extends State<RequestFormPage> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController(), _phone = TextEditingController(), _comp = TextEditingController(), _msg = TextEditingController();
  final Set<String> _focus = {}, _pages = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _phone.text = '${widget.inst['phone'] ?? ''}';
    loadMyProfile().then((p) {
      if (!mounted || p == null) return;
      _name.text = '${p['full_name'] ?? ''}';
      if ((p['phone'] ?? '') != '') _phone.text = '${p['phone']}';
    });
  }

  Future<void> _send() async {
    if (!_key.currentState!.validate()) return;
    if (widget.kind == 'contact' && _msg.text.trim().isEmpty) return toast(context, 'Write your message', error: true);
    setState(() => _busy = true);
    final i = widget.inst;
    final lines = [
      'Institute: ${i['name']} (${i['area']}, ${i['city']})',
      'Listing: ${AppConfig.website}/#/institute/${i['slug']}',
      if (widget.kind == 'competitor') 'Competitors: ${_comp.text.trim().isEmpty ? 'Nextute to identify' : _comp.text.trim()}',
      if (widget.kind == 'competitor' && _focus.isNotEmpty) 'Focus: ${_focus.join(', ')}',
      if (widget.kind == 'website' && _pages.isNotEmpty) 'Wants: ${_pages.join(', ')}',
      if (_msg.text.trim().isNotEmpty) 'Message: ${_msg.text.trim()}',
    ].join('\n');
    try {
      final user = supa.auth.currentUser!;
      await supa.from('support_tickets').insert({
        'user_id': user.id,
        'name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'email': user.email,
        'category': _req[widget.kind],
        'subject': '${_req[widget.kind]} – ${i['name']}',
        'message': lines,
      });
      if (!mounted) return;
      toast(context, 'Request sent. Our team will contact you within 1–2 working days.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toast(context, errMsg(e), error: true);
      }
    }
  }

  Widget _chips(List<String> all, Set<String> sel) => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: all.map((x) => FilterChip(label: Text(x), selected: sel.contains(x), onSelected: (v) => setState(() => v ? sel.add(x) : sel.remove(x)))).toList(),
      );

  @override
  Widget build(BuildContext context) {
    final meta = {
      'website': ('Get a website built by Nextute', 'A fast, mobile-friendly website for your institute, connected to your Nextute listing.'),
      'competitor': ('Free competitor analysis', 'We compare your institute with others nearby (fees, results, reviews, online presence) and send you a report with ideas to get more admissions.'),
      'contact': ('Contact the Nextute team', 'Questions about your listing, the institute app, partnerships or anything else.'),
    }[widget.kind]!;
    return FormPage(
      title: meta.$1,
      formKey: _key,
      busy: _busy,
      saveLabel: 'Send request',
      onSave: _send,
      children: [
        Text(meta.$2, style: const TextStyle(color: Brand.muted)),
        const SizedBox(height: 16),
        Fld(_name, 'Your name', required: true),
        Fld(_phone, 'Phone', phone: true, required: true),
        if (widget.kind == 'competitor') ...[
          Fld(_comp, 'Competitors you want compared', hint: "Names, or leave blank and we'll find them"),
          const Text('What should we compare?', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          _chips(const ['Fees', 'Results', 'Reviews & ratings', 'Faculty', 'Online presence', 'Batch timings'], _focus),
          const SizedBox(height: 12),
        ],
        if (widget.kind == 'website') ...[
          const Text('What do you need?', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          _chips(const ['Home & courses', 'Results / toppers', 'Admission form', 'Online fee payment', 'Blog / notices', 'Own domain'], _pages),
          const SizedBox(height: 12),
        ],
        Fld(_msg, widget.kind == 'contact' ? 'Message' : 'Anything else?', lines: 3),
      ],
    );
  }
}

class _MyRequests extends StatefulWidget {
  const _MyRequests();
  @override
  State<_MyRequests> createState() => _MyRequestsState();
}

class _MyRequestsState extends State<_MyRequests> {
  late final Future<List<Map<String, dynamic>>> _f = supa
      .from('support_tickets')
      .select()
      .eq('user_id', supa.auth.currentUser!.id)
      .inFilter('category', _req.values.toList())
      .order('created_at', ascending: false)
      .limit(10);

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
        future: _f,
        builder: (context, s) {
          final rows = s.data ?? [];
          if (rows.isEmpty) return const SizedBox.shrink();
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SectionTitle('Your requests'),
            ...rows.map((t) => RowCard(
                  title: '${t['category']}',
                  lines: [fmtDateTime(t['created_at']), if (t['admin_note'] != null) 'Reply: ${t['admin_note']}'],
                  trailing: StatusPill('${t['status']}'.replaceAll('_', ' '), tone: t['status'] == 'resolved' ? 'green' : 'amber'),
                )),
          ]);
        },
      );
}
