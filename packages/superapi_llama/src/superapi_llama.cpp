// Thin C wrapper around llama.cpp for dart:ffi, plus native hardware feature
// probes (ARM/x86 auxv hwcap, NDK NNAPI accelerator enumeration, Vulkan/OpenCL
// library checks) and real native CPU/memory compute micro-benchmarks.
#include "llama.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>
#include <thread>
#include <vector>

#if defined(__ANDROID__) || defined(__linux__)
#include <dlfcn.h>
#include <sys/auxv.h>
#include <sys/sysinfo.h>
#include <unistd.h>
#endif

#define SA_API extern "C" __attribute__((visibility("default"))) __attribute__((used))

struct sa_engine {
    llama_model *model = nullptr;
    llama_context *ctx = nullptr;   // generation context
    llama_context *ectx = nullptr;  // embeddings context (created lazily)
    const llama_vocab *vocab = nullptr;
    llama_sampler *smpl = nullptr;
    int n_ctx = 0;
    int n_threads = 4;
    int n_batch = 512;
    int n_past = 0;
    int n_left = 0;
    int ectx_size = 0;
};

static bool g_backend_ready = false;

static void set_err(char *err, int len, const char *msg) {
    if (err && len > 0) snprintf(err, (size_t) len, "%s", msg);
}

static std::vector<llama_token> tokenize(const llama_vocab *vocab, const char *text, bool add_special) {
    const int len = (int) strlen(text);
    std::vector<llama_token> toks((size_t) len + 8);
    int n = llama_tokenize(vocab, text, len, toks.data(), (int) toks.size(), add_special, true);
    if (n < 0) {
        toks.resize((size_t) (-n));
        n = llama_tokenize(vocab, text, len, toks.data(), (int) toks.size(), add_special, true);
    }
    if (n < 0) n = 0;
    toks.resize((size_t) n);
    return toks;
}

SA_API sa_engine *sa_load(const char *path, int n_ctx, int n_threads, int n_gpu_layers, char *err, int err_len) {
    if (!g_backend_ready) {
        llama_backend_init();
        g_backend_ready = true;
    }
    llama_model_params mp = llama_model_default_params();
    mp.n_gpu_layers = n_gpu_layers;
    llama_model *model = llama_model_load_from_file(path, mp);
    if (!model) {
        set_err(err, err_len, "Could not load the model (unsupported architecture, corrupt file, or not enough memory).");
        return nullptr;
    }

    llama_context_params cp = llama_context_default_params();
    cp.n_ctx = (uint32_t) n_ctx;
    cp.n_batch = 512;
    cp.n_ubatch = 512;
    cp.n_threads = n_threads;
    cp.n_threads_batch = n_threads;
    cp.no_perf = true;
    llama_context *ctx = llama_init_from_model(model, cp);
    if (!ctx) {
        llama_model_free(model);
        set_err(err, err_len, "Could not create the inference context (try a smaller context length).");
        return nullptr;
    }

    auto *e = new sa_engine();
    e->model = model;
    e->ctx = ctx;
    e->vocab = llama_model_get_vocab(model);
    e->n_threads = n_threads;
    e->n_ctx = (int) llama_n_ctx(ctx);
    return e;
}

SA_API void sa_free(sa_engine *e) {
    if (!e) return;
    if (e->smpl) llama_sampler_free(e->smpl);
    if (e->ectx) llama_free(e->ectx);
    if (e->ctx) llama_free(e->ctx);
    if (e->model) llama_model_free(e->model);
    delete e;
}

SA_API int sa_n_ctx(sa_engine *e) { return e->n_ctx; }
SA_API int sa_n_ctx_train(sa_engine *e) { return (int) llama_model_n_ctx_train(e->model); }
SA_API int sa_n_embd(sa_engine *e) { return (int) llama_model_n_embd(e->model); }

SA_API int sa_apply_template(sa_engine *e, const char **roles, const char **contents, int n, char *out, int out_len) {
    const char *tmpl = llama_model_chat_template(e->model, nullptr);
    if (!tmpl) tmpl = "chatml";
    std::vector<llama_chat_message> msgs((size_t) n);
    for (int i = 0; i < n; i++) {
        msgs[(size_t) i].role = roles[i];
        msgs[(size_t) i].content = contents[i];
    }
    return (int) llama_chat_apply_template(tmpl, msgs.data(), (size_t) n, true, out, out_len);
}

