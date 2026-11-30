import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme.dart';

final _dt = DateFormat('d MMM, h:mm a');
final _d = DateFormat('d MMM yyyy');

String fmtDateTime(dynamic iso) {
  if (iso == null) return '';
  final t = DateTime.tryParse('$iso');
  return t == null ? '' : _dt.format(t.toLocal());
}

String fmtDate(dynamic iso) {
  if (iso == null) return '';
  final t = DateTime.tryParse('$iso');
  return t == null ? '' : _d.format(t.toLocal());
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.body, this.action});
  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
        child: Column(children: [
          Icon(icon, size: 44, color: Brand.muted),
          const SizedBox(height: 10),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          if (body != null) ...[
            const SizedBox(height: 6),
            Text(body!, textAlign: TextAlign.center, style: const TextStyle(color: Brand.muted)),
          ],
          if (action != null) ...[const SizedBox(height: 14), action!],
        ]),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 20, 0, 8),
        child: Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      );
}

/// Status pill with a colour per state (pending / approved / rejected / live …).
class StatusPill extends StatelessWidget {
  const StatusPill(this.label, {super.key, this.tone = 'gray'});
  final String label;
  final String tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      'green' => (const Color(0xFFE6F6ED), const Color(0xFF1A7F45)),
      'amber' => (const Color(0xFFFDF3E1), const Color(0xFF8A5A12)),
      'red' => (const Color(0xFFFDECEC), const Color(0xFFB42318)),
      'teal' => (Brand.tealBg, Brand.teal),
      _ => (const Color(0xFFEEF5F4), Brand.ink2),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

String statusTone(String? s) => switch (s) {
      'approved' || 'active' || 'paid' || 'done' || 'converted' || 'admitted' => 'green',
      'pending' || 'new' || 'contacted' || 'planned' || 'visited' => 'amber',
      'rejected' || 'cancelled' || 'closed' || 'expired' || 'failed' => 'red',
      _ => 'gray',
    };
