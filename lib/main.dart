import 'package:flutter/material.dart';

import 'core/core.dart';
import 'ui/api_page.dart';
import 'ui/chat_page.dart';
import 'ui/hardware_page.dart';
import 'ui/home_page.dart';
import 'ui/kit.dart';
import 'ui/logs_page.dart';
import 'ui/models_page.dart';
import 'ui/onboarding_page.dart';
import 'ui/settings_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await core.init();
  theme.value = pals.containsKey(core.prefs.theme) ? core.prefs.theme : 'Carbon';
  theme.addListener(() => core.prefs.theme = theme.value);
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext c) => ValueListenableBuilder<String>(
        valueListenable: theme,
        builder: (_, __, ___) => MaterialApp(
          title: 'SuperMobia',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme(
              brightness: P.bg.computeLuminance() < .5 ? Brightness.dark : Brightness.light,
              primary: P.tx,
              onPrimary: P.bg,
              secondary: P.tx,
              onSecondary: P.bg,
              error: P.tx,
              onError: P.bg,
              surface: P.s1,
              onSurface: P.tx,
            ),
            scaffoldBackgroundColor: P.bg,
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            textSelectionTheme: TextSelectionThemeData(
              cursorColor: P.tx,
              selectionColor: P.tx.withAlpha(60),
              selectionHandleColor: P.tx,
            ),
          ),
          home: const Shell(),
        ),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  void _r() => setState(() {});

  @override
  void initState() {
    super.initState();
    theme.addListener(_r);
    core.tab.addListener(_r);
    core.addListener(_r);
  }

  @override
  void dispose() {
    theme.removeListener(_r);
    core.tab.removeListener(_r);
    core.removeListener(_r);
    super.dispose();
  }

  static const names = [
    'SuperMobia',
    'Models',
    'Playground',
    'API Access',
    'Request Logs',
    'Settings',
    'Device & AI',
  ];

  static const List<String> _navIcons = [Ic.home, Ic.models, Ic.chat, Ic.key];
  static const List<String> _navLabels = ['Home', 'Models', 'Chat', 'API'];
  static const List<int> _navTabs = [0, 1, 2, 3];

  @override
  Widget build(BuildContext c) {
    final onboarded = core.prefs.onboarded;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.985, end: 1.0).animate(anim),
          child: child,
        ),
      ),
      child: onboarded
          ? _buildWorkspace(c)
          : OnboardingPage(
              key: const ValueKey('onboarding'),
              onFinished: () => setState(() {}),
            ),
    );
  }

  Widget _buildWorkspace(BuildContext c) {
    final i = core.tab.value.clamp(0, 6);
    final wide = Resp.isWide(c);
    final compact = Resp.isCompact(c);
    final hPad = Resp.hPad(c);
    final busy = core.loading || core.serverBusy || core.hardwareDetecting || core.benchmarkRunning;

    Widget navItem(int idx) {
      final targetTab = _navTabs[idx];
      final selected = i == targetTab;
      return PressScale(
        onTap: () => core.tab.value = targetTab,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: wide ? 8 : 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                padding: EdgeInsets.symmetric(horizontal: wide ? 18 : 16, vertical: 6),
                decoration: BoxDecoration(
                  color: selected ? P.s2 : Colors.transparent,
                  borderRadius: r(99),
                ),
                child: AppIcon(
                  _navIcons[idx],
                  size: 21,
                  color: selected ? P.tx : P.t2,
                ),
              ),
              const SizedBox(height: 4),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                style: ts(11, selected ? P.tx : P.t2, selected),
                child: Text(_navLabels[idx], maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
      );
    }

    final header = Padding(
      padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 10),
      child: Row(
        children: [
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (cur, prev) => Stack(
                alignment: Alignment.centerLeft,
                children: [...prev, if (cur != null) cur],
              ),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(begin: const Offset(0, 0.14), end: Offset.zero).animate(anim),
                  child: child,
                ),
              ),
              child: i == 0
                  ? Align(
                      key: const ValueKey('brand-wordmark'),
                      alignment: Alignment.centerLeft,
                      child: SuperMobiaWordmark(height: compact ? 20 : 23),
                    )
                  : Align(
                      key: ValueKey('title-$i'),
                      alignment: Alignment.centerLeft,
                      child: t(names[i], compact ? 20 : 22, null, true, 1),
                    ),
            ),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: busy
                ? const Padding(
                    key: ValueKey('busy-spin'),
                    padding: EdgeInsets.only(right: 8),
                    child: SlowSpinner(size: 18),
                  )
                : const SizedBox.shrink(key: ValueKey('idle-spin')),
          ),
          ResponseIconBtn(
            icon: Ic.hw,
            onTap: () => core.tab.value = 6,
            active: i == 6,
            size: compact ? 36 : 40,
            iconSize: compact ? 18 : 20,
          ),
          const SizedBox(width: 6),
          ResponseIconBtn(
            icon: Ic.logs,
            onTap: () => core.tab.value = 4,
            active: i == 4,
            size: compact ? 36 : 40,
            iconSize: compact ? 18 : 20,
          ),
          const SizedBox(width: 6),
          ResponseIconBtn(
            icon: Ic.set,
            onTap: () => core.tab.value = 5,
            active: i == 5,
            size: compact ? 36 : 40,
            iconSize: compact ? 18 : 20,
          ),
        ],
      ),
    );

    // IndexedStack keeps every page alive while _FadeTab animates active tab transitions smoothly.
    final pages = [
      const Home(),
      const Models(),
      const Chat(),
      const Api(),
      const Logs(),
      const Settings(),
      const HardwarePage(),
    ];

    final stack = IndexedStack(
      index: i,
      children: [
        for (var k = 0; k < pages.length; k++)
          _FadeTab(
            active: i == k,
            child: pages[k],
          ),
      ],
    );

    final content = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: Resp.contentMaxWidth(c)),
        child: Column(children: [header, Expanded(child: stack)]),
      ),
    );

    return Scaffold(
      key: const ValueKey('workspace'),
      backgroundColor: P.bg,
      body: SafeArea(
        bottom: false,
        child: wide
            ? Row(
                children: [
                  Container(
                    width: 88,
                    color: P.s1,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Column(
                      children: [
                        PressScale(
                          onTap: () => core.tab.value = 0,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            child: SuperMobiaWordmark(height: 14),
                          ),
                        ),
                        const Spacer(),
                        for (var k = 0; k < _navTabs.length; k++) navItem(k),
                        const Spacer(),
                      ],
                    ),
                  ),
                  Expanded(child: content),
                ],
              )
            : Column(
                children: [
                  Expanded(child: content),
                  Container(
                    decoration: BoxDecoration(
                      color: P.s1,
                      border: Border(top: BorderSide(color: P.sep, width: 0.7)),
                    ),
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                    child: SafeArea(
                      top: false,
                      child: Row(
                        children: [
                          for (var k = 0; k < _navTabs.length; k++) Expanded(child: navItem(k)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _FadeTab extends StatelessWidget {
  final bool active;
  final Widget child;
  const _FadeTab({required this.active, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: active ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: AnimatedSlide(
        offset: active ? Offset.zero : const Offset(0, 0.015),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        child: child,
      ),
    );
  }
}