SA_API int sa_begin(sa_engine *e, const char *prompt, int add_special, int max_tokens, float temp, float top_p,
                    int top_k, float repeat_penalty, float freq_penalty, float pres_penalty, uint32_t seed,
                    int *n_prompt) {
    std::vector<llama_token> toks = tokenize(e->vocab, prompt, add_special != 0);
    const int n = (int) toks.size();
    if (n_prompt) *n_prompt = n;
    if (n == 0) return -12;
    const int remaining = e->n_ctx - n - 1;
    if (remaining <= 0) return -10;
    if (max_tokens <= 0 || max_tokens > remaining) max_tokens = remaining;

    llama_memory_clear(llama_get_memory(e->ctx), true);

    if (e->smpl) {
        llama_sampler_free(e->smpl);
        e->smpl = nullptr;
    }
    llama_sampler_chain_params sp = llama_sampler_chain_default_params();
    sp.no_perf = true;
    e->smpl = llama_sampler_chain_init(sp);
    if (repeat_penalty != 1.0f || freq_penalty != 0.0f || pres_penalty != 0.0f) {
        llama_sampler_chain_add(e->smpl, llama_sampler_init_penalties(64, repeat_penalty, freq_penalty, pres_penalty));
    }
    if (temp <= 0.0f) {
        llama_sampler_chain_add(e->smpl, llama_sampler_init_greedy());
    } else {
        if (top_k > 0) llama_sampler_chain_add(e->smpl, llama_sampler_init_top_k(top_k));
        if (top_p < 1.0f) llama_sampler_chain_add(e->smpl, llama_sampler_init_top_p(top_p, 1));
        llama_sampler_chain_add(e->smpl, llama_sampler_init_temp(temp));
        llama_sampler_chain_add(e->smpl, llama_sampler_init_dist(seed));
    }

    for (int i = 0; i < n; i += e->n_batch) {
        const int c = std::min(e->n_batch, n - i);
        llama_batch b = llama_batch_get_one(toks.data() + i, c);
        if (llama_decode(e->ctx, b) != 0) return -11;
    }
    e->n_past = n;
    e->n_left = max_tokens;
    return 0;
}

SA_API int sa_next(sa_engine *e, char *buf, int buf_len) {
    if (!e->smpl) return -3;
    if (e->n_left <= 0 || e->n_past >= e->n_ctx - 1) return -2;
    llama_token tok = llama_sampler_sample(e->smpl, e->ctx, -1);
    if (llama_vocab_is_eog(e->vocab, tok)) return -1;
    char tmp[512];
    int n = llama_token_to_piece(e->vocab, tok, tmp, (int) sizeof(tmp), 0, false);
    if (n < 0) n = 0;
    if (n > buf_len) n = buf_len;
    if (n > 0) memcpy(buf, tmp, (size_t) n);
    llama_batch b = llama_batch_get_one(&tok, 1);
    if (llama_decode(e->ctx, b) != 0) return -3;
    e->n_past += 1;
    e->n_left -= 1;
    return n;
}

SA_API int sa_embed(sa_engine *e, const char *text, float *out, int n_embd, int *n_tokens) {
    if (!e->ectx) {
        llama_context_params cp = llama_context_default_params();
        e->ectx_size = std::min(e->n_ctx, 2048);
        cp.n_ctx = (uint32_t) e->ectx_size;
        cp.n_batch = (uint32_t) e->ectx_size;
        cp.n_ubatch = (uint32_t) e->ectx_size;
        cp.n_threads = e->n_threads;
        cp.n_threads_batch = e->n_threads;
        cp.embeddings = true;
        cp.no_perf = true;
        if (llama_pooling_type(e->ctx) == LLAMA_POOLING_TYPE_NONE) cp.pooling_type = LLAMA_POOLING_TYPE_MEAN;
        e->ectx = llama_init_from_model(e->model, cp);
        if (!e->ectx) return -20;
    }
    std::vector<llama_token> toks = tokenize(e->vocab, text, true);
    if (toks.empty()) return -21;
    if ((int) toks.size() > e->ectx_size) toks.resize((size_t) e->ectx_size);
    const int n = (int) toks.size();
    if (n_tokens) *n_tokens = n;

    llama_memory_clear(llama_get_memory(e->ectx), true);
    llama_batch batch = llama_batch_init(n, 0, 1);
    for (int i = 0; i < n; i++) {
        batch.token[i] = toks[(size_t) i];
        batch.pos[i] = i;
        batch.n_seq_id[i] = 1;
        batch.seq_id[i][0] = 0;
        batch.logits[i] = 1;
    }
    batch.n_tokens = n;
    const int rc = llama_decode(e->ectx, batch);
    llama_batch_free(batch);
    if (rc != 0) return -22;

    const float *emb = llama_get_embeddings_seq(e->ectx, 0);
    if (!emb) emb = llama_get_embeddings_ith(e->ectx, n - 1);
    if (!emb) return -23;

    double norm = 0.0;
    for (int i = 0; i < n_embd; i++) norm += (double) emb[i] * (double) emb[i];
    norm = std::sqrt(norm);
    if (norm < 1e-12) norm = 1.0;
    for (int i = 0; i < n_embd; i++) out[i] = (float) ((double) emb[i] / norm);
    return 0;
}

