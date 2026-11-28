import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../core/core.dart';
import 'kit.dart';

class Api extends StatefulWidget {
  const Api({super.key});
  @override
  State<Api> createState() => _ApiState();
}

class _ApiState extends State<Api> {
  String _selectedPreset = '/health';
  final _promptC = TextEditingController(text: 'Reply with: API ready.');
  bool _testing = false;
  int? _testStatus;
  int? _testLatencyMs;
  String? _testBody;
  String? _testError;
  bool _showCurl = false;

  @override
  void dispose() {
    _promptC.dispose();
    super.dispose();
  }

  String _curl() {
    final model = core.loaded?.id ?? core.defaultModel?.id ?? 'model-id';
    final key = core.prefs.requireKey ? core.primaryKey.secret : 'any';
    return 'curl ${core.baseUrl}/chat/completions \\\n  -H "Authorization: Bearer $key" \\\n  -H "Content-Type: application/json" \\\n  -d \'{"model":"$model","messages":[{"role":"user","content":"Hello"}]}\'';
  }

  String _connection() =>
      'SuperMobia OpenAI API\nBase URL: ${core.baseUrl}\nAPI key: ${core.prefs.requireKey ? core.primaryKey.secret : '(optional)'}\nModel: ${core.loaded?.id ?? core.defaultModel?.id ?? '-'}';

