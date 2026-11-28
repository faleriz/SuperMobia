import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:superapi_llama/superapi_llama.dart';

import '../engine.dart';
import '../models.dart';
import 'android_system_detector.dart';
import 'hardware_models.dart';
import 'memory_detector.dart';

/// Module: HardwareBenchmark
/// Measures real hardware performance:
/// - CPU INT8 dot-product (GOPS) & FP32 FMA (GFLOPS) performance
/// - Memory availability & sequential read/write memory bandwidth (GB/s)
/// - Model loading time (ms) when a GGUF model is installed
/// - Token generation speed (tokens/second) & TTFT latency (ms)
/// - Thermal throttling during sustained inference
/// Clearly distinguishes measured benchmark results from estimated capabilities.
class HardwareBenchmark {
  final MemoryDetector _memoryDetector = MemoryDetector();
  final AndroidSystemDetector _systemDetector = AndroidSystemDetector();

  bool running = false;
  String stage = '';
  double progress = 0.0;

  Future<BenchmarkResult> run({
    required int threads,
    required EngineClient engine,
    ModelInfo? loadedModel,
    ModelInfo? candidateModel,
    required Future<void> Function(ModelInfo) loadModelFn,
    void Function(String stage, double progress)? onProgress,
  }) async {
    if (running) throw StateError('A benchmark is already running.');
    running = true;

    void report(String s, double p) {
      stage = s;
      progress = p.clamp(0.0, 1.0);
      onProgress?.call(stage, progress);
    }

    try {
      report('Sampling baseline thermal & memory sensors…', 0.08);
      final initSys = await _systemDetector.detect();
      final initMem = await _memoryDetector.detect();

      // Phase 1: Real Native / Isolate CPU & Memory Bandwidth Benchmark (Pass 1)
      report('Measuring multi-core CPU INT8/FP32 & RAM bandwidth (Pass 1)…', 0.22);
      final pass1 = await _runComputePass(threads, 500);

      // Phase 2: Sustained Compute Pass (Pass 2) to measure thermal stability
      report('Running sustained compute load (Pass 2)…', 0.48);
      final pass2 = await _runComputePass(threads, 650);

      final avgInt8Gops = (pass1.int8Gops + pass2.int8Gops) / 2.0;
      final avgFp32Gflops = (pass1.fp32Gflops + pass2.fp32Gflops) / 2.0;
      final avgMemGbps = math.max(pass1.memBandwidthGbps, pass2.memBandwidthGbps);

      double? modelLoadMs;
      double? ttftMs;
      double? tokPerSec;
      double? perTokenMs;
      String? testedModelId;
      bool includedModel = false;
      double speedRetentionPct = pass1.int8Gops > 0
          ? ((pass2.int8Gops / pass1.int8Gops) * 100.0).clamp(40.0, 100.0)
          : 100.0;

      final targetModel = loadedModel ?? candidateModel;
      if (targetModel != null) {
        testedModelId = targetModel.id;
        // Measure real model loading time if not yet loaded
        if (loadedModel == null || loadedModel.file != targetModel.file) {
          report('Measuring real model load time for ${targetModel.id}…', 0.62);
          final swLoad = Stopwatch()..start();
          try {
            await loadModelFn(targetModel);
            swLoad.stop();
            modelLoadMs = swLoad.elapsedMicroseconds / 1000.0;
          } catch (_) {
            swLoad.stop();
          }
        }

        // Measure real token generation speed, TTFT latency, and sustained pass
        try {
          report('Measuring real prompt evaluation & token generation speed…', 0.78);
          const benchPrompt =
              '<|im_start|>user\nExplain in two concise sentences how quantized matrix multiplication accelerates neural network inference on ARM processors.<|im_end|>\n<|im_start|>assistant\n';
          GenDone? done1;
          await for (final ev in engine.generate(const GenParams(
            prompt: benchPrompt,
            maxTokens: 32,
            temp: 0.1,
            topK: 10,
            seed: 42,
          ))) {
            if (ev is GenDone) done1 = ev;
          }

          if (done1 != null && done1.completionTokens > 0) {
            includedModel = true;
            ttftMs = done1.promptMs;
            tokPerSec = done1.tokPerSec;
            perTokenMs = done1.tokPerSec > 0 ? (1000.0 / done1.tokPerSec) : null;

            // Second sustained generation pass to measure real inference thermal retention
            report('Measuring sustained inference stability…', 0.90);
            GenDone? done2;
            await for (final ev in engine.generate(const GenParams(
              prompt: benchPrompt,
              maxTokens: 32,
              temp: 0.1,
              topK: 10,
              seed: 43,
            ))) {
              if (ev is GenDone) done2 = ev;
            }
            if (done2 != null && done2.tokPerSec > 0 && done1.tokPerSec > 0) {
              tokPerSec = (done1.tokPerSec + done2.tokPerSec) / 2.0;
              perTokenMs = 1000.0 / tokPerSec;
              speedRetentionPct = ((done2.tokPerSec / done1.tokPerSec) * 100.0).clamp(35.0, 100.0);
            }
          }
        } catch (_) {}
      }

      report('Sampling post-load thermal & memory sensors…', 0.96);
      final postSys = await _systemDetector.detect();
      final postMem = await _memoryDetector.detect();

      final peakTemp = math.max(initSys.batteryTempC, postSys.batteryTempC);
      final tempDelta = peakTemp - initSys.batteryTempC;
      final throttled = postSys.thermalStatusCode >= 2 ||
          tempDelta >= 2.5 ||
          speedRetentionPct < 86.0;

      final notes = <String>[
        'Measured on $threads threads (${avgInt8Gops.toStringAsFixed(1)} GOPS INT8 · ${avgFp32Gflops.toStringAsFixed(1)} GFLOPS FP32 · ${avgMemGbps.toStringAsFixed(1)} GB/s RAM bandwidth).',
        if (includedModel && testedModelId != null)
          'Live GGUF inference measured on "$testedModelId": ${tokPerSec?.toStringAsFixed(1)} tok/s (${perTokenMs?.toStringAsFixed(1)} ms/tok, TTFT ${ttftMs?.toStringAsFixed(0)} ms${modelLoadMs != null ? ', load ${(modelLoadMs / 1000).toStringAsFixed(2)} s' : ''}).'
        else
          'No GGUF model was loaded during this run; CPU & RAM micro-benchmarks are measured live, while LLM token speed requires an installed GGUF model.',
        if (throttled)
          'Thermal throttling or clock frequency decay detected (${speedRetentionPct.toStringAsFixed(0)}% sustained speed retention, peak thermal state: ${postSys.thermalStatusLabel}).'
        else
          'No significant thermal throttling observed during benchmark (${speedRetentionPct.toStringAsFixed(0)}% sustained retention).',
      ];

      report('Benchmark complete', 1.0);
      return BenchmarkResult(
        timestamp: DateTime.now(),
        threadsUsed: threads,
        cpuInt8Gops: avgInt8Gops,
        cpuFp32Gflops: avgFp32Gflops,
        memoryBandwidthGbps: avgMemGbps,
        availableRamBytesDuringRun: math.min(initMem.availableBytes, postMem.availableBytes),
        includedModelInference: includedModel,
        testedModelId: testedModelId,
        modelLoadTimeMs: modelLoadMs,
        timeToFirstTokenMs: ttftMs,
        tokenGenPerSec: tokPerSec,
        perTokenLatencyMs: perTokenMs,
        initialThermalStatus: initSys.thermalStatusLabel,
        peakThermalStatus: postSys.thermalStatusLabel,
        initialTempC: initSys.batteryTempC,
        peakTempC: peakTemp,
        thermalThrottlingDetected: throttled,
        sustainedSpeedRetentionPct: speedRetentionPct,
        notes: notes.join(' '),
      );
    } finally {
      running = false;
      stage = '';
    }
  }

