import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:superapi_llama/superapi_llama.dart';

class EngineError implements Exception {
  final String message, code;
  final int status;
  EngineError(this.message, {this.code = 'engine_error', this.status = 500});
  @override
  String toString() => message;
}

class GenParams {
  final String prompt;
  final bool addSpecial;
  final int maxTokens, topK, seed;
  final double temp, topP, repeat, freq, pres;
  final List<String> stop;
  const GenParams({
    required this.prompt,
    this.addSpecial = false,
    this.maxTokens = 0,
    this.temp = 0.7,
    this.topP = 0.95,
    this.topK = 40,
    this.repeat = 1.0,
    this.freq = 0.0,
    this.pres = 0.0,
    this.seed = 0xFFFFFFFF,
    this.stop = const [],
  });
  Map<String, dynamic> toMap() => {
        'prompt': prompt,
        'addSpecial': addSpecial,
        'maxTokens': maxTokens,
        'temp': temp,
        'topP': topP,
        'topK': topK,
        'repeat': repeat,
        'freq': freq,
        'pres': pres,
        'seed': seed,
        'stop': stop,
      };
}

sealed class GenEvent {}

class GenText extends GenEvent {
  final String text;
  GenText(this.text);
}

class GenDone extends GenEvent {
  final String finish; // stop | length | cancelled
  final int promptTokens, completionTokens;
  final double tokPerSec, promptMs;
  GenDone(this.finish, this.promptTokens, this.completionTokens, this.tokPerSec, this.promptMs);
}

// ---------------------------------------------------------------------------------------------
// Main-isolate client
// ---------------------------------------------------------------------------------------------
class EngineClient {
  Isolate? _iso;
  SendPort? _tx;
  final _rx = ReceivePort();
  int _next = 1;
  final _h = <int, void Function(Map<String, dynamic>)>{};
  Completer<void>? _starting;

  int nCtx = 0, nEmbd = 0, nCtxTrain = 0;

  Future<void> start() async {
    if (_tx != null) return;
    if (_starting != null) return _starting!.future;
    final c = _starting = Completer<void>();
    try {
      final ready = Completer<SendPort>();
      _rx.listen((m) {
        if (m is SendPort) {
          ready.complete(m);
          return;
        }
        final msg = (m as Map).cast<String, dynamic>();
        _h[msg['id'] as int]?.call(msg);
      });
      _iso = await Isolate.spawn<SendPort>(_workerMain, _rx.sendPort);
      _tx = await ready.future;
      c.complete();
    } catch (e) {
      c.completeError(e);
      rethrow;
    } finally {
      _starting = null;
    }
  }

  Future<Map<String, dynamic>> _call(Map<String, dynamic> m) async {
    await start();
    final id = _next++;
    final c = Completer<Map<String, dynamic>>();
    _h[id] = (r) {
      final t = r['t'];
      if (t == 'ok') {
        _h.remove(id);
        c.complete(r);
      } else if (t == 'err') {
        _h.remove(id);
        c.completeError(EngineError(r['msg'] as String, code: (r['code'] as String?) ?? 'engine_error'));
      }
    };
    _tx!.send({...m, 'id': id});
    return c.future;
  }

  Future<void> load(String path, {required int nCtx, required int threads}) async {
    final r = await _call({'op': 'load', 'path': path, 'nCtx': nCtx, 'threads': threads});
    this.nCtx = r['nCtx'] as int;
    nEmbd = r['nEmbd'] as int;
    nCtxTrain = r['nCtxTrain'] as int;
  }

  Future<void> unload() => _call({'op': 'unload'});

  /// Model-native chat template, or null when llama.cpp does not support it.
  Future<String?> template(List<Map<String, String>> messages) async {
    final r = await _call({'op': 'template', 'messages': messages});
    return r['prompt'] as String?;
  }

