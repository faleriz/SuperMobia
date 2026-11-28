import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

class LlamaException implements Exception {
  final String message;
  final int code;
  final int? promptTokens;
  LlamaException(this.message, [this.code = 0, this.promptTokens]);
  @override
  String toString() => message;
}

typedef _LoadN = Pointer<Void> Function(Pointer<Utf8>, Int32, Int32, Int32, Pointer<Utf8>, Int32);
typedef _LoadD = Pointer<Void> Function(Pointer<Utf8>, int, int, int, Pointer<Utf8>, int);
typedef _FreeN = Void Function(Pointer<Void>);
typedef _FreeD = void Function(Pointer<Void>);
typedef _IntN = Int32 Function(Pointer<Void>);
typedef _IntD = int Function(Pointer<Void>);
typedef _TplN = Int32 Function(Pointer<Void>, Pointer<Pointer<Utf8>>, Pointer<Pointer<Utf8>>, Int32, Pointer<Utf8>, Int32);
typedef _TplD = int Function(Pointer<Void>, Pointer<Pointer<Utf8>>, Pointer<Pointer<Utf8>>, int, Pointer<Utf8>, int);
typedef _BeginN = Int32 Function(Pointer<Void>, Pointer<Utf8>, Int32, Int32, Float, Float, Int32, Float, Float, Float, Uint32, Pointer<Int32>);
typedef _BeginD = int Function(Pointer<Void>, Pointer<Utf8>, int, int, double, double, int, double, double, double, int, Pointer<Int32>);
typedef _NextN = Int32 Function(Pointer<Void>, Pointer<Uint8>, Int32);
typedef _NextD = int Function(Pointer<Void>, Pointer<Uint8>, int);
typedef _EmbedN = Int32 Function(Pointer<Void>, Pointer<Utf8>, Pointer<Float>, Int32, Pointer<Int32>);
typedef _EmbedD = int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Float>, int, Pointer<Int32>);
typedef _HwProbeN = Int32 Function(Pointer<Utf8>, Int32);
typedef _HwProbeD = int Function(Pointer<Utf8>, int);
typedef _BenchCpuN = Int32 Function(Int32, Int32, Pointer<Double>);
typedef _BenchCpuD = int Function(int, int, Pointer<Double>);

class _Native {
  _Native(DynamicLibrary l)
      : load = l.lookupFunction<_LoadN, _LoadD>('sa_load'),
        free = l.lookupFunction<_FreeN, _FreeD>('sa_free'),
        nCtx = l.lookupFunction<_IntN, _IntD>('sa_n_ctx'),
        nCtxTrain = l.lookupFunction<_IntN, _IntD>('sa_n_ctx_train'),
        nEmbd = l.lookupFunction<_IntN, _IntD>('sa_n_embd'),
        applyTemplate = l.lookupFunction<_TplN, _TplD>('sa_apply_template'),
        begin = l.lookupFunction<_BeginN, _BeginD>('sa_begin'),
        next = l.lookupFunction<_NextN, _NextD>('sa_next'),
        embed = l.lookupFunction<_EmbedN, _EmbedD>('sa_embed'),
        hwProbe = l.lookupFunction<_HwProbeN, _HwProbeD>('sa_hw_probe'),
        benchCpu = l.lookupFunction<_BenchCpuN, _BenchCpuD>('sa_bench_cpu');
  final _LoadD load;
  final _FreeD free;
  final _IntD nCtx, nCtxTrain, nEmbd;
  final _TplD applyTemplate;
  final _BeginD begin;
  final _NextD next;
  final _EmbedD embed;
  final _HwProbeD hwProbe;
  final _BenchCpuD benchCpu;

  static _Native? _i;
  static _Native get i => _i ??= _Native(DynamicLibrary.open('libsuperapi_llama.so'));
}

/// Native C++ hardware probe and micro-benchmark bindings.
class LlamaNativeHardware {
  /// Queries NDK NNAPI devices, auxv hwcap bits, and Vulkan/OpenCL libraries via C++.
  static Map<String, dynamic>? probe() {
    try {
      final n = _Native.i;
      const cap = 8192;
      final buf = calloc<Uint8>(cap);
      try {
        final len = n.hwProbe(buf.cast<Utf8>(), cap);
        if (len <= 0 || len >= cap) return null;
        final jsonStr = buf.cast<Utf8>().toDartString(length: len);
        return (jsonDecode(jsonStr) as Map).cast<String, dynamic>();
      } finally {
        calloc.free(buf);
      }
    } catch (_) {
      return null;
    }
  }

