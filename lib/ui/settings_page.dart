import 'package:flutter/material.dart';

import '../core/core.dart';
import 'kit.dart';

class Settings extends StatelessWidget {
  const Settings({super.key});

  Widget _row(String a, Widget tr, {String? sub, VoidCallback? f}) {
    final child = Padding(
      padding: const EdgeInsets.symmetric(vertical: 15),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                t(a, 14, P.tx, true),
                if (sub != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: t(sub, 12, P.t2),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          tr,
        ],
      ),
    );
    if (f == null) return child;
    return PressScale(onTap: f, child: child);
  }

  Widget _themeCard(String n) {
    final on = theme.value == n;
    final p = pals[n]!;
    return PressScale(
      onTap: () => theme.value = n,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(color: on ? P.tx : P.s2, borderRadius: r(16)),
        child: Column(
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                alignment: Alignment.bottomLeft,
                decoration: BoxDecoration(color: p.bg, borderRadius: r(10)),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(height: 5, width: 30, decoration: BoxDecoration(color: p.tx, borderRadius: r(9))),
                    const SizedBox(height: 4),
                    Container(height: 5, width: 18, decoration: BoxDecoration(color: p.t2, borderRadius: r(9))),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 7),
            t(n, 11.5, on ? P.bg : P.tx, on, 1),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) => ListenableBuilder(
        listenable: Listenable.merge([core, theme]),
        builder: (_, __) {
          final p = core.prefs;
          final prof = core.hwProfile;
          void rebuild() => core.notifyListenersPublic();
          final cols = Resp.isWide(c) ? 5 : 3;

          return ListView(
            padding: Resp.pagePad(c),
            children: [
              lbl('Appearance'),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: pals.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent: 106,
                ),
                itemBuilder: (_, idx) => _themeCard(pals.keys.elementAt(idx)),
              ),
              lbl('Device & guide'),
              lst([
                _row(
                  'Hardware & AI specs',
                  AppIcon(Ic.next, size: 18, color: P.t2),
                  sub: prof == null ? 'CPU, GPU, RAM, NPU & benchmark' : '${prof.system.manufacturer} ${prof.system.model} · ${prof.aiCapability.overallStatus.label}',
                  f: () => core.tab.value = 6,
                ),
                _row(
                  'Rescan hardware',
                  core.hardwareDetecting ? const SlowSpinner(size: 18) : AppIcon(Ic.refresh, size: 18, color: P.t2),
                  sub: 'Re-tune threads and memory budget',
                  f: core.hardwareDetecting
                      ? null
                      : () async {
                          await core.detectHardware(autoConfigureIfFirstLaunch: true);
                          if (c.mounted) toast(c, 'Hardware settings refreshed');
                        },
                ),
                _row(
                  'Replay welcome tour',
                  AppIcon(Ic.next, size: 18, color: P.t2),
                  sub: 'Open the setup & device fit guide',
                  f: () {
                    p.onboarded = false;
                    rebuild();
                  },
                ),
              ]),
              lbl('Server'),
              lst([
                _row(
                  'Share on Wi-Fi',
                  Tog(p.share, (v) {
                    p.share = v;
                    rebuild();
                    core.restartServerIfRunning();
                  }),
                  sub: p.share ? 'Devices on your network can connect' : 'This device only (localhost)',
                ),
                _row(
                  'Port',
                  tag('${p.port}'),
                  sub: 'Tap to change HTTP port',
                  f: () async {
                    final v = await askText(c, 'Port', initial: '${p.port}', number: true);
                    final n = int.tryParse(v ?? '');
                    if (n != null && n >= 1024 && n <= 65535) {
                      p.port = n;
                      rebuild();
                      core.restartServerIfRunning();
                    } else if (v != null && c.mounted) {
                      toast(c, 'Use a port between 1024 and 65535.');
                    }
                  },
                ),
                _row(
                  'Require API key',
                  Tog(p.requireKey, (v) {
                    p.requireKey = v;
                    rebuild();
                  }),
                  sub: 'Protects API endpoints with Bearer auth',
                ),
                _row(
                  'Allow CORS',
                  Tog(p.cors, (v) {
                    p.cors = v;
                    rebuild();
                  }),
                  sub: 'Permits browser apps to call the API',
                ),
                _row(
                  'Auto-switch model by request',
                  Tog(p.autoSwitch, (v) {
                    p.autoSwitch = v;
                    rebuild();
                  }),
                  sub: 'Loads the requested model automatically',
                ),
                _row(
                  'Run in background',
                  Tog(p.keepBg, (v) {
                    p.keepBg = v;
                    rebuild();
                  }),
                  sub: 'Keeps server alive while minimized',
                ),
                _row(
                  'Start server on launch',
                  Tog(p.autoStart, (v) {
                    p.autoStart = v;
                    rebuild();
                  }),
                ),
                _row(
                  'Pause on low battery',
                  Tog(p.lowBatt, (v) {
                    p.lowBatt = v;
                    rebuild();
                  }),
                  sub: 'Stops below ${p.lowBattPct}% when unplugged',
                ),
                if (p.lowBatt)
                  _row(
                    'Battery cutoff',
                    stepper(
                      '${p.lowBattPct}%',
                      () {
                        p.lowBattPct = cl(p.lowBattPct - 5, 5, 50);
                        rebuild();
                      },
                      () {
                        p.lowBattPct = cl(p.lowBattPct + 5, 5, 50);
                        rebuild();
                      },
                    ),
                  ),
                _row(
                  'Unrestricted battery',
                  AppIcon(Ic.next, size: 18, color: P.t2),
                  sub: 'Prevents Android from pausing the server',
                  f: core.requestBatteryExemption,
                ),
              ]),
              lbl('Inference tuning'),
              lst([
                _row(
                  'CPU threads',
                  stepper(
                    '${p.threads}',
                    () {
                      p.threads = cl(p.threads - 1, 1, 16);
                      rebuild();
                    },
                    () {
                      p.threads = cl(p.threads + 1, 1, 16);
                      rebuild();
                    },
                  ),
                  sub: prof != null ? 'Recommended: ${prof.aiCapability.recommendedThreads} threads' : 'Applies on next load',
                ),
                _row(
                  'Default context',
                  stepper(
                    '${p.ctx}',
                    () {
                      p.ctx = cl(p.ctx - 1024, 512, 131072);
                      rebuild();
                    },
                    () {
                      p.ctx = cl(p.ctx + 1024, 512, 131072);
                      rebuild();
                    },
                  ),
                  sub: prof != null ? 'Recommended: ${prof.aiCapability.recommendedContextLength} tokens' : 'For newly added models',
                ),
              ]),
              lbl('Hugging Face'),
              lst([
                _row(
                  'Access token',
                  tag(p.hfToken.isEmpty ? 'Not set' : 'Set (${p.hfToken.substring(p.hfToken.length > 4 ? p.hfToken.length - 4 : 0)})'),
                  sub: 'Optional, for gated downloads',
                  f: () async {
                    final v = await askText(c, 'Hugging Face token', initial: p.hfToken, hint: 'hf_…');
                    if (v != null) {
                      p.hfToken = v;
                      rebuild();
                    }
                  },
                ),
              ]),
              const SizedBox(height: 20),
              Center(
                child: Column(
                  children: [
                    const SuperMobiaWordmark(height: 16),
                    const SizedBox(height: 6),
                    t('v1.2 · Local AI Engine', 11.5, P.t2),
                  ],
                ),
              ),
            ],
          );
        },
      );
}
