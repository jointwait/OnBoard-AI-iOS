//
//  LLMManager+Lifecycle.swift
//  TestForAIDDairy
//

import Foundation
import LiteRTLM

extension LLMManager {

    // MARK: - Model loading

    func loadModel() async {
        guard engine == nil, !isLoading else {
            print("[LLM] loadModel() пропущено: engine=\(engine != nil), isLoading=\(isLoading)")
            return
        }
        isLoading = true
        defer { isLoading = false }

        ExperimentalFlags.optIntoExperimentalAPIs()
        ExperimentalFlags.enableBenchmark = true

        guard let modelPath = Bundle.main.path(forResource: "gemma-4-E4B-it", ofType: "litertlm") else {
            print("[LLM] ❌ Файл моделі не знайдено")
            return
        }
        guard let cacheURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            print("[LLM] ❌ Кеш-директорія недоступна")
            return
        }
        print("[LLM] 📂 Модель: \(modelPath)")
        print("[LLM] 📦 Кеш: \(cacheURL.path)")

        #if targetEnvironment(simulator)
        await tryInitEngine(modelPath: modelPath, cacheDir: cacheURL.path,
                            backend: .cpu(), visionBackend: nil, audioBackend: .cpu(),
                            label: "CPU(sim)")
        #else
        let gpuOk = await tryInitEngine(modelPath: modelPath, cacheDir: cacheURL.path,
                                        backend: .gpu, visionBackend: .gpu, audioBackend: .cpu(),
                                        label: "GPU")
        if !gpuOk {
            print("[LLM] ⚠️ GPU не вдався — перехід на CPU")
            await tryInitEngine(modelPath: modelPath, cacheDir: cacheURL.path,
                                backend: .cpu(), visionBackend: nil, audioBackend: .cpu(),
                                label: "CPU(fallback)")
        }
        #endif
    }

    @discardableResult
    private func tryInitEngine(modelPath: String, cacheDir: String,
                               backend: Backend, visionBackend: Backend?,
                               audioBackend: Backend?,
                               label: String) async -> Bool {
        let t0 = Date()
        print("[LLM] 🚀 [\(label)] EngineConfig…")
        do {
            let storedMaxTokens = UserDefaults.standard.integer(forKey: "maxNumTokens")
            let maxNumTokens = storedMaxTokens >= 512 ? storedMaxTokens : 4096
            let cfg = try EngineConfig(
                modelPath: modelPath,
                backend: backend,
                visionBackend: visionBackend,
                audioBackend: audioBackend,
                maxNumTokens: maxNumTokens,
                cacheDir: cacheDir
            )
            print("[LLM] [\(label)] EngineConfig OK (+\(t0.secondsElapsed)s)")

            let newEngine = Engine(engineConfig: cfg)
            print("[LLM] [\(label)] initialize()… (перший запуск може тривати >30 с — компілюються Metal-шейдери)")
            try await newEngine.initialize()
            print("[LLM] ✅ [\(label)] Engine готовий (+\(t0.secondsElapsed)s)")

            self.engine = newEngine
            if currentConversation != nil {
                await recreateLiteRTConversation()
            }
            self.isReady = true
            registerActivity()
            return true
        } catch {
            print("[LLM] ❌ [\(label)] failed (+\(t0.secondsElapsed)s): \(error)")
            return false
        }
    }

    // MARK: - Unload / resume

    func unloadModel() {
        guard !isGenerating, !isLoading else {
            registerActivity()
            return
        }
        idleUnloadTask?.cancel()
        idleUnloadTask = nil
        liteRTConversation = nil
        engine = nil
        isReady = false
        rawBuffer = ""
    }

    func resumeIfNeeded() async {
        if engine == nil {
            await loadModel()
        } else {
            registerActivity()
        }
    }

    // MARK: - Idle timer

    func registerActivity() {
        idleUnloadTask?.cancel()
        idleUnloadTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.idleTimeout)
            guard !Task.isCancelled else { return }
            self?.unloadModel()
        }
    }
}