  Future<({List<Float32List> vectors, int tokens})> embed(List<String> texts) async {
    final r = await _call({'op': 'embed', 'texts': texts});
    return (vectors: (r['vectors'] as List).cast<Float32List>(), tokens: r['tokens'] as int);
  }

  Stream<GenEvent> generate(GenParams p) {
    late StreamController<GenEvent> c;
    int? id;
    c = StreamController<GenEvent>(
      onListen: () async {
        try {
          await start();
        } catch (e) {
          c.addError(EngineError('$e'));
          await c.close();
          return;
        }
        final myId = id = _next++;
        _h[myId] = (m) {
          switch (m['t']) {
            case 'tok':
              c.add(GenText(m['s'] as String));
            case 'done':
              _h.remove(myId);
              c.add(GenDone(m['finish'] as String, m['pt'] as int, m['ct'] as int, (m['tps'] as num).toDouble(), (m['ppMs'] as num).toDouble()));
              c.close();
            case 'err':
              _h.remove(myId);
              c.addError(EngineError(m['msg'] as String, code: (m['code'] as String?) ?? 'engine_error'));
              c.close();
          }
        };
        _tx!.send({...p.toMap(), 'op': 'gen', 'id': myId});
      },
      onCancel: () {
        final i = id;
        if (i != null && _h.containsKey(i)) {
          _h.remove(i);
          _tx?.send({'op': 'cancel', 'id': i});
        }
      },
    );
    return c.stream;
  }
}

// ---------------------------------------------------------------------------------------------
// Worker isolate (owns the native model; runs requests one at a time)
// ---------------------------------------------------------------------------------------------
void _workerMain(SendPort toMain) {
  final rx = ReceivePort();
  toMain.send(rx.sendPort);
  final w = _Worker(toMain);
  rx.listen((m) {
    final msg = (m as Map).cast<String, dynamic>();
    if (msg['op'] == 'cancel') {
      w.cancelled.add(msg['id'] as int);
      return;
    }
    w.enqueue(msg);
  });
}

class _Collect implements Sink<String> {
  String s = '';
  @override
  void add(String data) => s += data;
  @override
  void close() {}
  String take() {
    final r = s;
    s = '';
    return r;
  }
}

class _Worker {
  _Worker(this.out);
  final SendPort out;
  final cancelled = <int>{};
  LlamaModel? model;
  Future<void> _chain = Future.value();

  void enqueue(Map<String, dynamic> m) => _chain = _chain.then((_) => _handle(m));

  void _send(Map<String, dynamic> m) => out.send(m);

  Future<void> _handle(Map<String, dynamic> m) async {
    final id = m['id'] as int;
    try {
      switch (m['op']) {
        case 'load':
          {
            model?.dispose();
            model = null;
            final mdl = LlamaModel.load(m['path'] as String, nCtx: m['nCtx'] as int, threads: m['threads'] as int);
            model = mdl;
            _send({'id': id, 't': 'ok', 'nCtx': mdl.nCtx, 'nEmbd': mdl.nEmbd, 'nCtxTrain': mdl.nCtxTrain});
          }
        case 'unload':
          model?.dispose();
          model = null;
          _send({'id': id, 't': 'ok'});
        case 'template':
          {
            final mdl = _need();
            final msgs = (m['messages'] as List).map((e) => (e as Map).cast<String, String>()).toList();
            _send({'id': id, 't': 'ok', 'prompt': mdl.applyTemplate(msgs)});
          }
        case 'embed':
          {
            final mdl = _need();
            final vecs = <Float32List>[];
            var tokens = 0;
            for (final t in (m['texts'] as List).cast<String>()) {
              final r = mdl.embed(t);
              vecs.add(r.vec);
              tokens += r.tokens;
              await Future<void>.delayed(Duration.zero);
            }
            _send({'id': id, 't': 'ok', 'vectors': vecs, 'tokens': tokens});
          }
        case 'gen':
          await _gen(id, m);
      }
    } catch (e) {
      var code = 'engine_error';
      var msg = '$e';
      if (e is LlamaException && e.code == -10) {
        code = 'context_length_exceeded';
        msg = "This model's maximum context length is ${model?.nCtx} tokens, but the request needs ${e.promptTokens} tokens "
            'for the prompt alone. Shorten the input or raise the context length in Models.';
      } else if (e is EngineError) {
        code = e.code;
        msg = e.message;
      }
      _send({'id': id, 't': 'err', 'msg': msg, 'code': code});
    }
  }

