import 'dart:math';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/hardware/hardware_models.dart';

// ---------- Themes (monochrome) ----------
class Pal {
  final Color bg, s1, s2, tx, t2, sep;
  const Pal(this.bg, this.s1, this.s2, this.tx, this.t2, this.sep);
}

const pals = <String, Pal>{
  'Carbon': Pal(Color(0xFF0B0B0C), Color(0xFF151516), Color(0xFF1F1F21), Color(0xFFF2F2F2), Color(0xFF8C8C91), Color(0xFF252527)),
  'OLED': Pal(Color(0xFF000000), Color(0xFF0E0E0E), Color(0xFF1A1A1A), Color(0xFFFFFFFF), Color(0xFF808080), Color(0xFF1F1F1F)),
  'Graphite': Pal(Color(0xFF1C1D20), Color(0xFF26272B), Color(0xFF303135), Color(0xFFECECEC), Color(0xFF9A9BA1), Color(0xFF34353A)),
  'Ash': Pal(Color(0xFFE6E6E7), Color(0xFFF3F3F4), Color(0xFFFFFFFF), Color(0xFF151516), Color(0xFF707076), Color(0xFFD5D5D7)),
  'Paper': Pal(Color(0xFFF4F4F4), Color(0xFFFFFFFF), Color(0xFFEBEBEB), Color(0xFF111111), Color(0xFF75757A), Color(0xFFE4E4E4)),
};

final theme = ValueNotifier<String>('Carbon');
Pal get P => pals[theme.value] ?? pals['Carbon']!;

// ---------- Coolicons SVG Registry ----------
class Ic {
  static const String home = 'assets/icons/home.svg';
  static const String models = 'assets/icons/models.svg';
  static const String hub = 'assets/icons/download.svg';
  static const String chat = 'assets/icons/chat.svg';
  static const String key = 'assets/icons/key.svg';
  static const String logs = 'assets/icons/logs.svg';
  static const String set = 'assets/icons/settings.svg';
  static const String sliders = 'assets/icons/sliders.svg';
  static const String search = 'assets/icons/search.svg';
  static const String play = 'assets/icons/play.svg';
  static const String stop = 'assets/icons/stop.svg';
  static const String copy = 'assets/icons/copy.svg';
  static const String copyCheck = 'assets/icons/copy_check.svg';
  static const String globe = 'assets/icons/globe.svg';
  static const String trash = 'assets/icons/trash.svg';
  static const String add = 'assets/icons/plus.svg';
  static const String minus = 'assets/icons/minus.svg';
  static const String back = 'assets/icons/chevron_left.svg';
  static const String next = 'assets/icons/chevron_right.svg';
  static const String down = 'assets/icons/chevron_down.svg';
  static const String up = 'assets/icons/chevron_up.svg';
  static const String send = 'assets/icons/send.svg';
  static const String bolt = 'assets/icons/bolt.svg';
  static const String box = 'assets/icons/box.svg';
  static const String ok = 'assets/icons/check.svg';
  static const String okCircle = 'assets/icons/circle_check.svg';
  static const String share = 'assets/icons/share.svg';
  static const String download = 'assets/icons/download.svg';
  static const String pause = 'assets/icons/pause.svg';
  static const String close = 'assets/icons/close.svg';
  static const String closeCircle = 'assets/icons/circle_close.svg';
  static const String qr = 'assets/icons/qr_code.svg';
  static const String resume = 'assets/icons/play.svg';
  static const String hw = 'assets/icons/cpu.svg';
  static const String gpu = 'assets/icons/gpu.svg';
  static const String ram = 'assets/icons/ram.svg';
  static const String disk = 'assets/icons/disk.svg';
  static const String npu = 'assets/icons/npu.svg';
  static const String android = 'assets/icons/mobile.svg';
  static const String speed = 'assets/icons/gauge.svg';
  static const String refresh = 'assets/icons/refresh.svg';
  static const String warn = 'assets/icons/warning.svg';
  static const String info = 'assets/icons/info.svg';
  static const String terminal = 'assets/icons/terminal.svg';
  static const String shield = 'assets/icons/shield_check.svg';
  static const String server = 'assets/icons/server.svg';
  static const String help = 'assets/icons/help.svg';
}