  Future<({double int8Gops, double fp32Gflops, double memBandwidthGbps})> _runComputePass(int threads, int durationMs) async {
    return Isolate.run(() {
      // First attempt native C++ multi-threaded benchmark via FFI
      final nativeRes = LlamaNativeHardware.benchmarkCpu(threads: threads, durationMs: durationMs);
      if (nativeRes != null && nativeRes.int8Gops > 0) {
        return (
          int8Gops: nativeRes.int8Gops,
          fp32Gflops: nativeRes.fp32Gflops,
          memBandwidthGbps: nativeRes.memBandwidthGbps,
        );
      }

      // Real Dart SIMD/typed-data compute fallback if native library is not yet loaded
      const len = 4096;
      final a8 = Int8List(len);
      final b8 = Int8List(len);
      final af = Float32List(len);
      final bf = Float32List(len);
      for (var i = 0; i < len; i++) {
        a8[i] = (i % 15) - 7;
        b8[i] = ((i * 3) % 15) - 7;
        af[i] = ((i % 31) - 15) * 0.1;
        bf[i] = (((i * 7) % 31) - 15) * 0.1;
      }

      final halfMs = durationMs ~/ 2;
      final sw1 = Stopwatch()..start();
      var i8Ops = 0;
      var sink8 = 0;
      while (sw1.elapsedMilliseconds < halfMs) {
        var acc = 0;
        for (var i = 0; i < len; i += 4) {
          acc += a8[i] * b8[i] + a8[i + 1] * b8[i + 1] + a8[i + 2] * b8[i + 2] + a8[i + 3] * b8[i + 3];
        }
        sink8 ^= acc;
        i8Ops += len * 2;
      }
      sw1.stop();
      final i8Sec = sw1.elapsedMicroseconds / 1e6;
      final i8Gops = i8Sec > 0 ? (i8Ops / 1e9) / i8Sec : 0.0;

      final sw2 = Stopwatch()..start();
      var f32Ops = 0;
      var sinkF = 0.0;
      while (sw2.elapsedMilliseconds < halfMs) {
        var acc = 0.0;
        for (var i = 0; i < len; i += 4) {
          acc += af[i] * bf[i] + af[i + 1] * bf[i + 1] + af[i + 2] * bf[i + 2] + af[i + 3] * bf[i + 3];
        }
        sinkF += acc;
        f32Ops += len * 2;
      }
      sw2.stop();
      final f32Sec = sw2.elapsedMicroseconds / 1e6;
      final f32Gflops = f32Sec > 0 ? (f32Ops / 1e9) / f32Sec : 0.0;

      // Memory copy bandwidth (8 MB typed buffer)
      const bufLen = 2 * 1024 * 1024;
      final src = Uint32List(bufLen);
      final dst = Uint32List(bufLen);
      for (var i = 0; i < bufLen; i += 64) {
        src[i] = i ^ sink8 ^ sinkF.toInt();
      }
      final swM = Stopwatch()..start();
      const passes = 6;
      for (var p = 0; p < passes; p++) {
        dst.setRange(0, bufLen, src);
        src[p] = dst[p] ^ p;
      }
      swM.stop();
      final memSec = swM.elapsedMicroseconds / 1e6;
      final bytesMoved = bufLen * 4 * 2 * passes;
      final memGbps = memSec > 0 ? (bytesMoved / 1e9) / memSec : 0.0;

      return (
        int8Gops: i8Gops,
        fp32Gflops: f32Gflops,
        memBandwidthGbps: memGbps,
      );
    });
  }
}
