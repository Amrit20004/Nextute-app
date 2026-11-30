import 'package:flutter/material.dart';

import '../models/institute.dart';
import '../screens/institute_detail_screen.dart';
import '../theme.dart';

class InstituteCard extends StatelessWidget {
  const InstituteCard({super.key, required this.i});
  final Institute i;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => InstituteDetailScreen(slug: i.slug)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 7,
              child: Stack(fit: StackFit.expand, children: [
                if (i.coverImage != null && i.coverImage!.isNotEmpty)
                  Image.network(i.coverImage!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _Placeholder(i.initials))
                else
                  _Placeholder(i.initials),
                if (i.isFeatured)
                  Positioned(
                    top: 10, left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: Brand.green, borderRadius: BorderRadius.circular(999)),
                      child: const Text('Featured', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(
                      child: Text(i.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    if (i.isVerified) const Icon(Icons.verified, size: 18, color: Brand.teal, semanticLabel: 'Verified by Nextute'),
                  ]),
                  if (i.place.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Row(children: [
                      const Icon(Icons.place_outlined, size: 14, color: Brand.muted),
                      const SizedBox(width: 4),
                      Expanded(child: Text(i.place, style: const TextStyle(color: Brand.muted, fontSize: 13))),
                    ]),
                  ],
                  if (i.tagline != null && i.tagline!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(i.tagline!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                  ],
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    ...i.exams.take(3).map((e) => Pill(e, tone: Brand.tealBg, text: Brand.teal)),
                    if (i.mode != null) Pill(i.mode!),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    if (i.reviewCount > 0) ...[
                      const Icon(Icons.star_rounded, size: 18, color: Color(0xFFF5A623)),
                      Text(' ${i.rating.toStringAsFixed(1)} ', style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('(${i.reviewCount})', style: const TextStyle(color: Brand.muted, fontSize: 13)),
                    ] else
                      const Text('New on Nextute', style: TextStyle(color: Brand.muted, fontSize: 13)),
                    const Spacer(),
                    if (i.feeLabel.isNotEmpty) Text(i.feeLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder(this.initials);
  final String initials;

  @override
  Widget build(BuildContext context) => Container(
        color: Brand.tealBg,
        alignment: Alignment.center,
        child: Text(initials, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Brand.teal)),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.tone = const Color(0xFFEEF5F4), this.text = Brand.ink2});
  final String label;
  final Color tone;
  final Color text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: tone, borderRadius: BorderRadius.circular(999)),
        child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: text)),
      );
}