class AppIcon extends StatelessWidget {
  final String asset;
  final double size;
  final Color? color;

  const AppIcon(this.asset, {super.key, this.size = 20, this.color});

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      asset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      colorFilter: ColorFilter.mode(color ?? P.tx, BlendMode.srcIn),
    );
  }
}

// ---------- Responsive Auto-Layout Helpers ----------
class Resp {
  static double width(BuildContext c) => MediaQuery.sizeOf(c).width;
  static bool isCompact(BuildContext c) => width(c) < 380;
  static bool isWide(BuildContext c) => width(c) >= 680;
  static bool isLarge(BuildContext c) => width(c) >= 980;
  static double hPad(BuildContext c) => isCompact(c) ? 16 : (isWide(c) ? 24 : 20);
  static EdgeInsets pagePad(BuildContext c) => EdgeInsets.fromLTRB(hPad(c), 4, hPad(c), 24);
  static double cardPad(BuildContext c) => isCompact(c) ? 14 : 18;
  static double kvWidth(BuildContext c) => isCompact(c) ? 102 : (isWide(c) ? 156 : 128);
  static double contentMaxWidth(BuildContext c) => isLarge(c) ? 1040 : 880;
}

// ---------- Brand Wordmark (transparent background) ----------
class SuperMobiaWordmark extends StatelessWidget {
  final double height;
  final Color? color;

  const SuperMobiaWordmark({super.key, this.height = 22, this.color});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/brand/supermobia_wordmark.png',
      height: height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      color: color ?? P.tx,
      colorBlendMode: BlendMode.srcIn,
    );
  }
}

// ---------- Typography & Layout Helpers ----------
TextStyle ts([double z = 14, Color? c, bool l = false]) => GoogleFonts.plusJakartaSans(
      fontSize: z,
      color: c ?? P.tx,
      fontWeight: l ? FontWeight.w500 : FontWeight.w400,
      letterSpacing: z >= 22 ? -0.35 : 0.0,
      height: 1.35,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

Widget t(String s, [double z = 14, Color? c, bool l = false, int? maxLines]) => Text(
      s,
      style: ts(z, c, l),
      maxLines: maxLines,
      overflow: maxLines != null ? TextOverflow.ellipsis : null,
    );

BorderRadius r(double v) => BorderRadius.circular(v);
int cl(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);
const pad = EdgeInsets.fromLTRB(20, 4, 20, 24);

Widget box(Widget ch, {EdgeInsets? p, EdgeInsets? margin}) => AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      margin: margin ?? const EdgeInsets.only(bottom: 12),
      padding: p ?? const EdgeInsets.all(18),
      decoration: BoxDecoration(color: P.s1, borderRadius: r(20)),
      child: ch,
    );

Widget lbl(String s) => Padding(
      padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
      child: t(s, 13, P.t2, true),
    );

Widget sep() => Divider(height: 24, thickness: 1, color: P.sep);

Widget tag(String s, {bool k = false, String? icon}) => AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: k ? P.tx : P.s2, borderRadius: r(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            AppIcon(icon, size: 12, color: k ? P.bg : P.t2),
            const SizedBox(width: 5),
          ],
          Flexible(child: t(s, 11, k ? P.bg : P.t2, k, 1)),
        ],
      ),
    );

/// Crisp icon-based status pill (no dots).
Widget statusPill(String label, {required bool active, String? icon}) => AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: active ? P.tx : P.s2,
        borderRadius: r(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            AppIcon(icon, size: 12, color: active ? P.bg : P.t2),
            const SizedBox(width: 5),
          ],
          t(label, 11, active ? P.bg : P.t2, active, 1),
        ],
      ),
    );

