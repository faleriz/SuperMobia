import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/core.dart';
import '../core/hardware/hardware_models.dart';
import '../core/models.dart';
import 'kit.dart';

class Models extends StatefulWidget {
  const Models({super.key});
  @override
  State<Models> createState() => _ModelsState();
}

class _ModelsState extends State<Models> {
  final urlC = TextEditingController();
  bool importing = false;

  @override
  void dispose() {
    urlC.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    setState(() => importing = true);
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.any, withData: false);
      final path = r?.files.single.path;
      if (path != null) {
        final name = await core.importPicked(path);
        if (mounted) toast(context, 'Imported $name');
      }
    } catch (e) {
      if (mounted) toast(context, '$e');
    } finally {
      if (mounted) setState(() => importing = false);
    }
  }

  String _fitLabel(CapabilityStatus s) {
    switch (s) {
      case CapabilityStatus.supported:
        return 'Safe fit';
      case CapabilityStatus.partiallySupported:
        return 'Tight fit';
      case CapabilityStatus.unsupported:
        return 'Too large';
      default:
        return s.label;
    }
  }

  Widget _dl(DownloadTask d) => item(
        Ic.download,
        d.file,
        d.status == 'error'
            ? (d.error ?? 'Download failed')
            : d.status == 'done'
                ? 'Ready on device'
                : d.status == 'paused'
                    ? 'Paused at ${fmtBytes(d.received)}'
                    : '${fmtBytes(d.received)}${d.total > 0 ? ' / ${fmtBytes(d.total)}' : ''}',
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if ((d.status == 'downloading' || d.status == 'paused') && d.total > 0) ...[
              SmoothRing(d.progress, size: 32, strokeWidth: 3.5, inset: 3),
              const SizedBox(width: 8),
            ],
            if (d.status == 'downloading') ...[
              if (d.total <= 0) ...[const SlowSpinner(size: 16), const SizedBox(width: 8)],
              ResponseIconBtn(icon: Ic.pause, onTap: d.pause, size: 36, iconSize: 17, radius: 10, bg: P.s2, fg: P.tx),
            ],
            if (d.status == 'paused' || d.status == 'error')
              ResponseIconBtn(icon: Ic.resume, onTap: () => core.resumeDownload(d), size: 36, iconSize: 17, radius: 10, bg: P.s2, fg: P.tx),
            const SizedBox(width: 6),
            ResponseIconBtn(icon: Ic.close, onTap: () => core.removeDownload(d), size: 36, iconSize: 16, radius: 10, bg: P.s2, fg: P.t2),
          ],
        ),
      );

  Widget _recCard(BuildContext c, RecommendedModelSpec s) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: t(s.name, 14, P.tx, true, 1)),
              const SizedBox(width: 8),
              statusBadge(s.status),
            ],
          ),
          const SizedBox(height: 4),
          t(s.useCase, 12, P.t2, false, 2),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              tag('${fmtBytes(s.downloadBytes)} file'),
              tag('~${fmtBytes(s.estimatedRamBytes)} RAM'),
              tag(_fitLabel(s.status), k: s.status == CapabilityStatus.supported),
            ],
          ),
          if (s.warnings.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                AppIcon(Ic.warn, size: 13, color: P.t2),
                const SizedBox(width: 6),
                Expanded(child: t(s.warnings.first, 11.5, P.t2, false, 2)),
              ],
            ),
          ],
          const SizedBox(height: 10),
          btn(
            s.status == CapabilityStatus.unsupported ? 'Download anyway' : 'Get model (${fmtBytes(s.downloadBytes)})',
            Ic.download,
            () async {
              if (s.status == CapabilityStatus.unsupported) {
                final ok = await confirm(
                  c,
                  'Needs ~${fmtBytes(s.estimatedRamBytes)} RAM, which may exceed safe memory. Download anyway?',
                  ok: 'Download anyway',
                );
                if (!ok) return;
              }
              core.download(s.url, expectedBytes: s.downloadBytes);
              if (c.mounted) toast(c, 'Download queued');
            },
            g: s.status == CapabilityStatus.unsupported,
            flashLabel: 'Queued',
            height: 44,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext c) => ListenableBuilder(
        listenable: core,
        builder: (_, __) {
          final free = core.freeDisk;
          final used = core.modelsBytes;
          final frac = free == null || (used + free) == 0 ? 0.0 : used / (used + free);
          final prof = core.hwProfile;
          final recs = prof?.recommendations ?? const <RecommendedModelSpec>[];
          final cp = Resp.cardPad(c);

          return ListView(
            padding: Resp.pagePad(c),
            children: [
              lbl('On device (${core.models.length})'),
              if (core.modelsScanning && core.models.isEmpty)
                const SkeletonCard(lines: 3, noBg: true)
              else if (core.models.isEmpty)
                box(
                  p: EdgeInsets.all(cp),
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(color: P.s2, borderRadius: r(12)),
                        alignment: Alignment.center,
                        child: AppIcon(Ic.models, size: 20, color: P.t2),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: t('No models installed yet. Pick a device-matched model below.', 13, P.t2)),
                    ],
                  ),
                )
              else
                FadeRise(
                  child: lst([
                    for (final m in core.models)
                      Builder(builder: (_) {
                        final check = core.evaluateModelLoad(m);
                        final isLoaded = core.loaded?.file == m.file;
                        final estRam = check != null ? ' / ${fmtBytes(check.requiredBytes)} RAM' : '';
                        return item(
                          Ic.models,
                          m.id,
                          '${m.size} · ${m.quant} · ctx ${m.ctx}$estRam',
                          isLoaded
                              ? statusPill('Loaded', active: true, icon: Ic.okCircle)
                              : (core.loading
                                  ? const SlowSpinner(size: 18)
                                  : (check != null ? statusBadge(check.status) : tag(m.format))),
                          f: () => sheet(c, _ModelSheet(m)),
                        );
                      }),
                  ]),
                ),
              box(
                p: const EdgeInsets.symmetric(horizontal: 18),
                item(
                  Ic.add,
                  importing ? 'Importing model…' : 'Import GGUF file',
                  'Select a .gguf file from storage',
                  importing ? const SlowSpinner(size: 18) : AppIcon(Ic.next, size: 18, color: P.t2),
                  f: importing ? null : _import,
                ),
              ),
              lbl('Direct link'),
              box(
                p: EdgeInsets.all(cp),
                Column(
                  children: [
                    field(urlC, 'https://…/model-Q4_K_M.gguf', mono: true),
                    const SizedBox(height: 12),
                    btn(
                      'Download GGUF',
                      Ic.download,
                      () {
                        core.download(urlC.text);
                        if (core.notice == null) urlC.clear();
                      },
                      flashLabel: 'Started',
                    ),
                  ],
                ),
              ),
              if (core.downloads.isNotEmpty) lst([for (final d in core.downloads) _dl(d)]),
              lbl('Matched for your phone'),
              if (prof == null && core.hardwareDetecting)
                const SkeletonCard(lines: 4, noBg: true)
              else if (recs.isNotEmpty)
                lst([for (final s in recs) _recCard(c, s)]),
              lbl('Storage & RAM budget'),
              box(
                p: EdgeInsets.all(cp),
                Row(
                  children: [
                    SmoothRing(frac, size: 78, strokeWidth: 8, inset: 5),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          t('${fmtBytes(used)} used', 19, P.tx, true, 1),
                          const SizedBox(height: 2),
                          t(free == null ? 'Free space unknown' : '${fmtBytes(free)} free on device', 12, P.t2, false, 1),
                          if (prof != null) ...[
                            const SizedBox(height: 6),
                            tag('Safe AI RAM ${fmtBytes(prof.memory.recommendedAiBudgetBytes)}', k: true),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Center(
                child: t(
                  prof == null
                      ? 'Engine: llama.cpp (GGUF)'
                      : 'Engine: llama.cpp · ${prof.cpu.supportedAcceleration} · ${core.prefs.threads} threads',
                  11.5,
                  P.t2,
                  false,
                  2,
                ),
              ),
            ],
          );
        },
      );
}

