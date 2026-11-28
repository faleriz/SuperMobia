import 'package:flutter/material.dart';

import '../core/core.dart';
import '../core/hardware/hardware_models.dart';
import '../core/models.dart';
import 'kit.dart';

class HardwarePage extends StatelessWidget {
  const HardwarePage({super.key});

  Widget _kv(BuildContext c, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: Resp.kvWidth(c), child: t(k, 12, P.t2)),
            const SizedBox(width: 8),
            Expanded(child: t(v, 13)),
          ],
        ),
      );

  Widget _sectionCard(
    BuildContext c, {
    required String icon,
    required String title,
    required String hardwareName,
    required CapabilityStatus status,
    required List<Widget> specs,
    required String acceleration,
    required String limitations,
    Widget? footer,
  }) {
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
                child: AppIcon(icon, size: 20, color: P.tx),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    t(title, 12, P.t2, false, 1),
                    const SizedBox(height: 2),
                    t(hardwareName, 15, P.tx, true, 2),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              statusBadge(status),
            ],
          ),
          sep(),
          ...specs,
          const SizedBox(height: 10),
          _ExpandableNote(acceleration: acceleration, notes: limitations),
          if (footer != null) ...[
            const SizedBox(height: 12),
            footer,
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: core,
      builder: (c, _) {
        final prof = core.hwProfile;
        if (prof == null || (core.hardwareDetecting && prof.memory.totalBytes == 0)) {
          return const SkeletonDashboard(title: 'Scanning device hardware…');
        }

        final sys = prof.system;
        final cpu = prof.cpu;
        final gpu = prof.gpu;
        final mem = prof.memory;
        final npu = prof.npu;
        final sto = prof.storage;
        final ai = prof.aiCapability;
        final bench = prof.lastBenchmark;
        final cp = Resp.cardPad(c);

        return ListView(
          padding: Resp.pagePad(c),
          children: [
            Row(
              children: [
                Expanded(
                  child: t(
                    core.hardwareDetecting ? 'Refreshing telemetry…' : 'Updated ${ago(prof.detectedAt.millisecondsSinceEpoch)}',
                    12,
                    P.t2,
                    false,
                    1,
                  ),
                ),
                if (core.hardwareDetecting)
                  const SlowSpinner(size: 18)
                else
                  PressScale(
                    onTap: () => core.detectHardware(),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                      decoration: BoxDecoration(color: P.s1, borderRadius: r(99)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppIcon(Ic.refresh, size: 14, color: P.tx),
                          const SizedBox(width: 6),
                          t('Rescan', 12, P.tx, true),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),

            lbl('Device'),
            FadeRise(
              child: _sectionCard(
                c,
                icon: Ic.android,
                title: 'Android system',
                hardwareName: '${sys.manufacturer} ${sys.model}',
                status: sys.status,
                specs: [
                  _kv(c, 'Brand & model', '${sys.brand} · ${sys.deviceCodename}'),
                  _kv(c, 'OS version', 'Android ${sys.androidVersion} (API ${sys.apiLevel})'),
                  if (sys.securityPatch.isNotEmpty) _kv(c, 'Security patch', sys.securityPatch),
                  _kv(c, 'Architecture', sys.buildArchitecture),
                  _kv(c, 'ABIs', sys.supportedAbis.isEmpty ? 'Not Detected' : sys.supportedAbis.join(', ')),
                  _kv(
                    c,
                    'Battery',
                    sys.batteryLevel < 0
                        ? 'Not Detected'
                        : '${sys.batteryLevel}% · ${sys.batteryStatus}${sys.batteryTempC > 0 ? ' · ${sys.batteryTempC.toStringAsFixed(1)} °C' : ''}',
                  ),
                  _kv(c, 'Thermal state', sys.thermalStatusLabel),
                ],
                acceleration: sys.is64Bit ? '64-bit native execution (${sys.supported64BitAbis.join(', ')})' : '32-bit legacy ABI',
                limitations: sys.limitations,
              ),
            ),

            lbl('Processor (CPU)'),
            FadeRise(
              delayMs: 30,
              child: _sectionCard(
                c,
                icon: Ic.hw,
                title: 'SoC & CPU',
                hardwareName: '${cpu.manufacturer} ${cpu.socName != 'Not Detected' ? cpu.socName : cpu.model}',
                status: cpu.status,
                specs: [
                  _kv(c, 'Cores', '${cpu.availableCores} total (${cpu.performanceCores} perf · ${cpu.efficiencyCores} eff)'),
                  _kv(c, 'Topology', cpu.topologySummary),
                  _kv(c, 'Clock range', cpu.freqSummary),
                  for (final cl in cpu.clusters)
                    _kv(c, '${cl.role} (${cl.cores}x)', '${cl.microarch.isNotEmpty ? '${cl.microarch} · ' : ''}${cl.freqRange}'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final isa in cpu.instructionSets)
                        tag(isa, k: isa.contains('DOTPROD') || isa.contains('I8MM') || isa.contains('NEON')),
                    ],
                  ),
                ],
                acceleration: cpu.supportedAcceleration,
                limitations: cpu.limitations,
              ),
            ),

            lbl('Graphics (GPU)'),
            _sectionCard(
              c,
              icon: Ic.gpu,
              title: 'GPU',
              hardwareName: '${gpu.manufacturer} · ${gpu.model}',
              status: gpu.hardwareStatus,
              specs: [
                _kv(c, 'OpenGL ES', gpu.openGlEsVersion),
                _kv(c, 'Vulkan', gpu.vulkanSupported ? 'v${gpu.vulkanVersion}' : 'Not Detected'),
                _kv(c, 'Vulkan compute', gpu.vulkanComputeSupported ? 'Supported' : 'Not Detected'),
                _kv(c, 'OpenCL', gpu.openClAvailable ? 'Available' : 'Unavailable'),
                _kv(c, 'GGUF offload', gpu.runtimeOffloadStatus.label),
              ],
              acceleration: gpu.supportedAcceleration,
              limitations: gpu.limitations,
            ),

            lbl('Memory (RAM)'),
            _sectionCard(
              c,
              icon: Ic.ram,
              title: 'System RAM & AI budget',
              hardwareName: '${fmtBytes(mem.totalBytes)} RAM (${mem.memoryPressure} pressure)',
              status: mem.status,
              specs: [
                _kv(c, 'Free RAM', '${fmtBytes(mem.availableBytes)} of ${fmtBytes(mem.totalBytes)}'),
                _kv(c, 'AI safe budget', fmtBytes(mem.recommendedAiBudgetBytes)),
                if (mem.swapTotalBytes > 0) _kv(c, 'Swap / ZRAM', '${fmtBytes(mem.swapFreeBytes)} / ${fmtBytes(mem.swapTotalBytes)}'),
                const SizedBox(height: 10),
                Row(
                  children: [
                    SmoothRing(mem.usedFraction, size: 60, strokeWidth: 7, inset: 4),
                    const SizedBox(width: 14),
                    Expanded(child: t('${(mem.usedFraction * 100).toStringAsFixed(0)}% physical memory used', 13, P.t2)),
                  ],
                ),
              ],
              acceleration: mem.supportedAcceleration,
              limitations: mem.limitations,
            ),

            lbl('Neural (NPU)'),
            _sectionCard(
              c,
              icon: Ic.npu,
              title: 'Accelerators & delegates',
              hardwareName: npu.hardwareName,
              status: npu.hardwareStatus,
              specs: [
                _kv(c, 'Dedicated NPU', npu.dedicatedNpuDetected ? 'Exposed' : 'Not exposed'),
                _kv(c, 'NNAPI', npu.nnapiAvailable ? (npu.nnapiDeprecated ? 'Present (Android 15+ deprecated)' : 'Available') : 'Unavailable'),
                _kv(c, 'Runtime offload', npu.runtimeStatus.label),
                if (npu.vendorAccelerators.isNotEmpty) _kv(c, 'Vendor', npu.vendorAccelerators.join(', ')),
                _kv(c, 'Delegates', npu.supportedDelegates.join(' · ')),
              ],
              acceleration: npu.supportedAcceleration,
              limitations: npu.limitations,
            ),

            lbl('Storage'),
            _sectionCard(
              c,
              icon: Ic.disk,
              title: 'Internal flash',
              hardwareName: '${fmtBytes(sto.freeForModelsBytes)} free for models',
              status: sto.status,
              specs: [
                _kv(c, 'Total capacity', sto.totalBytes > 0 ? fmtBytes(sto.totalBytes) : 'Not Detected'),
                _kv(c, 'Available', fmtBytes(sto.availableBytes)),
                _kv(c, 'Model folder', fmtBytes(sto.usedByModelsBytes)),
                _kv(c, 'Flash type', sto.storageType),
              ],
              acceleration: sto.supportedAcceleration,
              limitations: sto.limitations,
            ),

            lbl('AI compatibility'),
            box(
              p: EdgeInsets.all(cp),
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
                            t('Max model tier', 12, P.t2),
                            t(ai.maxRecommendedParameterClass, 15, P.tx, true, 1),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      statusBadge(ai.overallStatus),
                    ],
                  ),
                  sep(),
                  _kv(c, 'CPU inference', ai.cpuInferenceStatus.label),
                  _kv(c, 'GPU inference', ai.gpuInferenceStatus.label),
                  _kv(c, 'NPU inference', ai.npuInferenceStatus.label),
                  _kv(c, 'Best threads', '${ai.recommendedThreads} performance threads'),
                  _kv(c, 'Best context', '${ai.recommendedContextLength} tokens'),
                  _kv(c, 'Quantizations', ai.suitableQuantizations.join(', ')),
                  _kv(c, 'Est. speed', '~${ai.estimatedPeakTokPerSec1B.toStringAsFixed(0)} tok/s (1B) · ~${ai.estimatedPeakTokPerSec3B.toStringAsFixed(0)} tok/s (3B)'),
                  sep(),
                  t('Runtimes', 12, P.t2, true),
                  const SizedBox(height: 8),
                  for (final f in ai.formatAssessments)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: P.s2, borderRadius: r(14)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              tag(f.format, k: f.runtimeInstalled),
                              statusBadge(f.status),
                            ],
                          ),
                          const SizedBox(height: 6),
                          t(f.runtimeName, 13, P.tx, true),
                          const SizedBox(height: 2),
                          t(f.activeBackend, 11.5, P.t2),
                        ],
                      ),
                    ),
                  const SizedBox(height: 6),
                  t('Parameter tiers', 12, P.t2, true),
                  const SizedBox(height: 8),
                  for (final tier in ai.tierAssessments)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: P.s2, borderRadius: r(14)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: t(tier.parameterTier, 13, P.tx, true, 1)),
                              const SizedBox(width: 8),
                              statusBadge(tier.status),
                            ],
                          ),
                          const SizedBox(height: 4),
                          t('${tier.recommendedQuantization} · ~${tier.estimatedRamGb.toStringAsFixed(1)} GB RAM', 12, P.t2),
                        ],
                      ),
                    ),
                ],
              ),
            ),

            lbl('Smart recommendations'),
            box(
              p: EdgeInsets.all(cp),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  t('Matched to ${fmtBytes(mem.availableBytes)} free RAM', 12, P.t2),
                  const SizedBox(height: 10),
                  for (var idx = 0; idx < prof.recommendations.length; idx++) ...[
                    if (idx > 0) Divider(height: 20, thickness: 1, color: P.sep),
                    _recRow(c, prof.recommendations[idx]),
                  ],
                ],
              ),
            ),

            lbl('Performance benchmark'),
            box(
              p: EdgeInsets.all(cp),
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
                        child: AppIcon(Ic.speed, size: 20, color: P.tx),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            t('Live hardware benchmark', 15, P.tx, true, 1),
                            t(
                              bench == null
                                  ? 'Measure real CPU & token speed'
                                  : 'Measured ${ago(bench.timestamp.millisecondsSinceEpoch)}',
                              12,
                              P.t2,
                              false,
                              1,
                            ),
                          ],
                        ),
                      ),
                      tag(bench == null ? 'Estimated' : 'Measured', k: bench != null),
                    ],
                  ),
                  sep(),
                  if (core.benchmarkRunning) ...[
                    SlowSpinner(label: core.benchmarkStage.isEmpty ? 'Running benchmark…' : core.benchmarkStage),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        SmoothRing(core.benchmarkProgress, size: 54, strokeWidth: 6, inset: 4),
                        const SizedBox(width: 14),
                        t('${(core.benchmarkProgress * 100).toStringAsFixed(0)}%', 22, P.tx, true),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ] else if (bench != null) ...[
                    _kv(c, 'CPU INT8', '${bench.cpuInt8Gops.toStringAsFixed(2)} GOPS'),
                    _kv(c, 'CPU FP32', '${bench.cpuFp32Gflops.toStringAsFixed(2)} GFLOPS'),
                    _kv(c, 'RAM bandwidth', '${bench.memoryBandwidthGbps.toStringAsFixed(2)} GB/s'),
                    if (bench.includedModelInference) ...[
                      _kv(c, 'Tested model', bench.testedModelId ?? 'Loaded model'),
                      if (bench.modelLoadTimeMs != null) _kv(c, 'Load time', '${(bench.modelLoadTimeMs! / 1000).toStringAsFixed(2)} s'),
                      _kv(c, 'Token speed', '${bench.tokenGenPerSec?.toStringAsFixed(2) ?? '—'} tok/s'),
                      _kv(c, 'First token', '${bench.timeToFirstTokenMs?.toStringAsFixed(0) ?? '—'} ms'),
                    ] else
                      _kv(c, 'LLM speed', 'Load a GGUF model to measure tok/s'),
                    _kv(
                      c,
                      'Thermal retention',
                      '${bench.sustainedSpeedRetentionPct.toStringAsFixed(0)}% (${bench.thermalThrottlingDetected ? 'throttled' : 'stable'})',
                    ),
                    const SizedBox(height: 12),
                  ] else ...[
                    t('Measure live CPU GOPS, RAM bandwidth, and model tok/s.', 12.5, P.t2),
                    const SizedBox(height: 12),
                  ],
                  btn(
                    core.benchmarkRunning ? 'Running benchmark…' : (bench == null ? 'Run benchmark' : 'Re-run benchmark'),
                    Ic.speed,
                    core.benchmarkRunning ? null : () => core.runHardwareBenchmark(),
                    busy: core.benchmarkRunning,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _recRow(BuildContext c, RecommendedModelSpec rSpec) {
    final canDownload = rSpec.status != CapabilityStatus.unsupported;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: t(rSpec.name, 14, P.tx, true, 1)),
            const SizedBox(width: 8),
            statusBadge(rSpec.status),
          ],
        ),
        const SizedBox(height: 4),
        t(rSpec.useCase, 12, P.t2, false, 2),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            tag('${rSpec.parameterCount} · ${rSpec.quantization}'),
            tag('${fmtBytes(rSpec.downloadBytes)} file'),
            tag('~${fmtBytes(rSpec.estimatedRamBytes)} RAM'),
          ],
        ),
        if (rSpec.warnings.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              AppIcon(Ic.warn, size: 14, color: P.t2),
              const SizedBox(width: 6),
              Expanded(child: t(rSpec.warnings.first, 11.5, P.t2, false, 2)),
            ],
          ),
        ],
        const SizedBox(height: 10),
        btn(
          canDownload ? 'Get model (${fmtBytes(rSpec.downloadBytes)})' : 'Download anyway',
          Ic.download,
          () {
            core.download(rSpec.url, expectedBytes: rSpec.downloadBytes);
            core.tab.value = 1;
            toast(c, 'Queued in Models');
          },
          g: !canDownload,
          height: 42,
        ),
      ],
    );
  }
}

class _ExpandableNote extends StatefulWidget {
  final String acceleration;
  final String notes;
  const _ExpandableNote({required this.acceleration, required this.notes});

  @override
  State<_ExpandableNote> createState() => _ExpandableNoteState();
}

class _ExpandableNoteState extends State<_ExpandableNote> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: P.s2, borderRadius: r(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PressScale(
            onTap: () => setState(() => _open = !_open),
            child: Row(
              children: [
                AppIcon(Ic.bolt, size: 14, color: P.tx),
                const SizedBox(width: 6),
                Expanded(child: t(widget.acceleration, 12, P.tx, false, _open ? 4 : 1)),
                const SizedBox(width: 6),
                AppIcon(_open ? Ic.up : Ic.down, size: 14, color: P.t2),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: _open
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppIcon(Ic.info, size: 14, color: P.t2),
                        const SizedBox(width: 6),
                        Expanded(child: t(widget.notes, 11.5, P.t2)),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