// -----------------------------------------------------------------------------
// Native Hardware Probe (NDK NNAPI device discovery, auxv ISA flags, Vulkan/CL)
// Writes a compact JSON string into `out` and returns byte length.
// -----------------------------------------------------------------------------
SA_API int sa_hw_probe(char *out, int out_len) {
    unsigned long hwcap = 0;
    unsigned long hwcap2 = 0;
    int nnapi_available = 0;
    int nnapi_dev_count = 0;
    int has_npu_accel = 0;
    int vulkan_lib = 0;
    int opencl_lib = 0;
    std::string nnapi_devs_json = "[";

#if defined(__ANDROID__) || defined(__linux__)
    hwcap = getauxval(AT_HWCAP);
    hwcap2 = getauxval(AT_HWCAP2);

    // Probe Vulkan shared library
    void *vk = dlopen("libvulkan.so", RTLD_NOW | RTLD_LOCAL);
    if (vk) {
        vulkan_lib = 1;
        dlclose(vk);
    }

    // Probe OpenCL shared library across vendor paths
    const char *cl_paths[] = {
        "libOpenCL.so",
        "/vendor/lib64/libOpenCL.so",
        "/system/vendor/lib64/libOpenCL.so",
        "/system/lib64/libOpenCL.so"
    };
    for (const char *cp : cl_paths) {
        void *cl = dlopen(cp, RTLD_NOW | RTLD_LOCAL);
        if (cl) {
            opencl_lib = 1;
            dlclose(cl);
            break;
        }
    }

    // Probe Android NDK NeuralNetworks API (API 29+ device enumeration)
    void *nn = dlopen("libneuralnetworks.so", RTLD_NOW | RTLD_LOCAL);
    if (nn) {
        nnapi_available = 1;
        typedef int (*pfn_getDeviceCount)(uint32_t *);
        typedef int (*pfn_getDevice)(uint32_t, void **);
        typedef int (*pfn_getName)(const void *, const char **);
        typedef int (*pfn_getType)(const void *, int32_t *);
        typedef int (*pfn_getVersion)(const void *, const char **);
        typedef int (*pfn_getFeatureLevel)(const void *, int64_t *);

        auto fnCount = (pfn_getDeviceCount) dlsym(nn, "ANeuralNetworks_getDeviceCount");
        auto fnDev = (pfn_getDevice) dlsym(nn, "ANeuralNetworks_getDevice");
        auto fnName = (pfn_getName) dlsym(nn, "ANeuralNetworks_Device_getName");
        auto fnType = (pfn_getType) dlsym(nn, "ANeuralNetworks_Device_getType");
        auto fnVer = (pfn_getVersion) dlsym(nn, "ANeuralNetworks_Device_getVersion");
        auto fnFl = (pfn_getFeatureLevel) dlsym(nn, "ANeuralNetworks_Device_getFeatureLevel");

        if (fnCount && fnDev && fnName && fnType) {
            uint32_t cnt = 0;
            if (fnCount(&cnt) == 0) {
                nnapi_dev_count = (int) cnt;
                bool first = true;
                for (uint32_t i = 0; i < cnt; i++) {
                    void *dev = nullptr;
                    if (fnDev(i, &dev) == 0 && dev) {
                        const char *dname = "unknown";
                        int32_t dtype = 0;
                        const char *dver = "";
                        int64_t dfl = 0;
                        fnName(dev, &dname);
                        fnType(dev, &dtype);
                        if (fnVer) fnVer(dev, &dver);
                        if (fnFl) fnFl(dev, &dfl);
                        // ANEURALNETWORKS_DEVICE_ACCELERATOR == 4
                        // Exclude generic reference fallback 'nnapi-reference'
                        std::string sname = dname ? dname : "unknown";
                        if (dtype == 4 && sname != "nnapi-reference") {
                            has_npu_accel = 1;
                        }
                        if (!first) nnapi_devs_json += ",";
                        first = false;
                        char buf[256];
                        snprintf(buf, sizeof(buf),
                                 "{\"name\":\"%s\",\"type\":%d,\"version\":\"%s\",\"featureLevel\":%lld}",
                                 sname.c_str(), (int) dtype, dver ? dver : "", (long long) dfl);
                        nnapi_devs_json += buf;
                    }
                }
            }
        }
        dlclose(nn);
    }
#endif
    nnapi_devs_json += "]";

    const char *compiled_arch =
#if defined(__aarch64__)
        "ARM64 (aarch64)";
#elif defined(__arm__)
        "ARM32 (armv7)";
#elif defined(__x86_64__)
        "x86_64";
#elif defined(__i386__)
        "x86";
#else
        "unknown";
#endif

    int has_dotprod =
#if defined(__ARM_FEATURE_DOTPROD)
        1;
#else
        0;
#endif
    int has_i8mm =
#if defined(__ARM_FEATURE_MATMUL_INT8)
        1;
#else
        0;
#endif
    int has_fp16 =
#if defined(__ARM_FEATURE_FP16_VECTOR_ARITHMETIC)
        1;
#else
        0;
#endif

    int n = snprintf(
        out, (size_t) out_len,
        "{\"compiledArch\":\"%s\",\"hwcap\":%lu,\"hwcap2\":%lu,"
        "\"compiledDotprod\":%d,\"compiledI8mm\":%d,\"compiledFp16\":%d,"
        "\"nnapiAvailable\":%d,\"nnapiDeviceCount\":%d,\"hasHardwareNpu\":%d,"
        "\"vulkanLib\":%d,\"openclLib\":%d,\"nnapiDevices\":%s}",
        compiled_arch, hwcap, hwcap2,
        has_dotprod, has_i8mm, has_fp16,
        nnapi_available, nnapi_dev_count, has_npu_accel,
        vulkan_lib, opencl_lib, nnapi_devs_json.c_str());
    return n;
}