  Future<void> _runTest() async {
    if (_testing) return;
    setState(() {
      _testing = true;
      _testStatus = null;
      _testLatencyMs = null;
      _testBody = null;
      _testError = null;
    });

    if (!core.serverOn) {
      await core.startServer();
      if (!core.serverOn) {
        if (mounted) {
          setState(() {
            _testing = false;
            _testError = 'Could not start server on port ${core.prefs.port}.';
          });
        }
        return;
      }
    }

    final sw = Stopwatch()..start();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final uri = Uri.parse('http://127.0.0.1:${core.prefs.port}$_selectedPreset');
      final isPost = _selectedPreset == '/v1/chat/completions';
      final req = isPost ? await client.postUrl(uri) : await client.getUrl(uri);
      if (core.prefs.requireKey) {
        req.headers.set('Authorization', 'Bearer ${core.primaryKey.secret}');
      }
      if (isPost) {
        req.headers.contentType = ContentType.json;
        final model = core.loaded?.id ?? core.defaultModel?.id ?? 'default';
        final msg = _promptC.text.trim().isEmpty ? 'Reply with: API ready.' : _promptC.text.trim();
        req.write(jsonEncode({
          'model': model,
          'max_tokens': 48,
          'temperature': 0.2,
          'messages': [
            {'role': 'user', 'content': msg},
          ],
        }));
      }
      final res = await req.close().timeout(const Duration(seconds: 45));
      final raw = await res.transform(utf8.decoder).join();
      sw.stop();

      String pretty = raw;
      try {
        final decoded = jsonDecode(raw);
        pretty = const JsonEncoder.withIndent('  ').convert(decoded);
      } catch (_) {}

      if (mounted) {
        setState(() {
          _testing = false;
          _testStatus = res.statusCode;
          _testLatencyMs = sw.elapsedMilliseconds;
          _testBody = pretty;
        });
      }
    } catch (e) {
      sw.stop();
      if (mounted) {
        setState(() {
          _testing = false;
          _testLatencyMs = sw.elapsedMilliseconds;
          _testError = '$e';
        });
      }
    } finally {
      client.close(force: true);
    }
  }

  void _share(BuildContext c) => sheet(
        c,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            t('Share API', 20, null, true),
            const SizedBox(height: 4),
            t(
              core.serverOn ? 'Scan or share with devices on your Wi-Fi.' : 'Start the server on Home to accept connections.',
              12.5,
              P.t2,
            ),
            const SizedBox(height: 18),
            Center(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: r(16)),
                child: QrImageView(data: core.baseUrl, size: 176, backgroundColor: Colors.white),
              ),
            ),
            const SizedBox(height: 8),
            Center(child: t('QR encodes base URL only', 11, P.t2)),
            const SizedBox(height: 16),
            btn('Share URL & key', Ic.share, () => Share.share(_connection())),
            const SizedBox(height: 10),
            btn('Copy URL', Ic.copy, () => copy(c, core.baseUrl), g: true, flashLabel: 'URL copied'),
          ],
        ),
      );

  Future<void> _newKey(BuildContext c) async {
    final n = await askText(c, 'Key name', hint: 'e.g. Work laptop');
    if (n != null) core.addKey(n);
  }

  Widget _apiTestCard(BuildContext c) {
    final ok = _testStatus != null && _testStatus! >= 200 && _testStatus! < 300;
    return box(
      p: EdgeInsets.all(Resp.cardPad(c)),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: P.s2, borderRadius: r(12)),
                alignment: Alignment.center,
                child: AppIcon(Ic.terminal, size: 19, color: P.tx),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    t('Live API test', 15, P.tx, true, 1),
                    t('Verify real responses in one tap', 12, P.t2, false, 1),
                  ],
                ),
              ),
              if (_testStatus != null)
                statusPill('$_testStatus', active: ok, icon: ok ? Ic.okCircle : Ic.warn),
            ],
          ),
          const SizedBox(height: 14),
          chips([
            for (final ep in const ['/health', '/v1/models', '/v1/hardware', '/v1/chat/completions'])
              chip(ep.replaceFirst('/v1', ''), _selectedPreset == ep, f: () => setState(() => _selectedPreset = ep)),
          ]),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: _selectedPreset == '/v1/chat/completions'
                ? Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: field(_promptC, 'Test prompt'),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: 12),
          btn(
            _testing
                ? 'Testing endpoint…'
                : (core.serverOn ? 'Run API test' : 'Start server & test'),
            Ic.play,
            _testing ? null : _runTest,
            busy: _testing,
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: _testing
                ? const Padding(
                    padding: EdgeInsets.only(top: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBox(width: 120, height: 12, radius: 6),
                        SizedBox(height: 8),
                        SkeletonBox(width: double.infinity, height: 12, radius: 6),
                        SizedBox(height: 8),
                        SkeletonBox(width: 210, height: 12, radius: 6),
                      ],
                    ),
                  )
                : (_testBody != null || _testError != null)
                    ? Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: P.s2, borderRadius: r(14)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  statusPill(
                                    _testError != null ? 'Failed' : (ok ? 'Passed' : 'HTTP $_testStatus'),
                                    active: ok,
                                    icon: ok ? Ic.okCircle : Ic.warn,
                                  ),
                                  const SizedBox(width: 8),
                                  if (_testLatencyMs != null) tag('${_testLatencyMs} ms'),
                                  const Spacer(),
                                  if (_testBody != null)
                                    ResponseIconBtn(
                                      icon: Ic.copy,
                                      onTap: () => copy(c, _testBody!, 'Response copied'),
                                      size: 32,
                                      iconSize: 15,
                                      radius: 9,
                                      bg: P.s1,
                                      fg: P.tx,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxHeight: 200),
                                child: SingleChildScrollView(
                                  child: SelectableText(
                                    _testError ?? _testBody ?? '',
                                    style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, height: 1.5, color: P.tx),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext c) => ListenableBuilder(
        listenable: core,
        builder: (_, __) {
          if (core.initializing) {
            return const SkeletonDashboard(title: 'Loading API access…');
          }
          final on = core.serverOn;
          final cp = Resp.cardPad(c);
          final wide = Resp.isLarge(c);

          final accessCard = box(
            p: EdgeInsets.all(cp),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                t('Base URL', 12, P.t2),
                const SizedBox(height: 8),
                url(core.baseUrl, f: () => copy(c, core.baseUrl)),
                sep(),
                Row(
                  children: [
                    t('Primary key', 12, P.t2),
                    const SizedBox(width: 8),
                    tag(core.prefs.requireKey ? 'Required' : 'Optional', icon: Ic.shield),
                  ],
                ),
                const SizedBox(height: 8),
                url(core.primaryKey.masked, f: () => copy(c, core.primaryKey.secret, 'Key copied')),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: btn('Share QR', Ic.qr, () => _share(c), g: true)),
                    const SizedBox(width: 10),
                    Expanded(child: btn('Copy cURL', Ic.copy, () => copy(c, _curl(), 'cURL copied'), g: true, flashLabel: 'Copied')),
                  ],
                ),
              ],
            ),
          );

          final testCard = _apiTestCard(c);

          return ListView(
            padding: Resp.pagePad(c),
            children: [
              if (wide)
                FadeRise(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: accessCard),
                      const SizedBox(width: 12),
                      Expanded(child: testCard),
                    ],
                  ),
                )
              else ...[
                FadeRise(child: accessCard),
                FadeRise(delayMs: 40, child: testCard),
              ],
              FadeRise(
                delayMs: 80,
                child: box(
                  p: EdgeInsets.all(cp),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [t('Requests / hour', 14, P.tx, true), const Spacer(), tag('24h')]),
                      const SizedBox(height: 14),
                      chart(core.hourSeries(), h: 112, n: 24),
                    ],
                  ),
                ),
              ),
              lbl('Endpoints'),
              lst([
                for (final e in const [
                  ['POST', '/v1/chat/completions'],
                  ['POST', '/v1/completions'],
                  ['POST', '/v1/embeddings'],
                  ['GET', '/v1/models'],
                  ['GET', '/v1/hardware'],
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      children: [
                        tag(e[0], k: true),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            e[1],
                            style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: P.tx),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        statusPill(on ? 'Live' : 'Idle', active: on, icon: on ? Ic.okCircle : Ic.pause),
                      ],
                    ),
                  ),
              ]),
              PressScale(
                onTap: () => setState(() => _showCurl = !_showCurl),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
                  child: Row(
                    children: [
                      Expanded(child: t('cURL snippet & web console', 13, P.t2, true)),
                      AppIcon(_showCurl ? Ic.up : Ic.down, size: 16, color: P.t2),
                    ],
                  ),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: _showCurl
                    ? Column(
                        children: [
                          PressScale(
                            onTap: () => copy(c, _curl(), 'cURL copied'),
                            child: box(
                              p: EdgeInsets.all(cp),
                              Text(_curl(), style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, height: 1.6, color: P.t2)),
                            ),
                          ),
                          box(
                            p: EdgeInsets.all(cp),
                            t('Browser admin: http://${core.host}:${core.prefs.port}/', 12.5, P.t2),
                          ),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
              lbl('API keys'),
              lst([
                for (final k in core.keys)
                  item(
                    Ic.key,
                    k.name,
                    'Used ${ago(k.lastUsed)}',
                    ResponseIconBtn(
                      icon: Ic.trash,
                      onTap: core.keys.length <= 1
                          ? () => toast(c, 'Keep at least one key.')
                          : () async {
                              if (await confirm(c, 'Delete key "${k.name}"? Clients using it will disconnect.')) {
                                core.deleteKey(k);
                              }
                            },
                      size: 38,
                      iconSize: 18,
                      radius: 11,
                      bg: P.s2,
                      fg: P.t2,
                    ),
                    f: () => copy(c, k.secret, 'Key copied'),
                  ),
              ]),
              btn('Create new key', Ic.add, () => _newKey(c), g: true),
            ],
          );
        },
      );
}
