import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/core.dart';
import '../core/engine.dart';
import 'kit.dart';

class _Msg {
  final String role;
  String text;
  _Msg(this.role, this.text);
}

class Chat extends StatefulWidget {
  const Chat({super.key});
  @override
  State<Chat> createState() => _ChatState();
}

class _ChatState extends State<Chat> {
  final msgs = <_Msg>[];
  final input = TextEditingController();
  final scroll = ScrollController();
  StreamSubscription<GenEvent>? sub;
  bool busy = false;
  String status = '';
  double temp = 0.7;
  int maxTok = 0;
  String system = '';

  static const _starters = [
    'Summarize local LLMs in 3 bullets',
    'Write a clean Python binary search',
    'Draft a crisp product pitch',
    'Explain quantization simply',
  ];

  @override
  void dispose() {
    sub?.cancel();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) {
          scroll.animateTo(
            scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
          );
        }
      });

  Future<void> _send([String? preset]) async {
    final text = (preset ?? input.text).trim();
    if (text.isEmpty || busy) return;
    setState(() {
      busy = true;
      status = core.loaded == null ? 'Loading model…' : 'Preparing…';
    });
    try {
      await core.ensureModel(null);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          status = '';
        });
        toast(context, '$e');
      }
      return;
    }
    if (preset == null) input.clear();
    final reply = _Msg('assistant', '');
    setState(() {
      msgs.add(_Msg('user', text));
      msgs.add(reply);
      status = 'Thinking…';
    });
    _down();
    final hist = <Map<String, String>>[
      if (system.trim().isNotEmpty) {'role': 'system', 'content': system.trim()},
      for (final m in msgs.take(msgs.length - 1)) {'role': m.role, 'content': m.text},
    ];
    sub = core.chatStream(hist, temp: temp, maxTokens: maxTok).listen(
      (e) {
        if (!mounted) return;
        if (e is GenText) {
          setState(() {
            reply.text += e.text;
            status = '';
          });
          _down();
        } else if (e is GenDone) {
          setState(() {
            busy = false;
            status = e.finish == 'cancelled' ? 'Stopped' : '${e.completionTokens} tokens · ${e.tokPerSec.toStringAsFixed(1)} tok/s';
            if (reply.text.isEmpty) reply.text = '(no output)';
          });
        }
      },
      onError: (Object e) {
        if (!mounted) return;
        setState(() {
          busy = false;
          status = '';
          if (reply.text.isEmpty) reply.text = 'Error: $e';
        });
      },
      cancelOnError: true,
    );
  }

  void _stop() {
    sub?.cancel();
    sub = null;
    setState(() {
      busy = false;
      status = 'Stopped';
    });
  }

  void _settings(BuildContext c) {
    final sys = TextEditingController(text: system);
    sheet(
      c,
      StatefulBuilder(
        builder: (c, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            t('Chat parameters', 20, null, true),
            sep(),
            Row(children: [t('Temperature'), const Spacer(), tag(temp.toStringAsFixed(2), k: true)]),
            Slider(
              value: temp,
              min: 0,
              max: 1.5,
              activeColor: P.tx,
              inactiveColor: P.s2,
              onChanged: (v) {
                setModal(() => temp = v);
                setState(() {});
              },
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(child: t('Max reply tokens')),
                stepper(
                  maxTok == 0 ? 'auto' : '$maxTok',
                  () {
                    setModal(() => maxTok = cl(maxTok - 128, 0, 8192));
                    setState(() {});
                  },
                  () {
                    setModal(() => maxTok = cl(maxTok + 128, 0, 8192));
                    setState(() {});
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            t('System prompt', 12, P.t2),
            const SizedBox(height: 8),
            field(sys, 'You are a helpful assistant.', lines: 4),
            const SizedBox(height: 14),
            btn('Apply', Ic.ok, () {
              setState(() => system = sys.text);
              Navigator.pop(c);
            }),
          ],
        ),
      ),
    );
  }

  Widget _bub(BuildContext c, _Msg m, bool isLast) {
    final u = m.role == 'user';
    final maxW = min(560.0, Resp.width(c) * 0.84);
    final generating = !u && m.text.isEmpty && busy;
    return FadeRise(
      child: Align(
        alignment: u ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(maxWidth: maxW),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: u ? P.tx : P.s1,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(20),
              topRight: const Radius.circular(20),
              bottomLeft: Radius.circular(u ? 20 : 6),
              bottomRight: Radius.circular(u ? 6 : 20),
            ),
          ),
          child: generating
              ? const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SlowSpinner(size: 16, label: 'Thinking…'),
                    SizedBox(height: 10),
                    SkeletonBox(width: 180, height: 11, radius: 5),
                    SizedBox(height: 6),
                    SkeletonBox(width: 120, height: 11, radius: 5),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(m.text, style: ts(14, u ? P.bg : P.tx)),
                    if (!u && (!busy || !isLast) && m.text.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      PressScale(
                        onTap: () => copy(c, m.text, 'Reply copied'),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppIcon(Ic.copy, size: 13, color: P.t2),
                            const SizedBox(width: 5),
                            t('Copy', 11, P.t2),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }

  Widget _emptyState(BuildContext c) {
    final noModel = core.models.isEmpty;
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(color: P.s1, borderRadius: r(16)),
                alignment: Alignment.center,
                child: AppIcon(noModel ? Ic.models : Ic.chat, size: 24, color: P.tx),
              ),
              const SizedBox(height: 14),
              t(noModel ? 'No model installed yet' : 'Private local chat', 18, P.tx, true),
              const SizedBox(height: 4),
              t(
                noModel ? 'Pick a device-matched model to start.' : 'Runs on this phone with zero cloud calls.',
                13,
                P.t2,
              ),
              const SizedBox(height: 18),
              if (noModel)
                SizedBox(
                  width: 210,
                  child: btn('Browse models', Ic.models, () => core.tab.value = 1),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final s in _starters)
                      PressScale(
                        onTap: () => _send(s),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                          decoration: BoxDecoration(color: P.s1, borderRadius: r(99)),
                          child: t(s, 12.5, P.tx),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) => ListenableBuilder(
        listenable: core,
        builder: (_, __) {
          final hp = Resp.hPad(c);
          return Padding(
            padding: EdgeInsets.fromLTRB(hp, 4, hp, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            tag(core.loaded?.id ?? (core.loading ? 'Loading…' : 'No model'), k: core.loaded != null),
                            const SizedBox(width: 6),
                            tag('temp ${temp.toStringAsFixed(1)}'),
                            const SizedBox(width: 6),
                            tag('ctx ${core.loaded?.ctx ?? '—'}'),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ResponseIconBtn(icon: Ic.sliders, onTap: () => _settings(c), size: 38, iconSize: 18, radius: 11, bg: P.s1, fg: P.t2),
                    const SizedBox(width: 6),
                    ResponseIconBtn(
                      icon: Ic.trash,
                      onTap: busy || msgs.isEmpty ? null : () => setState(msgs.clear),
                      size: 38,
                      iconSize: 18,
                      radius: 11,
                      bg: P.s1,
                      fg: P.t2,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: msgs.isEmpty
                      ? _emptyState(c)
                      : ListView.builder(
                          controller: scroll,
                          itemCount: msgs.length,
                          itemBuilder: (_, idx) => _bub(c, msgs[idx], idx == msgs.length - 1),
                        ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  child: status.isEmpty
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: busy ? SlowSpinner(size: 15, label: status) : t(status, 12, P.t2),
                          ),
                        ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: input,
                        minLines: 1,
                        maxLines: 5,
                        onSubmitted: (_) => _send(),
                        style: ts(),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: P.s1,
                          hintText: 'Message your local model',
                          hintStyle: ts(14, P.t2),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          border: OutlineInputBorder(borderRadius: r(18), borderSide: BorderSide.none),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ResponseIconBtn(
                      icon: busy ? Ic.stop : Ic.send,
                      onTap: busy ? (sub != null ? _stop : null) : () => _send(),
                      size: 50,
                      iconSize: 21,
                      radius: 17,
                      bg: P.tx,
                      fg: P.bg,
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
}
