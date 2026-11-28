import 'package:flutter/material.dart';

import '../core/core.dart';
import '../core/hardware/hardware_models.dart';
import '../core/models.dart';
import 'kit.dart';

class OnboardingPage extends StatefulWidget {
  final VoidCallback onFinished;
  const OnboardingPage({super.key, required this.onFinished});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  int step = 0;
  bool _forward = true;

  @override
  void initState() {
    super.initState();
    if (core.hwProfile == null && !core.hardwareDetecting) {
      core.detectHardware(autoConfigureIfFirstLaunch: true);
    }
  }

  void _go(int next) {
    setState(() {
      _forward = next >= step;
      step = next;
    });
  }

  Widget _progressBar() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            for (var i = 0; i < 4; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= step ? P.tx : P.s2,
                    borderRadius: r(99),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            t('Step ${step + 1} of 4', 11.5, P.t2),
            const Spacer(),
            t(const ['Welcome', 'Hardware', 'Model Fit', 'API Ready'][step], 11.5, P.tx, true),
          ],
        ),
      ],
    );
  }

  Widget _featureRow(String ic, String title, String subtitle) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: P.s2, borderRadius: r(12)),
          alignment: Alignment.center,
          child: AppIcon(ic, size: 19, color: P.tx),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              t(title, 14, P.tx, true, 1),
              const SizedBox(height: 2),
              t(subtitle, 12, P.t2, false, 2),
            ],
          ),
        ),
      ],
    );
  }

  Widget _specLine(BuildContext c, String label, String val) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: Resp.kvWidth(c), child: t(label, 12, P.t2)),
          const SizedBox(width: 8),
          Expanded(child: t(val, 13)),
        ],
      );

  Widget _buildStep0() {
    return Column(
      key: const ValueKey('step-0'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        const Center(child: SuperMobiaWordmark(height: 34)),
        const SizedBox(height: 18),
        Center(child: t('Private AI on your phone', 24, P.tx, true)),
        const SizedBox(height: 6),
        Center(child: t('Fast local models. Instant OpenAI API.', 14, P.t2)),
        const SizedBox(height: 24),
        box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _featureRow(Ic.hw, 'Auto hardware fit', 'Matches models to your RAM & CPU'),
              sep(),
              _featureRow(Ic.shield, '100% offline inference', 'Zero cloud calls. Data stays local'),
              sep(),
              _featureRow(Ic.globe, 'OpenAI-ready endpoint', 'Serve chat & embeddings over Wi-Fi'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStep1(BuildContext c) {
    final prof = core.hwProfile;
    if (prof == null || core.hardwareDetecting) {
      return Column(
        key: const ValueKey('step-1-loading'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          t('Checking your phone', 22, P.tx, true),
          const SizedBox(height: 4),
          t('Auto-tuning threads and RAM limits.', 13, P.t2),
          const SizedBox(height: 16),
          const SlowSpinner(label: 'Reading CPU, GPU & RAM…'),
          const SizedBox(height: 12),
          const SkeletonCard(lines: 3, noBg: true),
          const SkeletonCard(lines: 3, noBg: true),
        ],
      );
    }

    return Column(
      key: const ValueKey('step-1-ready'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: t('Hardware profile', 22, P.tx, true)),
            statusBadge(prof.aiCapability.overallStatus),
          ],
        ),
        const SizedBox(height: 4),
        t('Auto-detected. No manual setup needed.', 13, P.t2),
        const SizedBox(height: 16),
        box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _specLine(c, 'Device', '${prof.system.manufacturer} ${prof.system.model} (Android ${prof.system.androidVersion})'),
              sep(),
              _specLine(c, 'Chipset', '${prof.cpu.manufacturer} ${prof.cpu.socName != 'Not Detected' ? prof.cpu.socName : prof.cpu.model} · ${prof.cpu.availableCores} cores'),
              sep(),
              _specLine(c, 'CPU SIMD', prof.cpu.supportedAcceleration),
              sep(),
              _specLine(c, 'GPU', '${prof.gpu.manufacturer} ${prof.gpu.model}'),
              sep(),
              _specLine(c, 'Free RAM', '${fmtBytes(prof.memory.availableBytes)} of ${fmtBytes(prof.memory.totalBytes)} · Budget ${fmtBytes(prof.memory.recommendedAiBudgetBytes)}'),
              sep(),
              _specLine(c, 'Storage', '${fmtBytes(prof.storage.freeForModelsBytes)} free for models'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStep2(BuildContext c) {
    final prof = core.hwProfile;
    if (prof == null) {
      return const Column(
        key: ValueKey('step-2-loading'),
        children: [
          SkeletonCard(lines: 3, noBg: true),
          SkeletonCard(lines: 4, noBg: true),
        ],
      );
    }
    final ai = prof.aiCapability;
    final compatRecs = prof.recommendations
        .where((r) => r.status == CapabilityStatus.supported || r.status == CapabilityStatus.partiallySupported)
        .take(3)
        .toList();

    return Column(
      key: const ValueKey('step-2-ready'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        t('Best model fit', 22, P.tx, true),
        const SizedBox(height: 4),
        t('Optimal settings applied for your device.', 13, P.t2),
        const SizedBox(height: 16),
        box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: t('Auto-tuned defaults', 14, P.tx, true)),
                  statusPill('Applied', active: true, icon: Ic.okCircle),
                ],
              ),
              const SizedBox(height: 10),
              _specLine(c, 'Max tier', ai.maxRecommendedParameterClass),
              const SizedBox(height: 6),
              _specLine(c, 'Threads', '${ai.recommendedThreads} performance cores'),
              const SizedBox(height: 6),
              _specLine(c, 'Context', '${ai.recommendedContextLength} tokens'),
            ],
          ),
        ),
        lbl('Top matches'),
        for (final rec in compatRecs)
          box(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: t(rec.name, 14, P.tx, true, 1)),
                    const SizedBox(width: 8),
                    statusBadge(rec.status),
                  ],
                ),
                const SizedBox(height: 4),
                t(rec.useCase, 12, P.t2, false, 2),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    tag('${fmtBytes(rec.downloadBytes)} file'),
                    tag('~${fmtBytes(rec.estimatedRamBytes)} RAM'),
                  ],
                ),
                const SizedBox(height: 10),
                btn(
                  'Get model (${fmtBytes(rec.downloadBytes)})',
                  Ic.download,
                  () {
                    core.download(rec.url, expectedBytes: rec.downloadBytes);
                    toast(context, 'Queued ${rec.name}');
                  },
                  g: true,
                  flashLabel: 'Queued',
                  height: 44,
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildStep3() {
    final p = core.prefs;
    return Column(
      key: const ValueKey('step-3'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        t('Ready to serve', 22, P.tx, true),
        const SizedBox(height: 4),
        t('Set your network & security defaults.', 13, P.t2),
        const SizedBox(height: 16),
        lst([
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      t('Share on local Wi-Fi', 14, P.tx, true),
                      t(p.share ? 'LAN clients can call ${core.baseUrl}' : 'This phone only (127.0.0.1)', 12, P.t2),
                    ],
                  ),
                ),
                Tog(p.share, (v) => setState(() => p.share = v)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      t('Require API key', 14, P.tx, true),
                      t('Protects access with your Bearer token', 12, P.t2),
                    ],
                  ),
                ),
                Tog(p.requireKey, (v) => setState(() => p.requireKey = v)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      t('Run in background', 14, P.tx, true),
                      t('Keeps local API responsive when minimized', 12, P.t2),
                    ],
                  ),
                ),
                Tog(p.keepBg, (v) => setState(() => p.keepBg = v)),
              ],
            ),
          ),
        ]),
        box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              t('Your API key', 12, P.t2),
              const SizedBox(height: 8),
              url(core.primaryKey.masked, f: () => copy(context, core.primaryKey.secret, 'API key copied')),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([core, theme]),
      builder: (c, _) {
        final hp = Resp.hPad(c);
        return Scaffold(
          backgroundColor: P.bg,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(hp, 14, hp, 8),
                      child: Row(
                        children: [
                          const SuperMobiaWordmark(height: 19),
                          const Spacer(),
                          PressScale(
                            onTap: () {
                              core.completeOnboarding();
                              widget.onFinished();
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(color: P.s1, borderRadius: r(99)),
                              child: t('Skip', 12.5, P.t2),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(hp, 8, hp, 20),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 260),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, anim) {
                            final dx = _forward ? 0.04 : -0.04;
                            return FadeTransition(
                              opacity: anim,
                              child: SlideTransition(
                                position: Tween<Offset>(begin: Offset(dx, 0), end: Offset.zero).animate(anim),
                                child: child,
                              ),
                            );
                          },
                          child: step == 0
                              ? _buildStep0()
                              : step == 1
                                  ? _buildStep1(c)
                                  : step == 2
                                      ? _buildStep2(c)
                                      : _buildStep3(),
                        ),
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.fromLTRB(hp, 12, hp, 18),
                      decoration: BoxDecoration(
                        color: P.bg,
                        border: Border(top: BorderSide(color: P.sep, width: 1)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _progressBar(),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              if (step > 0) ...[
                                Expanded(
                                  flex: 4,
                                  child: btn('Back', Ic.back, () => _go(step - 1), g: true),
                                ),
                                const SizedBox(width: 10),
                              ],
                              Expanded(
                                flex: 7,
                                child: btn(
                                  step < 3 ? 'Continue' : 'Open SuperMobia',
                                  step < 3 ? Ic.next : Ic.ok,
                                  () {
                                    if (step < 3) {
                                      _go(step + 1);
                                    } else {
                                      core.completeOnboarding();
                                      widget.onFinished();
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