/// Displays hardware capability status using Coolicons SVGs (zero dots).
Widget statusBadge(CapabilityStatus s) {
  final isSupported = s == CapabilityStatus.supported;
  final isPartial = s == CapabilityStatus.partiallySupported;
  final isUnsupported = s == CapabilityStatus.unsupported;
  final Color bgCol = isSupported
      ? P.tx
      : (isPartial
          ? P.tx.withAlpha(34)
          : (isUnsupported ? P.s2 : P.s2.withAlpha(180)));
  final Color txCol = isSupported ? P.bg : (isPartial ? P.tx : P.t2);
  final String icon = isSupported
      ? Ic.okCircle
      : (isPartial
          ? Ic.warn
          : (isUnsupported ? Ic.closeCircle : Ic.help));
  return AnimatedContainer(
    duration: const Duration(milliseconds: 200),
    curve: Curves.easeOutCubic,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: bgCol,
      borderRadius: r(99),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIcon(icon, size: 12, color: txCol),
        const SizedBox(width: 5),
        t(s.label, 11, txCol, isSupported, 1),
      ],
    ),
  );
}

// ---------- Tactile Response Interactions ----------
class PressScale extends StatefulWidget {
  final Widget child;
  final bool enabled;
  final VoidCallback? onTap;
  final bool haptic;

  const PressScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.onTap,
    this.haptic = true,
  });

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;
  bool _hover = false;

  void _setDown(bool v) {
    if (!widget.enabled || _down == v) return;
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final scale = !widget.enabled ? 1.0 : (_down ? 0.965 : (_hover ? 1.008 : 1.0));
    final opacity = !widget.enabled ? 0.45 : (_down ? 0.86 : 1.0);
    return MouseRegion(
      cursor: widget.enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() {
        _hover = false;
        _down = false;
      }),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) {
          if (widget.enabled && widget.haptic) {
            HapticFeedback.selectionClick();
          }
          _setDown(true);
        },
        onPointerUp: (_) => _setDown(false),
        onPointerCancel: (_) => _setDown(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? widget.onTap : null,
          child: AnimatedScale(
            scale: scale,
            duration: Duration(milliseconds: _down ? 90 : 180),
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              opacity: opacity,
              duration: const Duration(milliseconds: 110),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class ResponseButton extends StatefulWidget {
  final String label;
  final String icon;
  final VoidCallback? onTap;
  final bool ghost;
  final bool busy;
  final String? flashLabel;
  final double height;

  const ResponseButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.ghost = false,
    this.busy = false,
    this.flashLabel,
    this.height = 50,
  });

  @override
  State<ResponseButton> createState() => _ResponseButtonState();
}

class _ResponseButtonState extends State<ResponseButton> {
  bool _down = false;
  bool _hover = false;
  bool _flashed = false;

