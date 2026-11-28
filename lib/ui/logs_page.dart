import 'package:flutter/material.dart';

import '../core/core.dart';
import 'kit.dart';

class Logs extends StatefulWidget {
  const Logs({super.key});
  @override
  State<Logs> createState() => _LogsState();
}

class _LogsState extends State<Logs> {
  String f = 'All';

  bool _match(LogEntry e) {
    switch (f) {
      case 'Chat':
        return e.kind == 'chat';
      case 'Embeddings':
        return e.kind == 'embeddings';
      case 'Errors':
        return e.status >= 400;
      default:
        return true;
    }
  }

  void _detail(BuildContext c, LogEntry e) => sheet(
        c,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: t('${e.method} ${e.path}', 16, P.tx, true, 2)),
                const SizedBox(width: 8),
                statusPill('${e.status}', active: e.status < 400, icon: e.status < 400 ? Ic.okCircle : Ic.warn),
              ],
            ),
            sep(),
            for (final r in [
              ['Time', DateTime.fromMillisecondsSinceEpoch(e.ts).toString().split('.').first],
              ['Latency', '${e.ms} ms'],
              ['Client', e.client],
              ['Key', e.key.isEmpty ? '—' : e.key],
              ['Model', e.model.isEmpty ? '—' : e.model],
              ['Tokens', '${e.promptTokens} in / ${e.completionTokens} out'],
              if (e.error.isNotEmpty) ['Error', e.error],
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 82, child: t(r[0], 12, P.t2)),
                    Expanded(child: t(r[1], 13)),
                  ],
                ),
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext c) => ListenableBuilder(
        listenable: core,
        builder: (_, __) {
          if (core.initializing) {
            return const SkeletonDashboard(title: 'Loading request logs…');
          }
          final all = core.logs;
          final shown = all.where(_match).take(100).toList();
          final lat = [for (final e in all.take(30).toList().reversed) e.ms.toDouble()];
          final avg = all.isEmpty ? 0 : all.take(30).fold<int>(0, (a, e) => a + e.ms) / all.take(30).length;
          final cp = Resp.cardPad(c);

          return ListView(
            padding: Resp.pagePad(c),
            children: [
              chips([
                for (final n in const ['All', 'Chat', 'Embeddings', 'Errors'])
                  chip(n, f == n, f: () => setState(() => f = n)),
              ]),
              const SizedBox(height: 12),
              FadeRise(
                child: box(
                  p: EdgeInsets.all(cp),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          t('Latency', 14, P.tx, true),
                          const Spacer(),
                          tag(all.isEmpty
                              ? 'No requests'
                              : 'Avg ${avg >= 1000 ? '${(avg / 1000).toStringAsFixed(1)} s' : '${avg.round()} ms'}'),
                        ],
                      ),
                      const SizedBox(height: 14),
                      chart(lat, h: 108),
                    ],
                  ),
                ),
              ),
              if (shown.isEmpty)
                FadeRise(
                  delayMs: 40,
                  child: box(
                    p: EdgeInsets.all(cp),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        t('No requests logged yet', 15, P.tx, true),
                        const SizedBox(height: 4),
                        t('Run a quick API test to see live latency.', 12.5, P.t2),
                        const SizedBox(height: 12),
                        btn('Open API test', Ic.terminal, () => core.tab.value = 3, g: true, height: 44),
                      ],
                    ),
                  ),
                )
              else
                FadeRise(
                  delayMs: 40,
                  child: lst([
                    for (final e in shown)
                      item(
                        Ic.logs,
                        e.path.replaceFirst('/v1/', ''),
                        '${e.client}${e.model.isEmpty ? '' : ' · ${e.model}'} · ${e.ms >= 1000 ? '${(e.ms / 1000).toStringAsFixed(1)} s' : '${e.ms} ms'} · ${ago(e.ts)}',
                        statusPill('${e.status}', active: e.status < 400, icon: e.status < 400 ? Ic.okCircle : Ic.warn),
                        f: () => _detail(c, e),
                      ),
                  ]),
                ),
              if (all.isNotEmpty)
                btn(
                  'Clear logs',
                  Ic.trash,
                  () async {
                    if (await confirm(c, 'Clear all request logs?', ok: 'Clear')) core.clearLogs();
                  },
                  g: true,
                ),
            ],
          );
        },
      );
}
