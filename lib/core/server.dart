import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'core.dart';
import 'engine.dart';
import 'models.dart';
import 'prefs.dart';

class ApiError implements Exception {
  final int status;
  final String message, type;
  final String? code;
  ApiError(this.status, this.message, {this.type = 'invalid_request_error', this.code});
  @override
  String toString() => message;
}

class _Ctx {
  String model = '';
  int pt = 0, ct = 0;
  String error = '';
  String key = '';
  bool started = false;
}

class ApiServer {
  ApiServer(this.core);
  final Core core;
  HttpServer? _s;

  Future<void> start(int port, {required bool lan}) async {
    final s = await HttpServer.bind(lan ? InternetAddress.anyIPv4 : InternetAddress.loopbackIPv4, port, shared: true);
    s.idleTimeout = const Duration(seconds: 120);
    s.listen(_handle, onError: (_) {});
    _s = s;
  }

  Future<void> stop() async {
    final s = _s;
    _s = null;
    await s?.close(force: true);
  }

  // ------------------------------------------------------------------ plumbing
  Future<void> _handle(HttpRequest req) async {
    final sw = Stopwatch()..start();
    final x = _Ctx();
    final res = req.response;
    var path = req.uri.path;
    if (path.length > 1 && path.endsWith('/')) path = path.substring(0, path.length - 1);
    const bare = ['/chat/completions', '/completions', '/embeddings', '/models', '/hardware'];
    if (bare.contains(path) || path.startsWith('/models/')) path = '/v1$path';
    try {
      if (core.prefs.cors) {
        res.headers.set('Access-Control-Allow-Origin', '*');
        res.headers.set('Access-Control-Allow-Headers', 'authorization, content-type, x-api-key, openai-organization, openai-beta');
        res.headers.set('Access-Control-Allow-Methods', 'GET, POST, PUT, DELETE, OPTIONS');
      }
      if (req.method == 'OPTIONS') {
        res.statusCode = 204;
      } else {
        await _route(req, path, x);
      }
    } on ApiError catch (e) {
      x.error = e.message;
      if (!x.started) {
        res.statusCode = e.status;
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode({
          'error': {'message': e.message, 'type': e.type, 'param': null, 'code': e.code}
        }));
      }
    } on EngineError catch (e) {
      x.error = e.message;
      if (!x.started) {
        final status = e.code == 'context_length_exceeded' ? 400 : (e.code == 'model_not_loaded' ? 503 : 500);
        res.statusCode = status;
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode({
          'error': {'message': e.message, 'type': status == 400 ? 'invalid_request_error' : 'server_error', 'param': null, 'code': e.code}
        }));
      }
    } catch (e) {
      x.error = '$e';
      if (!x.started) {
        res.statusCode = 500;
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode({
          'error': {'message': 'Internal error: $e', 'type': 'server_error', 'param': null, 'code': null}
        }));
      }
    } finally {
      final status = res.statusCode;
      try {
        await res.close();
      } catch (_) {}
      final ip = req.connectionInfo?.remoteAddress.address ?? '?';
      core.record(LogEntry(
        ts: DateTime.now().millisecondsSinceEpoch,
        method: req.method,
        path: path,
        status: status,
        ms: sw.elapsedMilliseconds,
        client: ip,
        key: x.key,
        model: x.model,
        promptTokens: x.pt,
        completionTokens: x.ct,
        error: x.error,
      ));
    }
  }

  ApiKey? _auth(HttpRequest req, _Ctx x, {bool force = false}) {
    final h = req.headers.value('authorization');
    String? tok;
    if (h != null && h.toLowerCase().startsWith('bearer ')) tok = h.substring(7).trim();
    tok ??= req.headers.value('x-api-key');
    ApiKey? k;
    if (tok != null) {
      for (final e in core.keys) {
        if (e.secret == tok) k = e;
      }
    }
    if (k == null && (force || core.prefs.requireKey)) {
      throw ApiError(401, 'Incorrect API key provided. Create or copy a key in the SuperMobia app (API tab).', code: 'invalid_api_key');
    }
    if (k != null) {
      core.touchKey(k);
      x.key = k.name;
    }
    return k;
  }

  Future<Map<String, dynamic>> _body(HttpRequest req) async {
    final b = BytesBuilder();
    await for (final c in req) {
      b.add(c);
      if (b.length > 32 * 1024 * 1024) throw ApiError(413, 'Request body too large.');
    }
    if (b.isEmpty) throw ApiError(400, 'Request body is empty.');
    try {
      final j = jsonDecode(utf8.decode(b.takeBytes()));
      if (j is! Map) throw const FormatException('not an object');
      return j.cast<String, dynamic>();
    } catch (_) {
      throw ApiError(400, 'Request body is not valid JSON.');
    }
  }

  Future<void> _json(HttpRequest req, Object body, [int status = 200]) async {
    req.response.statusCode = status;
    req.response.headers.contentType = ContentType.json;
    req.response.write(jsonEncode(body));
  }

  // ------------------------------------------------------------------ routes
  Future<void> _route(HttpRequest req, String path, _Ctx x) async {
    final m = req.method;
    if (path == '/' && m == 'GET') {
      req.response.headers.contentType = ContentType.html;
      req.response.write(_adminHtml);
      return;
    }
    if (path == '/health' && m == 'GET') {
      return _json(req, {
        'status': 'ok',
        'model': core.loaded?.id,
        'hardware_status': core.hwProfile?.aiCapability.overallStatus.label ?? 'Detecting',
      });
    }
    if (path == '/v1/hardware' && m == 'GET') {
      _auth(req, x);
      final prof = core.hwProfile ?? await core.detectHardware();
      return _json(req, prof.toJson());
    }
    if (path == '/v1/models' && m == 'GET') {
      _auth(req, x);
      return _json(req, {'object': 'list', 'data': core.models.map(_modelJson).toList()});
    }
    if (path.startsWith('/v1/models/') && m == 'GET') {
      _auth(req, x);
      final id = Uri.decodeComponent(path.substring('/v1/models/'.length));
      final mi = core.models.where((e) => e.id == id || e.file == id).firstOrNull;
      if (mi == null) throw ApiError(404, "The model '$id' does not exist.", code: 'model_not_found');
      return _json(req, _modelJson(mi));
    }
    if (path == '/v1/chat/completions' && m == 'POST') {
      _auth(req, x);
      return _completion(req, x, chat: true);
    }
    if (path == '/v1/completions' && m == 'POST') {
      _auth(req, x);
      return _completion(req, x, chat: false);
    }
    if (path == '/v1/embeddings' && m == 'POST') {
      _auth(req, x);
      return _embeddings(req, x);
    }
    if (path.startsWith('/admin/')) {
      _auth(req, x, force: true);
      return _admin(req, path, x);
    }
    throw ApiError(404, 'Unknown route: $m $path', code: 'not_found');
  }

  Map<String, dynamic> _modelJson(ModelInfo m) {
    final check = core.evaluateModelLoad(m);
    return {
      'id': m.id,
      'object': 'model',
      'created': m.modified.millisecondsSinceEpoch ~/ 1000,
      'owned_by': 'supermobia',
      'file': m.file,
      'size': m.bytes,
      'quantization': m.quant,
      'context_length': m.ctx,
      'loaded': core.loaded?.file == m.file,
      if (check != null) 'hardware_compatibility': check.status.label,
      if (check != null) 'estimated_ram_bytes': check.requiredBytes,
    };
  }

  // ------------------------------------------------------------------ completions
  static String _rid(String p) {
    const c = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final r = Random();
    return '$p-${List.generate(24, (_) => c[r.nextInt(c.length)]).join()}';
  }

  static String _text(dynamic content) {
    if (content == null) return '';
    if (content is String) return content;
    if (content is List) {
      return content
          .map((p) => p is Map ? ((p['type'] == null || p['type'] == 'text') ? (p['text'] ?? '').toString() : '') : p.toString())
          .join('\n');
    }
    return content.toString();
  }

  Future<void> _completion(HttpRequest req, _Ctx x, {required bool chat}) async {
    final b = await _body(req);
    final stream = b['stream'] == true;
    final includeUsage = (b['stream_options'] is Map) && (b['stream_options'] as Map)['include_usage'] == true;
    if ((b['n'] ?? 1) != 1) throw ApiError(400, 'Only n=1 is supported on-device.', code: 'unsupported_parameter');

    final stops = <String>[];
    final sv = b['stop'];
    if (sv is String) stops.add(sv);
    if (sv is List) stops.addAll(sv.map((e) => e.toString()));

    double d(String k, double def) => (b[k] is num) ? (b[k] as num).toDouble() : def;
    int i(String k, int def) => (b[k] is num) ? (b[k] as num).toInt() : def;
    final temp = d('temperature', 0.7).clamp(0.0, 2.0).toDouble();
    final topP = d('top_p', 1.0).clamp(0.0, 1.0).toDouble();
    final topK = i('top_k', 40);
    final maxTok = b['max_completion_tokens'] is num ? i('max_completion_tokens', 0) : i('max_tokens', 0);
    final seed = b['seed'] is num ? i('seed', 0xFFFFFFFF) : Random().nextInt(0x7FFFFFFF);
    final repeat = d('repeat_penalty', 1.0);
    final freq = d('frequency_penalty', 0.0);
    final pres = d('presence_penalty', 0.0);

    final mi = await core.ensureModel(b['model']?.toString());
    x.model = mi.id;

    late Stream<GenEvent> events;
    if (chat) {
      final raw = b['messages'];
      if (raw is! List || raw.isEmpty) throw ApiError(400, "'messages' is required and must be a non-empty array.");
      final msgs = <Map<String, String>>[];
      for (final e in raw) {
        if (e is! Map) continue;
        var role = (e['role'] ?? 'user').toString();
        if (role == 'developer') role = 'system';
        if (role == 'tool' || role == 'function') role = 'user';
        if (role != 'system' && role != 'user' && role != 'assistant') role = 'user';
        final text = _text(e['content']);
        if (text.isEmpty && role != 'assistant') continue;
        msgs.add({'role': role, 'content': text});
      }
      if (msgs.isEmpty) throw ApiError(400, 'No usable message content.');
      events = core.chatStream(msgs,
          temp: temp, topP: topP, topK: topK, maxTokens: maxTok, repeat: repeat, freq: freq, pres: pres, seed: seed, stop: stops);
    } else {
      var p = b['prompt'];
      if (p is List) p = p.isEmpty ? '' : p.first;
      if (p is! String || p.isEmpty) throw ApiError(400, "'prompt' is required.");
      events = core.generate(GenParams(
          prompt: p,
          addSpecial: true,
          maxTokens: maxTok,
          temp: temp,
          topP: topP,
          topK: topK,
          repeat: repeat,
          freq: freq,
          pres: pres,
          seed: seed,
          stop: stops));
    }

    final id = _rid(chat ? 'chatcmpl' : 'cmpl');
    final created = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final res = req.response;

    if (!stream) {
      final sb = StringBuffer();
      GenDone? done;
      await for (final e in events) {
        if (e is GenText) sb.write(e.text);
        if (e is GenDone) done = e;
      }
      x.pt = done?.promptTokens ?? 0;
      x.ct = done?.completionTokens ?? 0;
      final fin = (done?.finish == 'length') ? 'length' : 'stop';
      final usage = {'prompt_tokens': x.pt, 'completion_tokens': x.ct, 'total_tokens': x.pt + x.ct};
      if (chat) {
        return _json(req, {
          'id': id,
          'object': 'chat.completion',
          'created': created,
          'model': mi.id,
          'choices': [
            {
              'index': 0,
              'message': {'role': 'assistant', 'content': sb.toString()},
              'finish_reason': fin,
            }
          ],
          'usage': usage,
        });
      }
      return _json(req, {
        'id': id,
        'object': 'text_completion',
        'created': created,
        'model': mi.id,
        'choices': [
          {'index': 0, 'text': sb.toString(), 'finish_reason': fin, 'logprobs': null}
        ],
        'usage': usage,
      });
    }

    // ---- streaming (SSE)
    res.statusCode = 200;
    res.headers.contentType = ContentType('text', 'event-stream', charset: 'utf-8');
    res.headers.set('Cache-Control', 'no-cache');
    res.headers.set('Connection', 'keep-alive');
    res.headers.set('X-Accel-Buffering', 'no');
    res.bufferOutput = false;
    x.started = true;

    var gone = false;
    res.done.then((_) => gone = true, onError: (_) => gone = true);

    Map<String, dynamic> chunk(Map<String, dynamic> choice, [Map<String, dynamic>? usage]) => {
          'id': id,
          'object': chat ? 'chat.completion.chunk' : 'text_completion',
          'created': created,
          'model': mi.id,
          'choices': [choice],
          if (usage != null) 'usage': usage,
        };

    Future<void> send(Object o) async {
      res.write('data: ${o is String ? o : jsonEncode(o)}\n\n');
      await res.flush();
    }

    try {
      if (chat) await send(chunk({'index': 0, 'delta': {'role': 'assistant', 'content': ''}, 'finish_reason': null}));
      GenDone? done;
      await for (final e in events) {
        if (gone) break;
        if (e is GenText) {
          await send(chat
              ? chunk({'index': 0, 'delta': {'content': e.text}, 'finish_reason': null})
              : chunk({'index': 0, 'text': e.text, 'finish_reason': null}));
        } else if (e is GenDone) {
          done = e;
        }
      }
      if (!gone) {
        x.pt = done?.promptTokens ?? 0;
        x.ct = done?.completionTokens ?? 0;
        final fin = (done?.finish == 'length') ? 'length' : 'stop';
        await send(chat
            ? chunk({'index': 0, 'delta': <String, dynamic>{}, 'finish_reason': fin})
            : chunk({'index': 0, 'text': '', 'finish_reason': fin}));
        if (includeUsage) {
          await send({
            'id': id,
            'object': chat ? 'chat.completion.chunk' : 'text_completion',
            'created': created,
            'model': mi.id,
            'choices': <dynamic>[],
            'usage': {'prompt_tokens': x.pt, 'completion_tokens': x.ct, 'total_tokens': x.pt + x.ct},
          });
        }
        await send('[DONE]');
      }
    } on ApiError catch (e) {
      x.error = e.message;
      if (!gone) await send({'error': {'message': e.message, 'type': e.type, 'code': e.code}});
    } on EngineError catch (e) {
      x.error = e.message;
      if (!gone) await send({'error': {'message': e.message, 'type': 'server_error', 'code': e.code}});
    } on SocketException {
      // client went away
    }
  }

  // ------------------------------------------------------------------ embeddings
  Future<void> _embeddings(HttpRequest req, _Ctx x) async {
    final b = await _body(req);
    final inp = b['input'];
    final texts = <String>[];
    if (inp is String) {
      texts.add(inp);
    } else if (inp is List) {
      for (final e in inp) {
        if (e is String) {
          texts.add(e);
        } else {
          throw ApiError(400, 'Token-array inputs are not supported; send strings.');
        }
      }
    }
    if (texts.isEmpty) throw ApiError(400, "'input' is required.");
    final mi = await core.ensureModel(b['model']?.toString());
    x.model = mi.id;
    final r = await core.engine.embed(texts);
    x.pt = r.tokens;
    final b64 = b['encoding_format'] == 'base64';
    return _json(req, {
      'object': 'list',
      'data': [
        for (var i = 0; i < r.vectors.length; i++)
          {
            'object': 'embedding',
            'index': i,
            'embedding': b64 ? base64Encode(r.vectors[i].buffer.asUint8List()) : r.vectors[i].toList(),
          }
      ],
      'model': mi.id,
      'usage': {'prompt_tokens': r.tokens, 'total_tokens': r.tokens},
    });
  }

  // ------------------------------------------------------------------ admin (always needs a key)
  Future<void> _admin(HttpRequest req, String path, _Ctx x) async {
    final m = req.method;
    if (path == '/admin/status' && m == 'GET') {
      return _json(req, {
        'server': 'running',
        'model': core.loaded?.id,
        'loading': core.loading,
        'tokens_per_second': core.tokps,
        'requests_total': core.totalRequests,
        'models': core.models.length,
        'hardware': core.hwProfile?.toJson(),
      });
    }
    if (path == '/admin/hardware' && m == 'GET') {
      final prof = core.hwProfile ?? await core.detectHardware();
      return _json(req, prof.toJson());
    }
    if (path == '/admin/models' && m == 'GET') {
      return _json(req, {'data': core.models.map(_modelJson).toList()});
    }
    if (path == '/admin/models' && (m == 'PUT' || m == 'POST')) {
      final raw = req.uri.queryParameters['name'] ?? '';
      final name = ModelStore.safeFileName(raw.split('/').last);
      if (!name.toLowerCase().endsWith('.gguf')) throw ApiError(400, "Pass ?name=<file>.gguf");
      final dest = File('${core.store.dir.path}/$name');
      final part = File('${dest.path}.part');
      final sink = part.openWrite();
      try {
        await sink.addStream(req);
      } finally {
        await sink.close();
      }
      if (!await isGguf(part)) {
        await part.delete();
        throw ApiError(400, 'Uploaded data is not a valid GGUF file.');
      }
      if (dest.existsSync()) await dest.delete();
      await part.rename(dest.path);
      await core.refreshModels();
      final mi = core.models.where((e) => e.file == name).firstOrNull;
      return _json(req, {'ok': true, 'id': mi?.id, 'bytes': mi?.bytes});
    }
    if (path == '/admin/models/load' && m == 'POST') {
      final b = await _body(req);
      final id = (b['model'] ?? '').toString();
      final mi = core.models.where((e) => e.id == id || e.file == id).firstOrNull;
      if (mi == null) throw ApiError(404, "The model '$id' does not exist.", code: 'model_not_found');
      x.model = mi.id;
      try {
        await core.loadModel(mi);
      } catch (e) {
        throw ApiError(500, 'Failed to load: $e');
      }
      return _json(req, {'ok': true, 'loaded': mi.id});
    }
    if (path == '/admin/models/unload' && m == 'POST') {
      await core.unloadModel();
      return _json(req, {'ok': true});
    }
    if (path.startsWith('/admin/models/') && m == 'DELETE') {
      final id = Uri.decodeComponent(path.substring('/admin/models/'.length));
      final mi = core.models.where((e) => e.id == id || e.file == id).firstOrNull;
      if (mi == null) throw ApiError(404, "The model '$id' does not exist.", code: 'model_not_found');
      await core.deleteModel(mi);
      return _json(req, {'ok': true});
    }
    throw ApiError(404, 'Unknown admin route: $m $path', code: 'not_found');
  }
}