  void _trigger() {
    if (widget.busy || widget.onTap == null) return;
    HapticFeedback.lightImpact();
    widget.onTap!();
    if (widget.flashLabel != null && mounted) {
      setState(() => _flashed = true);
      Future<void>.delayed(const Duration(milliseconds: 1300), () {
        if (mounted) setState(() => _flashed = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = !widget.busy && widget.onTap != null;
    final fg = widget.ghost ? P.tx : P.bg;
    final baseBg = widget.ghost ? P.s2 : P.tx;
    final activeBg = _down
        ? Color.lerp(baseBg, widget.ghost ? P.sep : P.t2, 0.25)!
        : (_hover && enabled ? Color.lerp(baseBg, widget.ghost ? P.sep : P.bg, 0.08)! : baseBg);
    final labelText = _flashed && widget.flashLabel != null ? widget.flashLabel! : widget.label;
    final iconAsset = _flashed ? Ic.ok : widget.icon;

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() {
        _hover = false;
        _down = false;
      }),
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: enabled ? _trigger : null,
        child: AnimatedScale(
          scale: !enabled ? 1.0 : (_down ? 0.968 : (_hover ? 1.005 : 1.0)),
          duration: Duration(milliseconds: _down ? 85 : 180),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: (!enabled && !widget.busy) ? 0.45 : 1.0,
            duration: const Duration(milliseconds: 150),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              height: widget.height,
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: activeBg,
                borderRadius: r(16),
              ),
              alignment: Alignment.center,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: Row(
                  key: ValueKey('$labelText-${widget.busy}-$_flashed'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.busy)
                      SlowSpinner(size: 18, color: fg, strokeWidth: 2.0)
                    else
                      AppIcon(iconAsset, size: 19, color: fg),
                    const SizedBox(width: 8),
                    Flexible(child: t(labelText, 14, fg, !widget.ghost, 1)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget btn(String s, String i, VoidCallback? f, {bool g = false, bool busy = false, String? flashLabel, double height = 50}) =>
    ResponseButton(label: s, icon: i, onTap: f, ghost: g, busy: busy, flashLabel: flashLabel, height: height);

class ResponseIconBtn extends StatelessWidget {
  final String icon;
  final VoidCallback? onTap;
  final bool active;
  final double size;
  final double iconSize;
  final double radius;
  final Color? bg;
  final Color? fg;

  const ResponseIconBtn({
    super.key,
    required this.icon,
    required this.onTap,
    this.active = false,
    this.size = 40,
    this.iconSize = 20,
    this.radius = 13,
    this.bg,
    this.fg,
  });

  @override
  Widget build(BuildContext context) {
    final fill = bg ?? (active ? P.tx : P.s1);
    final tint = fg ?? (active ? P.bg : P.tx);
    return PressScale(
      enabled: onTap != null,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        width: size,
        height: size,
        decoration: BoxDecoration(color: fill, borderRadius: r(radius)),
        alignment: Alignment.center,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 160),
          child: AppIcon(icon, key: ValueKey('$icon-$active'), size: iconSize, color: tint),
        ),
      ),
    );
  }
}

Widget chip(String s, bool on, {VoidCallback? f, Color? off, String? icon}) => PressScale(
      enabled: f != null,
      onTap: f,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
        decoration: BoxDecoration(color: on ? P.tx : (off ?? P.s1), borderRadius: r(99)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              AppIcon(icon, size: 14, color: on ? P.bg : P.t2),
              const SizedBox(width: 6),
            ],
            t(s, 13.5, on ? P.bg : P.t2, on),
          ],
        ),
      ),
    );

Widget chips(List<Widget> c) => SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: c));

class CopyTile extends StatefulWidget {
  final String text;
  final VoidCallback? onTap;
  const CopyTile(this.text, {super.key, this.onTap});

  @override
  State<CopyTile> createState() => _CopyTileState();
}

class _CopyTileState extends State<CopyTile> {
  bool _copied = false;

  void _handleTap() {
    widget.onTap?.call();
    if (!mounted) return;
    setState(() => _copied = true);
    Future<void>.delayed(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return PressScale(
      enabled: widget.onTap != null,
      onTap: widget.onTap != null ? _handleTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(color: P.s2, borderRadius: r(14)),
        child: Row(
          children: [
            Expanded(
              child: Text(
                widget.text,
                style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: P.tx),
                overflow: TextOverflow.ellipsis,
                maxLines: 2,
              ),
            ),
            const SizedBox(width: 10),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: _copied
                  ? Row(
                      key: const ValueKey('copied'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppIcon(Ic.copyCheck, size: 17, color: P.tx),
                        const SizedBox(width: 4),
                        t('Copied', 11, P.tx, true),
                      ],
                    )
                  : AppIcon(Ic.copy, key: const ValueKey('copy'), size: 17, color: P.t2),
            ),
          ],
        ),
      ),
    );
  }
}

Widget url(String s, {VoidCallback? f}) => CopyTile(s, onTap: f);

Widget item(String i, String a, String b, Widget tr, {VoidCallback? f, Widget? extra}) {
  final row = Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: P.s2, borderRadius: r(13)),
          alignment: Alignment.center,
          child: AppIcon(i, size: 20, color: P.tx),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(a, style: ts(14, P.tx, true), maxLines: 1, overflow: TextOverflow.ellipsis),
              if (b.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(b, style: ts(12, P.t2), maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
              if (extra != null) ...[
                const SizedBox(height: 6),
                extra,
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        tr,
      ],
    ),
  );
  if (f == null) return row;
  return PressScale(onTap: f, child: row);
}

Widget lst(List<Widget> c, {EdgeInsets? p}) {
  final o = <Widget>[];
  for (var k = 0; k < c.length; k++) {
    if (k > 0) o.add(Divider(height: 1, thickness: 1, color: P.sep));
    o.add(c[k]);
  }
  return box(Column(children: o), p: p ?? const EdgeInsets.symmetric(horizontal: 18, vertical: 4));
}

