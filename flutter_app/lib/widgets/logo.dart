import 'package:flutter/material.dart';

import '../config.dart';

/// The real Nextute wordmark (same file the website uses, Supabase bucket `brand`).
/// While it loads, or if the phone is offline, it shows the text wordmark in brand colours.
/// For offline use from the first launch, download logo-wordmark.png into assets/ and switch to Image.asset.
class NextuteLogo extends StatelessWidget {
  const NextuteLogo({super.key, this.height = 28});
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Nextute',
      image: true,
      child: Image.network(
        AppConfig.logoWordmarkUrl,
        height: height,
        fit: BoxFit.contain,
        loadingBuilder: (context, child, progress) => progress == null ? child : _TextMark(height: height),
        errorBuilder: (_, __, ___) => _TextMark(height: height),
      ),
    );
  }
}

class _TextMark extends StatelessWidget {
  const _TextMark({required this.height});
  final double height;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (r) => const LinearGradient(colors: [Color(0xFF0F6E7A), Color(0xFF2BB673)]).createShader(r),
      child: Text(
        'NEXTUTE',
        style: TextStyle(fontSize: height * 0.8, height: 1.2, fontWeight: FontWeight.w900, letterSpacing: 2, color: Colors.white),
      ),
    );
  }
}