  LlamaModel _need() {
    final m = model;
    if (m == null) throw EngineError('No model is loaded.', code: 'model_not_loaded', status: 503);
    return m;
  }

  Future<void> _gen(int id, Map<String, dynamic> m) async {
    if (cancelled.remove(id)) {
      _send({'id': id, 't': 'done', 'finish': 'cancelled', 'pt': 0, 'ct': 0, 'tps': 0.0, 'ppMs': 0.0});
      return;
    }
    final mdl = _need();
    final stop = (m['stop'] as List).cast<String>().where((s) => s.isNotEmpty).toList();
    final sw = Stopwatch()..start();
    final pt = mdl.begin(
      m['prompt'] as String,
      addSpecial: m['addSpecial'] as bool,
      maxTokens: m['maxTokens'] as int,
      temp: (m['temp'] as num).toDouble(),
      topP: (m['topP'] as num).toDouble(),
      topK: m['topK'] as int,
      repeat: (m['repeat'] as num).toDouble(),
      freq: (m['freq'] as num).toDouble(),
      pres: (m['pres'] as num).toDouble(),
      seed: m['seed'] as int,
    );
    final ppMs = sw.elapsedMicroseconds / 1000.0;
    final gen = Stopwatch()..start();

    final sink = _Collect();
    final dec = const Utf8Decoder(allowMalformed: true).startChunkedConversion(sink);
    var pending = '';
    var n = 0;
    var finish = 'length';
    var stoppedByString = false;

    void emit(String s) {
      if (s.isNotEmpty) _send({'id': id, 't': 'tok', 's': s});
    }

    while (true) {
      if (cancelled.remove(id)) {
        finish = 'cancelled';
        break;
      }
      final code = mdl.next();
      if (code == -1) {
        finish = 'stop';
        break;
      }
      if (code == -2) {
        finish = 'length';
        break;
      }
      if (code < 0) throw EngineError('Generation failed inside the engine.');
      n++;
      dec.add(mdl.pieceBytes(code));
      final piece = sink.take();
      if (piece.isNotEmpty) {
        pending += piece;
        if (stop.isEmpty) {
          emit(pending);
          pending = '';
        } else {
          var cut = -1;
          for (final s in stop) {
            final i = pending.indexOf(s);
            if (i >= 0 && (cut < 0 || i < cut)) cut = i;
          }
          if (cut >= 0) {
            emit(pending.substring(0, cut));
            pending = '';
            finish = 'stop';
            stoppedByString = true;
            break;
          }
          var keep = 0;
          for (final s in stop) {
            for (var k = math.min(s.length - 1, pending.length); k > 0; k--) {
              if (pending.endsWith(s.substring(0, k))) {
                if (k > keep) keep = k;
                break;
              }
            }
          }
          emit(pending.substring(0, pending.length - keep));
          pending = pending.substring(pending.length - keep);
        }
      }
      // yield to the event loop so cancel / new messages are seen between tokens
      await Future<void>.delayed(Duration.zero);
    }
    if (!stoppedByString && finish != 'cancelled') {
      dec.close();
      pending += sink.take();
      emit(pending);
    }
    final secs = gen.elapsedMicroseconds / 1e6;
    _send({'id': id, 't': 'done', 'finish': finish, 'pt': pt, 'ct': n, 'tps': secs > 0 ? n / secs : 0.0, 'ppMs': ppMs});
  }
}