Widget grid(List<Widget> c, {int n = 2, double ar = 1.6}) => GridView.count(
      crossAxisCount: n,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: ar,
      children: c,
    );

Future<T?> sheetOf<T>(BuildContext c, Widget Function(BuildContext) body) => showModalBottomSheet<T>(
      context: c,
      isScrollControlled: true,
      backgroundColor: P.s1,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (x) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + MediaQuery.of(x).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: P.s2, borderRadius: r(9)))),
                const SizedBox(height: 18),
                body(x),
              ],
            ),
          ),
        ),
      ),
    );

void sheet(BuildContext c, Widget body) => sheetOf<void>(c, (_) => body);

Widget field(TextEditingController c, String hint, {bool mono = false, int lines = 1}) => TextField(
      controller: c,
      minLines: 1,
      maxLines: lines,
      style: mono ? TextStyle(fontFamily: 'monospace', fontSize: 12.5, color: P.tx) : ts(),
      decoration: InputDecoration(
        filled: true,
        fillColor: P.s2,
        hintText: hint,
        hintStyle: ts(14, P.t2),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(borderRadius: r(14), borderSide: BorderSide.none),
      ),
    );

// ---------- Smooth Entrance Animation ----------
class FadeRise extends StatefulWidget {
  final Widget child;
  final int delayMs;
  const FadeRise({super.key, required this.child, this.delayMs = 0});

  @override
  State<FadeRise> createState() => _FadeRiseState();
}

class _FadeRiseState extends State<FadeRise> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  late final Animation<double> _opacity = CurvedAnimation(parent: _ctl, curve: Curves.easeOutCubic);
  late final Animation<Offset> _offset = Tween<Offset>(
    begin: const Offset(0, 0.03),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _ctl, curve: Curves.easeOutCubic));

  @override
  void initState() {
    super.initState();
    if (widget.delayMs <= 0) {
      _ctl.forward();
    } else {
      Future<void>.delayed(Duration(milliseconds: widget.delayMs), () {
        if (mounted) _ctl.forward();
      });
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(position: _offset, child: widget.child),
    );
  }
}

// ---------- Slow Spinner Loading Widget ----------
class SlowSpinner extends StatefulWidget {
  final double size;
  final Color? color;
  final double strokeWidth;
  final String? label;

  const SlowSpinner({
    super.key,
    this.size = 22,
    this.color,
    this.strokeWidth = 2.2,
    this.label,
  });

  @override
  State<SlowSpinner> createState() => _SlowSpinnerState();
}

class _SlowSpinnerState extends State<SlowSpinner> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color ?? P.tx;
    final spinner = SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _ctl,
        builder: (_, __) => CustomPaint(
          painter: _SlowSpinnerPainter(_ctl.value, c, widget.strokeWidth),
        ),
      ),
    );
    if (widget.label == null || widget.label!.isEmpty) return spinner;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        spinner,
        const SizedBox(width: 10),
        Flexible(child: t(widget.label!, 13, P.t2)),
      ],
    );
  }
}

class _SlowSpinnerPainter extends CustomPainter {
  final double progress;
  final Color color;
  final double strokeWidth;
  const _SlowSpinnerPainter(this.progress, this.color, this.strokeWidth);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      strokeWidth,
      strokeWidth,
      size.width - strokeWidth * 2,
      size.height - strokeWidth * 2,
    );
    canvas.drawArc(
      rect,
      0,
      2 * pi,
      false,
      Paint()
        ..color = color.withAlpha(34)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
    final startAngle = progress * 2 * pi - pi / 2;
    final sweepAngle = pi * (0.65 + 0.25 * sin(progress * 2 * pi));
    canvas.drawArc(
      rect,
      startAngle,
      sweepAngle,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SlowSpinnerPainter old) => old.progress != progress || old.color != color;
}

// ---------- Background-Free Shimmer Skeleton Loading ----------
class SkeletonBox extends StatefulWidget {
  final double width;
  final double height;
  final double radius;
  final EdgeInsets? margin;