const _adminHtml = r'''<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>SuperMobia</title><style>
body{font:15px system-ui;background:#0b0b0c;color:#f2f2f2;max-width:640px;margin:0 auto;padding:20px}
h1{font-weight:300}.c{background:#151516;border-radius:16px;padding:16px;margin:12px 0}
input,button{font:inherit;border-radius:10px;border:0;padding:10px;background:#1f1f21;color:#f2f2f2}
button{background:#f2f2f2;color:#0b0b0c;cursor:pointer;margin:2px}small{color:#8c8c91}
.m{display:flex;justify-content:space-between;align-items:center;padding:8px 0;border-bottom:1px solid #252527}
progress{width:100%}</style></head><body>
<h1>SuperMobia</h1><div class="c"><small>API key</small><br><input id="k" size="40" placeholder="sk-supermobia-..."> <button onclick="save()">Save</button></div>
<div class="c"><b>Models</b><div id="ms"><small>Enter your key to list models.</small></div></div>
<div class="c"><b>Upload a .gguf model</b><br><br><input type="file" id="f" accept=".gguf"> <button onclick="up()">Upload</button><br><progress id="p" value="0" max="1" hidden></progress><div id="s"></div></div>
<script>
const k=document.getElementById('k');k.value=localStorage.k||'';
const H=()=>({Authorization:'Bearer '+k.value});
function save(){localStorage.k=k.value;list()}
async function list(){const r=await fetch('/admin/models',{headers:H()});const ms=document.getElementById('ms');
if(!r.ok){ms.textContent='Error '+r.status;return}const j=await r.json();
ms.innerHTML=j.data.map(m=>`<div class="m"><span>${m.id}<br><small>${(m.size/1e9).toFixed(2)} GB · ${m.quantization}${m.loaded?' · loaded':''}</small></span><span><button onclick="load('${m.id}')">Load</button><button onclick="del('${m.id}')">Delete</button></span></div>`).join('')||'<small>No models</small>'}
async function load(id){document.getElementById('s').textContent='Loading '+id+'…';
const r=await fetch('/admin/models/load',{method:'POST',headers:{...H(),'Content-Type':'application/json'},body:JSON.stringify({model:id})});
document.getElementById('s').textContent=r.ok?'Loaded '+id:'Failed: '+await r.text();list()}
async function del(id){if(!confirm('Delete '+id+'?'))return;await fetch('/admin/models/'+encodeURIComponent(id),{method:'DELETE',headers:H()});list()}
function up(){const f=document.getElementById('f').files[0];if(!f)return;const x=new XMLHttpRequest();const p=document.getElementById('p');p.hidden=false;
x.open('PUT','/admin/models?name='+encodeURIComponent(f.name));x.setRequestHeader('Authorization','Bearer '+k.value);
x.upload.onprogress=e=>{p.value=e.loaded;p.max=e.total};
x.onload=()=>{document.getElementById('s').textContent=x.status==200?'Uploaded':'Failed: '+x.responseText;list()};x.send(f)}
if(k.value)list();
</script></body></html>''';