class _ModelSheet extends StatefulWidget {
  final ModelInfo m;
  const _ModelSheet(this.m);
  @override
  State<_ModelSheet> createState() => _ModelSheetState();
}

class _ModelSheetState extends State<_ModelSheet> {
  late final idC = TextEditingController(text: widget.m.id);
  late int ctx = widget.m.ctx;
  bool busy = false;

  @override
  void dispose() {
    idC.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final changedCtx = ctx != widget.m.ctx;
    await core.setModelCfg(widget.m, id: idC.text.trim().isEmpty ? null : idC.text, ctx: ctx);
    if (changedCtx && core.loaded?.file == widget.m.file && mounted) {
      toast(context, 'Context applies on next load.');
    }
  }

  @override
  Widget build(BuildContext c) {
    final m = widget.m;
    final isLoaded = core.loaded?.file == m.file;
    final tempModel = ModelInfo(
      file: m.file,
      path: m.path,
      bytes: m.bytes,
      id: m.id,
      ctx: ctx,
      modified: m.modified,
    );
    final check = core.evaluateModelLoad(tempModel);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: t(m.file, 17, P.tx, true, 2)),
            const SizedBox(width: 8),
            if (check != null) statusBadge(check.status),
          ],
        ),
        const SizedBox(height: 4),
        t('${m.size} · ${m.quant}${check != null ? ' · Est. RAM ${fmtBytes(check.requiredBytes)}' : ''}', 12, P.t2),
        if (check != null && check.hasWarning) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: P.s2, borderRadius: r(14)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIcon(Ic.warn, size: 15, color: P.tx),
                const SizedBox(width: 8),
                Expanded(child: t(check.message, 12, P.t2)),
              ],
            ),
          ),
        ],
        sep(),
        t('API model ID', 12, P.t2),
        const SizedBox(height: 8),
        field(idC, 'model-id', mono: true),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: t('Context length')),
            stepper('$ctx', () => setState(() => ctx = cl(ctx - 1024, 512, 131072)), () => setState(() => ctx = cl(ctx + 1024, 512, 131072))),
          ],
        ),
        const SizedBox(height: 4),
        t('Higher context uses more RAM.', 11.5, P.t2),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: btn(
                'Delete',
                Ic.trash,
                busy
                    ? null
                    : () async {
                        if (await confirm(c, 'Delete ${m.file}?')) {
                          await core.deleteModel(m);
                          if (c.mounted) Navigator.pop(c);
                        }
                      },
                g: true,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: btn(
                busy ? 'Loading…' : (isLoaded ? 'Unload' : 'Load model'),
                isLoaded ? Ic.stop : Ic.play,
                busy
                    ? null
                    : () async {
                        if (!isLoaded && check != null && check.status == CapabilityStatus.unsupported) {
                          final proceed = await confirm(
                            c,
                            'Needs ~${fmtBytes(check.requiredBytes)} RAM. Attempt loading anyway?',
                            ok: 'Load anyway',
                          );
                          if (!proceed) return;
                        }
                        setState(() => busy = true);
                        await _save();
                        try {
                          if (isLoaded) {
                            await core.unloadModel();
                          } else {
                            final fresh = core.models.firstWhere((e) => e.file == m.file, orElse: () => m);
                            await core.loadModel(fresh);
                          }
                          if (c.mounted) Navigator.pop(c);
                        } catch (e) {
                          if (c.mounted) {
                            toast(c, '$e');
                            setState(() => busy = false);
                          }
                        }
                      },
                busy: busy,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