  const SkeletonBox({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.radius = 10,
    this.margin,
  });

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctl,
      builder: (_, __) {
        final slide = -1.2 + (_ctl.value * 2.4);
        final base = P.tx.withAlpha(14);
        final highlight = P.tx.withAlpha(34);
        return Container(
          width: widget.width,
          height: widget.height,
          margin: widget.margin,
          decoration: BoxDecoration(
            borderRadius: r(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(slide - 0.8, 0),
              end: Alignment(slide + 0.8, 0),
              colors: [base, highlight, base],
            ),
          ),
        );
      },
    );
  }
}

/// Clean skeleton block without heavy background box clutter.
class SkeletonCard extends StatelessWidget {
  final int lines;
  final bool showHeaderBadge;
  final bool noBg;

  const SkeletonCard({
    super.key,
    this.lines = 3,
    this.showHeaderBadge = true,
    this.noBg = true,
  });

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const SkeletonBox(width: 40, height: 40, radius: 12),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 140, height: 14, radius: 7),
                  SizedBox(height: 6),
                  SkeletonBox(width: 92, height: 10, radius: 5),
                ],
              ),
            ),
            if (showHeaderBadge) const SkeletonBox(width: 72, height: 22, radius: 99),
          ],
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < lines; i++)
          SkeletonBox(
            width: i == lines - 1 ? 180 : double.infinity,
            height: 12,
            radius: 6,
            margin: EdgeInsets.only(bottom: i == lines - 1 ? 0 : 9),
          ),
      ],
    );

    if (noBg) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 18),
        child: content,
      );
    }
    return box(content);
  }
}

class SkeletonDashboard extends StatelessWidget {
  final String title;
  const SkeletonDashboard({super.key, this.title = 'Checking device…'});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: Resp.pagePad(context),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Row(
            children: [
              const SlowSpinner(size: 20),
              const SizedBox(width: 12),
              Expanded(child: t(title, 13.5, P.t2)),
            ],
          ),
        ),
        const SizedBox(height: 6),
        const SkeletonCard(lines: 3, noBg: true),
        const SkeletonCard(lines: 4, noBg: true),
        const SkeletonCard(lines: 3, noBg: true),
      ],
    );
  }
}

// ---------- Dialogs / Feedback ----------
void toast(BuildContext c, String s) {
  final m = ScaffoldMessenger.maybeOf(c);
  m?.hideCurrentSnackBar();
  m?.showSnackBar(
    SnackBar(
      content: Text(s, style: ts(13, P.bg, true)),
      backgroundColor: P.tx,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: r(14)),
      duration: const Duration(seconds: 2),
    ),
  );
}

Future<void> copy(BuildContext c, String s, [String msg = 'Copied']) async {
  await Clipboard.setData(ClipboardData(text: s));
  HapticFeedback.lightImpact();
  if (c.mounted) toast(c, msg);
}

Future<String?> askText(BuildContext c, String title, {String initial = '', String hint = '', bool number = false}) {
  final ctl = TextEditingController(text: initial);
  return sheetOf<String>(
    c,
    (x) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        t(title, 20, null, true),
        const SizedBox(height: 14),
        TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: number ? TextInputType.number : TextInputType.text,
          style: ts(),
          decoration: InputDecoration(
            filled: true,
            fillColor: P.s2,
            hintText: hint,
            hintStyle: ts(14, P.t2),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            border: OutlineInputBorder(borderRadius: r(14), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(child: btn('Cancel', Ic.close, () => Navigator.pop(x), g: true)),
            const SizedBox(width: 10),
            Expanded(child: btn('Save', Ic.ok, () => Navigator.pop(x, ctl.text.trim()))),
          ],
        ),
      ],
    ),
  );
}

Future<bool> confirm(BuildContext c, String msg, {String ok = 'Delete'}) async {
  final v = await sheetOf<bool>(
    c,
    (x) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        t(msg, 15),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(child: btn('Cancel', Ic.close, () => Navigator.pop(x, false), g: true)),
            const SizedBox(width: 10),
            Expanded(child: btn(ok, Ic.ok, () => Navigator.pop(x, true))),
          ],
        ),
      ],
    ),
  );
  return v ?? false;
}

// ---------- Switch / Stepper ----------
class Tog extends StatelessWidget {
  final bool v;
  final ValueChanged<bool> onChanged;
  const Tog(this.v, this.onChanged, {super.key});