  /// Runs real native multi-threaded CPU INT8/FP32 and memory bandwidth benchmark.
  static ({double int8Gops, double fp32Gflops, double memBandwidthGbps, double elapsedMs})? benchmarkCpu({
    int threads = 4,
    int durationMs = 400,
  }) {
    try {
      final n = _Native.i;
      final out = calloc<Double>(4);
      try {
        final rc = n.benchCpu(threads, durationMs, out);
        if (rc != 0) return null;
        return (
          int8Gops: out[0],
          fp32Gflops: out[1],
          memBandwidthGbps: out[2],
          elapsedMs: out[3],
        );
      } finally {
        calloc.free(out);
      }
    } catch (_) {
      return null;
    }
  }
}

/// One loaded GGUF model. Not thread-safe: use it from a single isolate.
class LlamaModel {
  LlamaModel._(this._h, this.nCtx, this.nCtxTrain, this.nEmbd) : _buf = calloc<Uint8>(512);

  final Pointer<Void> _h;
  final Pointer<Uint8> _buf;
  final int nCtx, nCtxTrain, nEmbd;
  bool _disposed = false;

  static LlamaModel load(String path, {int nCtx = 4096, int threads = 4}) {
    final n = _Native.i;
    final p = path.toNativeUtf8();
    final err = calloc<Uint8>(512);
    try {
      final h = n.load(p, nCtx, threads, 0, err.cast<Utf8>(), 512);
      if (h.address == 0) throw LlamaException(err.cast<Utf8>().toDartString());
      return LlamaModel._(h, n.nCtx(h), n.nCtxTrain(h), n.nEmbd(h));
    } finally {
      calloc.free(p);
      calloc.free(err);
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _Native.i.free(_h);
    calloc.free(_buf);
  }

  /// Formats chat messages with the model's own template. null = unsupported template.
  String? applyTemplate(List<Map<String, String>> messages) {
    final n = messages.length;
    final roles = calloc<Pointer<Utf8>>(n);
    final contents = calloc<Pointer<Utf8>>(n);
    var total = 0;
    for (var i = 0; i < n; i++) {
      roles[i] = messages[i]['role']!.toNativeUtf8();
      contents[i] = messages[i]['content']!.toNativeUtf8();
      total += messages[i]['content']!.length * 3 + 64;
    }
    var size = total + 4096;
    var out = calloc<Uint8>(size);
    try {
      var r = _Native.i.applyTemplate(_h, roles, contents, n, out.cast<Utf8>(), size);
      if (r > size) {
        calloc.free(out);
        size = r + 1;
        out = calloc<Uint8>(size);
        r = _Native.i.applyTemplate(_h, roles, contents, n, out.cast<Utf8>(), size);
      }
      if (r < 0) return null;
      return out.cast<Utf8>().toDartString(length: r);
    } finally {
      for (var i = 0; i < n; i++) {
        calloc.free(roles[i]);
        calloc.free(contents[i]);
      }
      calloc.free(roles);
      calloc.free(contents);
      calloc.free(out);
    }
  }

  /// Evaluates the prompt and prepares sampling. Returns the prompt token count.
  int begin(
    String prompt, {
    bool addSpecial = false,
    int maxTokens = 0,
    double temp = 0.7,
    double topP = 0.95,
    int topK = 40,
    double repeat = 1.0,
    double freq = 0.0,
    double pres = 0.0,
    int seed = 0xFFFFFFFF,
  }) {
    final p = prompt.toNativeUtf8();
    final np = calloc<Int32>();
    try {
      final r = _Native.i.begin(_h, p, addSpecial ? 1 : 0, maxTokens, temp, topP, topK, repeat, freq, pres, seed & 0xFFFFFFFF, np);
      if (r != 0) {
        throw LlamaException(
          r == -10 ? 'context_length_exceeded' : (r == -12 ? 'Empty prompt' : 'Prompt evaluation failed ($r)'),
          r,
          np.value,
        );
      }
      return np.value;
    } finally {
      calloc.free(p);
      calloc.free(np);
    }
  }

  /// >= 0 bytes available via [pieceBytes]; -1 end-of-generation; -2 limit reached; -3 error.
  int next() => _Native.i.next(_h, _buf, 512);

  Uint8List pieceBytes(int n) => Uint8List.fromList(_buf.asTypedList(n));

  ({Float32List vec, int tokens}) embed(String text) {
    final p = text.toNativeUtf8();
    final out = calloc<Float>(nEmbd);
    final nt = calloc<Int32>();
    try {
      final r = _Native.i.embed(_h, p, out, nEmbd, nt);
      if (r != 0) throw LlamaException(r == -21 ? 'Empty input' : 'Embedding failed ($r)', r);
      return (vec: Float32List.fromList(out.asTypedList(nEmbd)), tokens: nt.value);
    } finally {
      calloc.free(p);
      calloc.free(out);
      calloc.free(nt);
    }
  }
}
