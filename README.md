# SuperMobia

Run GGUF language models **on your phone** and expose them through an **OpenAI-compatible API** on your network, powered by an **Automatic Hardware Detection & AI Capability Assessment Engine**.

## What is real now (no mocks)

| Area | Implementation |
|---|---|
| Automatic Hardware Detection Engine | Modular native Android Kotlin (`MethodChannel("supermobia/hardware")`) + C++ NDK (`sa_hw_probe`, `getauxval`, `libneuralnetworks.so` device enumeration) + sysfs/procfs telemetry across 10 dedicated modules: `HardwareDetector`, `CPUDetector`, `GPUDetector`, `MemoryDetector`, `StorageDetector`, `NPUDetector`, `AndroidSystemDetector`, `AICapabilityAnalyzer`, `HardwareBenchmark`, and `ModelCompatibilityEngine`. |
| Hardware Performance Benchmark | Real multi-threaded C++/Isolate INT8 dot-product (GOPS), FP32 FMA (GFLOPS), RAM copy bandwidth (GB/s), real GGUF model load time (ms), TTFT latency (ms), live token generation speed (tok/s), and sustained thermal throttling retention analysis. |
| Smart Model Recommendations | Pre-load physical RAM & KV-cache verification, pre-download storage safety checks, thermal/battery advisories, and tailored GGUF model recommendations. |
| Onboarding & Loading Polish | Multi-step first-launch Onboarding flow with live hardware scan, shimmer/pulse Skeleton Loading (`SkeletonBox`, `SkeletonCard`, `SkeletonDashboard`), Slow Spinner Loading (`SlowSpinner`), and vector-grade 1024×1024 + `CustomPainter` logos. |
| Inference | llama.cpp (pinned tag in `.github/workflows/main.yml`) built for Android through `packages/superapi_llama` (CMake + `dart:ffi`), running in a background isolate. |
| API server | `dart:io` HTTP server: `GET /v1/models`, `GET /v1/models/{id}`, `GET /v1/hardware`, `POST /v1/chat/completions` (streaming SSE + non-streaming), `POST /v1/completions`, `POST /v1/embeddings`, `/health`, `/admin/hardware`. |

## Design

Monochrome, no gradients and no outlines (tone and thin dividers only). Plus Jakarta Sans in light/regular weight, Iconsax icons, line/ring charts instead of progress bars, bottom drawers for dialogs and details, 5 themes (Carbon, OLED, Graphite, Ash, Paper), bottom navigation on phones and a side rail on wide screens. Fonts are fetched once from Google Fonts and cached; offline they fall back to the system font.

## Build

Push this folder to GitHub and run the **Build SuperMobia APK** workflow (it fetches llama.cpp, generates `android/`, patches `AndroidManifest.xml`, `build.gradle`, and `MainActivity.kt` with the native Hardware Detection `MethodChannel`, and builds an arm64 release APK). Locally:
```bash
sh tools/fetch_llama.sh
flutter create --platforms=android --project-name supermobia --org dev.supermobia .
python3 tools/patch_android.py
flutter pub get
dart run flutter_launcher_icons
flutter build apk --release --no-tree-shake-icons --target-platform android-arm64
```

### Notes
- `tools/fetch_llama.sh` patches llama.cpp's `llama-mmap.cpp` for Android (`posix_madvise` / `POSIX_MADV_*` do not exist in Android's libc).
- `tools/check_icons.py` runs after `flutter pub get` and swaps any Iconsax name that does not exist in the installed package for a Material icon, so an icon typo can never fail the build.