  @override
  Widget build(BuildContext c) => PressScale(
        onTap: () {
          HapticFeedback.selectionClick();
          onChanged(!v);
        },
        haptic: false,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          width: 48,
          height: 28,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: v ? P.tx : P.s2, borderRadius: r(99)),
          alignment: v ? Alignment.centerRight : Alignment.centerLeft,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: v ? P.bg : P.t2,
              borderRadius: r(8),
            ),
          ),
        ),
      );
}

Widget stepper(String value, VoidCallback minus, VoidCallback plus) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ResponseIconBtn(icon: Ic.minus, onTap: minus, size: 34, iconSize: 16, radius: 10, bg: P.s2, fg: P.tx),
      SizedBox(
        width: 58,
        child: Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 150),
            child: t(value, 14, P.tx, true),
          ),
        ),
      ),
      ResponseIconBtn(icon: Ic.add, onTap: plus, size: 34, iconSize: 16, radius: 10, bg: P.s2, fg: P.tx),
    ],
  );
}

// ---------- Charts (Clean Line & Animated Ring, Zero Dots) ----------
class Line extends CustomPainter {
  final List<double> d;
  final bool grid;
  Line(this.d, this.grid);

  @override
  void paint(Canvas c, Size s) {
    final mn = d.reduce(min), mx = d.reduce(max), rg = mx - mn == 0 ? 1.0 : mx - mn;
    double y(double v) => s.height - 6 - (v - mn) / rg * (s.height - 14);
    final dx = (s.width - 4) / (d.length - 1);
    if (grid) {
      for (var i = 0; i < 4; i++) {
        c.drawLine(
          Offset(0, s.height * i / 3 - (i == 3 ? 1 : 0)),
          Offset(s.width, s.height * i / 3 - (i == 3 ? 1 : 0)),
          Paint()
            ..color = P.sep
            ..strokeWidth = 1,
        );
      }
    }
    final p = Path()..moveTo(0, y(d[0]));
    for (var i = 1; i < d.length; i++) {
      final cx = ((i - 1) * dx + i * dx) / 2;
      p.cubicTo(cx, y(d[i - 1]), cx, y(d[i]), i * dx, y(d[i]));
    }
    final a = Path.from(p)
      ..lineTo((d.length - 1) * dx, s.height)
      ..lineTo(0, s.height)
      ..close();
    c.drawPath(a, Paint()..color = P.tx.withAlpha(22));
    c.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = P.tx,
    );
  }

  @override
  bool shouldRepaint(covariant Line old) => true;
}

class Ring extends CustomPainter {
  final double v, w, inset;
  Ring(this.v, {this.w = 9, this.inset = 6});

  @override
  void paint(Canvas c, Size s) {
    final rc = Rect.fromLTWH(inset, inset, s.width - inset * 2, s.height - inset * 2);
    c.drawArc(
      rc,
      0,
      2 * pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..color = P.s2,
    );
    c.drawArc(
      rc,
      -pi / 2,
      2 * pi * v.clamp(0.0, 1.0),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round
        ..color = P.tx,
    );
  }

  @override
  bool shouldRepaint(covariant Ring old) => old.v != v || old.w != w;
}

class SmoothRing extends StatelessWidget {
  final double value, size, strokeWidth, inset;
  const SmoothRing(this.value, {super.key, this.size = 72, this.strokeWidth = 8, this.inset = 5});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: Ring(v, w: strokeWidth, inset: inset)),
      ),
    );
  }
}

/// Pads short series with their first value (or zeros) so the painter always has 2+ points.
Widget chart(List<double> d, {double h = 90, bool grid = true, int n = 30}) {
  final v = d.length > n ? d.sublist(d.length - n) : List<double>.of(d);
  while (v.length < 2) {
    v.insert(0, v.isEmpty ? 0.0 : v.first);
  }
  return SizedBox(height: h, width: double.infinity, child: CustomPaint(painter: Line(v, grid)));
}

String ago(int ms) {
  if (ms <= 0) return 'never';
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inSeconds < 60) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  return '${d.inDays}d ago';
}