// -----------------------------------------------------------------------------
// Real Native CPU & Memory Micro-Benchmark
// Executes real multi-threaded INT8 quantized dot-product + FP32 GEMV operations
// and sequential memory read/write sweeps.
// out_results[0] = CPU INT8 GOPS
// out_results[1] = CPU FP32 GFLOPS
// out_results[2] = Memory Bandwidth GB/s
// out_results[3] = Elapsed ms
// -----------------------------------------------------------------------------
SA_API int sa_bench_cpu(int threads, int duration_ms, double *out_results) {
    if (!out_results) return -1;
    if (threads < 1) threads = 1;
    if (threads > 16) threads = 16;
    if (duration_ms < 100) duration_ms = 250;
    if (duration_ms > 5000) duration_ms = 5000;

    const int vec_len = 4096;
    std::vector<int8_t> a_i8((size_t) vec_len, 3);
    std::vector<int8_t> b_i8((size_t) vec_len, -2);
    std::vector<float> a_f32((size_t) vec_len, 1.25f);
    std::vector<float> b_f32((size_t) vec_len, 0.75f);
    for (int i = 0; i < vec_len; i++) {
        a_i8[(size_t) i] = (int8_t) ((i % 15) - 7);
        b_i8[(size_t) i] = (int8_t) (((i * 3) % 15) - 7);
        a_f32[(size_t) i] = (float) ((i % 31) - 15) * 0.1f;
        b_f32[(size_t) i] = (float) (((i * 7) % 31) - 15) * 0.1f;
    }

    const int half_ms = duration_ms / 2;
    auto t0 = std::chrono::steady_clock::now();

    // 1. Multi-threaded INT8 dot-product throughput
    std::vector<uint64_t> i8_ops((size_t) threads, 0);
    std::vector<std::thread> pool;
    pool.reserve((size_t) threads);
    for (int t = 0; t < threads; t++) {
        pool.emplace_back([&, t]() {
            volatile int32_t sink = 0;
            uint64_t ops = 0;
            while (true) {
                for (int rep = 0; rep < 64; rep++) {
                    int32_t acc0 = 0, acc1 = 0, acc2 = 0, acc3 = 0;
                    const int8_t *pa = a_i8.data();
                    const int8_t *pb = b_i8.data();
                    for (int i = 0; i < vec_len; i += 4) {
                        acc0 += (int32_t) pa[i] * (int32_t) pb[i];
                        acc1 += (int32_t) pa[i + 1] * (int32_t) pb[i + 1];
                        acc2 += (int32_t) pa[i + 2] * (int32_t) pb[i + 2];
                        acc3 += (int32_t) pa[i + 3] * (int32_t) pb[i + 3];
                    }
                    sink += (acc0 + acc1 + acc2 + acc3);
                    ops += (uint64_t) vec_len * 2ULL;
                }
                auto now = std::chrono::steady_clock::now();
                auto el = std::chrono::duration_cast<std::chrono::milliseconds>(now - t0).count();
                if (el >= half_ms) break;
            }
            i8_ops[(size_t) t] = ops;
        });
    }
    for (auto &th : pool) th.join();
    auto t1 = std::chrono::steady_clock::now();
    double i8_sec = std::chrono::duration<double>(t1 - t0).count();
    uint64_t total_i8_ops = 0;
    for (auto v : i8_ops) total_i8_ops += v;
    double i8_gops = i8_sec > 0 ? ((double) total_i8_ops / 1e9) / i8_sec : 0.0;

    // 2. Multi-threaded FP32 FMA throughput
    pool.clear();
    std::vector<uint64_t> f32_ops((size_t) threads, 0);
    auto t2 = std::chrono::steady_clock::now();
    for (int t = 0; t < threads; t++) {
        pool.emplace_back([&, t]() {
            volatile float sink = 0.0f;
            uint64_t ops = 0;
            while (true) {
                for (int rep = 0; rep < 64; rep++) {
                    float acc0 = 0.0f, acc1 = 0.0f, acc2 = 0.0f, acc3 = 0.0f;
                    const float *pa = a_f32.data();
                    const float *pb = b_f32.data();
                    for (int i = 0; i < vec_len; i += 4) {
                        acc0 += pa[i] * pb[i];
                        acc1 += pa[i + 1] * pb[i + 1];
                        acc2 += pa[i + 2] * pb[i + 2];
                        acc3 += pa[i + 3] * pb[i + 3];
                    }
                    sink += (acc0 + acc1 + acc2 + acc3);
                    ops += (uint64_t) vec_len * 2ULL;
                }
                auto now = std::chrono::steady_clock::now();
                auto el = std::chrono::duration_cast<std::chrono::milliseconds>(now - t2).count();
                if (el >= half_ms) break;
            }
            f32_ops[(size_t) t] = ops;
        });
    }
    for (auto &th : pool) th.join();
    auto t3 = std::chrono::steady_clock::now();
    double f32_sec = std::chrono::duration<double>(t3 - t2).count();
    uint64_t total_f32_ops = 0;
    for (auto v : f32_ops) total_f32_ops += v;
    double f32_gflops = f32_sec > 0 ? ((double) total_f32_ops / 1e9) / f32_sec : 0.0;

    // 3. Real memory bandwidth measurement (16 MB buffer copy/accumulate across 8 passes)
    const size_t buf_bytes = 16 * 1024 * 1024;
    std::vector<uint8_t> src(buf_bytes, 0x5A);
    std::vector<uint8_t> dst(buf_bytes, 0x00);
    auto tm0 = std::chrono::steady_clock::now();
    const int passes = 8;
    for (int p = 0; p < passes; p++) {
        memcpy(dst.data(), src.data(), buf_bytes);
        src[p * 64] = (uint8_t) (dst[p * 64] ^ (uint8_t) p);
    }
    auto tm1 = std::chrono::steady_clock::now();
    double mem_sec = std::chrono::duration<double>(tm1 - tm0).count();
    // Each memcpy reads buf_bytes and writes buf_bytes
    double mem_gbps = mem_sec > 0 ? (((double) buf_bytes * 2.0 * passes) / 1e9) / mem_sec : 0.0;

    double total_ms = std::chrono::duration<double, std::milli>(tm1 - t0).count();
    out_results[0] = i8_gops;
    out_results[1] = f32_gflops;
    out_results[2] = mem_gbps;
    out_results[3] = total_ms;
    return 0;
}
