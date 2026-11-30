import 'package:flutter/material.dart';

import '../supa.dart';
import '../theme.dart';

/// Loading spinner, readable error with a Retry button, or the content.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({super.key, required this.future, required this.builder, this.onRetry});
  final Future<T> future;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          // ListView so pull-to-refresh still works on the error screen.
          return ListView(padding: const EdgeInsets.all(32), children: [
            const Icon(Icons.wifi_off_rounded, size: 40, color: Brand.muted),
            const SizedBox(height: 12),
            Text(errMsg(snap.error!), textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              Center(child: OutlinedButton(onPressed: onRetry, child: const Text('Try again'))),
            ],
          ]);
        }
        return builder(snap.data as T);
      },
    );
  }
}
