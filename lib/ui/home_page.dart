import 'package:flutter/material.dart';

import '../core/core.dart';
import '../core/models.dart';
import 'kit.dart';

class Home extends StatelessWidget {
  const Home({super.key});

  Widget _stat(BuildContext c, String a, String v, List<double> h) => Container(
        padding: EdgeInsets.all(Resp.isCompact(c) ? 14 : 16),
        decoration: BoxDecoration(color: P.s1, borderRadius: r(20)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            t(a, 12, P.t2, false, 1),
            const SizedBox(height: 6),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Align(
                key: ValueKey(v),
                alignment: Alignment.centerLeft,
                child: t(v, Resp.isCompact(c) ? 19 : 21, P.tx, true, 1),
              ),
            ),
            const SizedBox(height: 12),
            chart(h, h: 42, grid: false, n: 36),
          ],
        ),
      );

  Widget _notice() => AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        child: core.notice == null
            ? const SizedBox.shrink()
            : FadeRise(
                child: box(
                  Row(
                    children: [
                      AppIcon(Ic.info, size: 18, color: P.tx),
                      const SizedBox(width: 10),
                      Expanded(child: t(core.notice!, 13)),
                      const SizedBox(width: 8),
                      ResponseIconBtn(
                        icon: Ic.close,
                        onTap: core.dismissNotice,
                        size: 32,
                        iconSize: 16,
                        radius: 10,
                        bg: P.s2,
                        fg: P.t2,
                      ),
                    ],
                  ),
                  p: const EdgeInsets.all(14),
                ),
              ),
      );

  Widget _serverCard(BuildContext c) {
    final on = core.serverOn;
    final cp = Resp.cardPad(c);
    return box(
      p: EdgeInsets.all(cp),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  statusPill(on ? 'Server live' : 'Server idle', active: on, icon: on ? Ic.globe : Ic.server),
                  if (core.loading || core.serverBusy) ...[
                    const SizedBox(width: 8),
                    const SlowSpinner(size: 16),
                  ],
                ],
              ),
              tag('OpenAI API', icon: Ic.shield),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: t(
                  core.tokps.toStringAsFixed(1),
                  Resp.isCompact(c) ? 30 : 34,
                  P.tx,
                  true,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: t('tok/s last reply', 13, P.t2, false, 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (core.loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: SkeletonBox(width: 190, height: 14, radius: 7),
            )
          else
            t(core.modelLine, 12.5, P.t2, false, 1),
          const SizedBox(height: 14),
          chart(core.tokHist, h: 108),
          sep(),
          url(core.baseUrl, f: () => copy(c, core.baseUrl)),
          const SizedBox(height: 12),
          btn(
            core.serverBusy ? 'Updating server…' : (on ? 'Stop server' : 'Start server'),
            on ? Ic.stop : Ic.play,
            core.serverBusy ? null : () => on ? core.stopServer() : core.startServer(),
            busy: core.serverBusy,
          ),
          if (core.loaded == null && !core.loading) ...[
            const SizedBox(height: 10),
            btn(
              core.models.isEmpty ? 'Add a local model' : 'Load a model',
              Ic.models,
              () => core.tab.value = 1,
              g: true,
            ),
          ] else if (on) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: btn('Playground', Ic.chat, () => core.tab.value = 2, g: true)),
                const SizedBox(width: 10),
                Expanded(child: btn('Test API', Ic.terminal, () => core.tab.value = 3, g: true)),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              AppIcon(Ic.shield, size: 14, color: P.t2),
              const SizedBox(width: 6),
              Expanded(child: t('Runs locally. Nothing leaves your device.', 11.5, P.t2, false, 1)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statsGrid(BuildContext c) {
    final memVal = '${(core.memHist.isEmpty ? 0 : core.memHist.last).toStringAsFixed(2)} GB';
    final cards = [
      _stat(c, 'Memory RSS', memVal, core.memHist),
      _stat(c, 'Requests', '${core.totalRequests}', core.reqHist),
      _stat(c, 'Battery', core.battery < 0 ? '—' : '${core.battery}%', core.battHist),
      _stat(c, 'Active clients', '${core.clientsOnline}', core.cliHist),
    ];
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 12),
            Expanded(child: cards[1]),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: cards[2]),
            const SizedBox(width: 12),
            Expanded(child: cards[3]),
          ],
        ),
      ],
    );
  }

  Widget _hardwareSummaryCard(BuildContext c) {
    final prof = core.hwProfile;
    if (prof == null || (core.hardwareDetecting && prof.memory.totalBytes == 0)) {
      return const SkeletonCard(lines: 3, noBg: true);
    }
    final chipName = prof.cpu.socName != 'Not Detected' ? prof.cpu.socName : prof.cpu.model;
    return box(
      p: EdgeInsets.all(Resp.cardPad(c)),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: P.s2, borderRadius: r(12)),
                alignment: Alignment.center,
                child: AppIcon(Ic.hw, size: 20, color: P.tx),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    t('Device capability', 12, P.t2, false, 1),
                    const SizedBox(height: 2),
                    t('${prof.system.manufacturer} ${prof.system.model} ($chipName)', 14, P.tx, true, 1),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              statusBadge(prof.aiCapability.overallStatus),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              tag('${prof.cpu.availableCores} cores'),
              tag('${fmtBytes(prof.memory.availableBytes)} free RAM'),
              tag('AI budget ${fmtBytes(prof.memory.recommendedAiBudgetBytes)}', k: true),
              tag(prof.aiCapability.maxRecommendedParameterClass),
              tag(prof.system.thermalStatusLabel),
            ],
          ),
          const SizedBox(height: 12),
          btn('Inspect hardware & benchmark', Ic.speed, () => core.tab.value = 6, g: true),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext c) => ListenableBuilder(
        listenable: core,
        builder: (_, __) {
          if (core.initializing) {
            return const SkeletonDashboard(title: 'Preparing local engine…');
          }
          final wide = Resp.isLarge(c);
          return ListView(
            padding: Resp.pagePad(c),
            children: [
              _notice(),
              if (wide)
                FadeRise(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 11, child: _serverCard(c)),
                      const SizedBox(width: 12),
                      Expanded(flex: 10, child: _statsGrid(c)),
                    ],
                  ),
                )
              else ...[
                FadeRise(child: _serverCard(c)),
                FadeRise(delayMs: 40, child: _statsGrid(c)),
              ],
              const SizedBox(height: 12),
              FadeRise(delayMs: 80, child: _hardwareSummaryCard(c)),
            ],
          );
        },
      );
}
