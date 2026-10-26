import Foundation
import WhisperKit
import FluidAudio

// Speech-to-text models the user can choose between in Settings → Models
enum SpeechEngine: String, CaseIterable, Identifiable {
    case whisperSmall = "whisper-small"
    case parakeetV3 = "parakeet-v3"

    var id: String { rawValue }

    static let storageKey = "speechEngine"
    static var current: SpeechEngine {
        UserDefaults.standard.string(forKey: storageKey).flatMap(SpeechEngine.init) ?? .whisperSmall
    }

    var displayName: String {
        switch self {
        case .whisperSmall: return "Whisper Small"
        case .parakeetV3: return "Parakeet v3"
        }
    }

    var detail: String {
        switch self {
        case .whisperSmall: return "~464 MB · 99 languages · the original"
        case .parakeetV3: return "~500 MB · 25 European languages · much faster"
        }
    }
}

class Transcriber: ObservableObject {
    @Published var modelState: ModelState = .checking
    @Published private(set) var engine: SpeechEngine = SpeechEngine.current
    @Published private(set) var lastTranscriptionSeconds: Double?
    private var whisperKit: WhisperKit?
    private var parakeet: AsrManager?
    private var loadGeneration = 0  // ignores a slow load that finishes after the user switched again

    static let modelVariant = "openai_whisper-small"

    enum ModelState: Equatable {
        case checking
        case notDownloaded
        case downloading(progress: Double)
        case ready
        case error(String)
    }

    var isModelReady: Bool {
        modelState == .ready
    }

    /// Switch engines from Settings: frees the current model, then loads the new one
    func switchEngine(to newEngine: SpeechEngine) {
        guard newEngine != engine else { return }
        UserDefaults.standard.set(newEngine.rawValue, forKey: SpeechEngine.storageKey)
        engine = newEngine
        lastTranscriptionSeconds = nil
        whisperKit = nil
        if let old = parakeet {
            parakeet = nil
            Task { await old.cleanup() }
        }
        modelState = .checking
        checkAndDownload()
    }

    func checkAndDownload() {
        loadGeneration += 1
        let generation = loadGeneration
        let engine = self.engine

        Task {
            do {
                switch engine {
                case .whisperSmall:
                    try await loadWhisper(generation: generation)
                case .parakeetV3:
                    try await loadParakeet(generation: generation)
                }
                guard generation == self.loadGeneration else { return }
                await MainActor.run { modelState = .ready }
            } catch {
                guard generation == self.loadGeneration else { return }
                await MainActor.run { modelState = .error("Failed to load model: \(error.localizedDescription)") }
            }
        }
    }

    private func loadWhisper(generation: Int) async throws {
        let modelFolder = try await WhisperKit.download(
            variant: Self.modelVariant,
            progressCallback: { progress in
                let fraction = progress.fractionCompleted
                Task { @MainActor in
                    self.modelState = .downloading(progress: fraction)
                }
            }
        )

        // Init from downloaded model
        let whisper = try await WhisperKit(
            modelFolder: modelFolder.path,
            computeOptions: .init(audioEncoderCompute: .cpuAndNeuralEngine, textDecoderCompute: .cpuAndNeuralEngine)
        )
        guard generation == loadGeneration else { return }
        self.whisperKit = whisper

        // Warmup: run a silent transcription to compile CoreML model
        let warmupURL = FileManager.default.temporaryDirectory.appendingPathComponent("murmur_warmup.wav")
        self.generateSilentWav(at: warmupURL, duration: 0.5)
        _ = try? await whisper.transcribe(audioPath: warmupURL.path)
        try? FileManager.default.removeItem(at: warmupURL)
    }

    private func loadParakeet(generation: Int) async throws {
        // Only report download progress when the model isn't on disk yet — loading from
        // cache shouldn't show "Downloading" (same rule as bug #4 for Whisper)
        let cached = AsrModels.modelsExist(at: AsrModels.defaultCacheDirectory(for: .v3), version: .v3)
        var progressHandler: ProgressHandler?
        if !cached {
            progressHandler = { [weak self] progress in
                let fraction = progress.fractionCompleted
                Task { @MainActor in
                    self?.modelState = .downloading(progress: fraction)
                }
            }
        }
        let models = try await AsrModels.downloadAndLoad(version: .v3, progressHandler: progressHandler)
        let manager = AsrManager(config: .default)
        try await manager.loadModels(models)
        guard generation == loadGeneration else {
            await manager.cleanup()
            return
        }
        self.parakeet = manager

        // Warmup so the first real dictation doesn't pay the compile cost
        let warmupURL = FileManager.default.temporaryDirectory.appendingPathComponent("murmur_warmup_parakeet.wav")
        self.generateSilentWav(at: warmupURL, duration: 1.0)
        var state = try TdtDecoderState()
        _ = try? await manager.transcribe(warmupURL, decoderState: &state)
        try? FileManager.default.removeItem(at: warmupURL)
    }

    private func generateSilentWav(at url: URL, duration: Double) {
        let sampleRate = 16000
        let numSamples = Int(duration * Double(sampleRate))
        let dataSize = numSamples * 2

        var header = Data()
        header.append(contentsOf: [0x52, 0x49, 0x46, 0x46]) // "RIFF"
        var fileSize = UInt32(36 + dataSize)
        header.append(Data(bytes: &fileSize, count: 4))
        header.append(contentsOf: [0x57, 0x41, 0x56, 0x45]) // "WAVE"
        header.append(contentsOf: [0x66, 0x6D, 0x74, 0x20]) // "fmt "
        var fmtSize: UInt32 = 16
        header.append(Data(bytes: &fmtSize, count: 4))
        var audioFormat: UInt16 = 1
        header.append(Data(bytes: &audioFormat, count: 2))
        var channels: UInt16 = 1
        header.append(Data(bytes: &channels, count: 2))
        var sr = UInt32(sampleRate)
        header.append(Data(bytes: &sr, count: 4))
        var byteRate = UInt32(sampleRate * 2)
        header.append(Data(bytes: &byteRate, count: 4))
        var blockAlign: UInt16 = 2
        header.append(Data(bytes: &blockAlign, count: 2))
        var bitsPerSample: UInt16 = 16
        header.append(Data(bytes: &bitsPerSample, count: 2))
        header.append(contentsOf: [0x64, 0x61, 0x74, 0x61]) // "data"
        var ds = UInt32(dataSize)
        header.append(Data(bytes: &ds, count: 4))
        header.append(Data(count: dataSize))

        try? header.write(to: url)
    }

    func transcribe(fileURL: URL) async -> String? {
        let start = Date()
        defer {
            let elapsed = Date().timeIntervalSince(start)
            print("[Transcriber] \(engine.displayName) took \(String(format: "%.2f", elapsed))s")
            Task { @MainActor in self.lastTranscriptionSeconds = elapsed }
        }

        let raw: String
        do {
            switch engine {
            case .whisperSmall:
                guard let whisperKit else { return nil }
                let decodingOptions = DecodingOptions(
                    temperature: 0.0,
                    temperatureIncrementOnFallback: 0.2,
                    temperatureFallbackCount: 5,
                    usePrefillPrompt: false,
                    usePrefillCache: false,
                    suppressBlank: true,
                    compressionRatioThreshold: 2.4,
                    logProbThreshold: -1.0,
                    firstTokenLogProbThreshold: -1.5,
                    noSpeechThreshold: 0.6
                )
                let results = try await whisperKit.transcribe(audioPath: fileURL.path, decodeOptions: decodingOptions)
                raw = results.map(\.text).joined(separator: " ")
            case .parakeetV3:
                guard let parakeet else { return nil }
                var state = try TdtDecoderState()
                raw = try await parakeet.transcribe(fileURL, decoderState: &state).text
            }
        } catch {
            print("Transcription failed: \(error)")
            return nil
        }

        return clean(raw)
    }

    // Shared cleanup for both engines: drop noise tags and hallucinated repetition
    private func clean(_ rawText: String) -> String? {
        let noiseTokens: Set<String> = [
            "[BLANK_AUDIO]", "[NO_SPEECH]", "(blank_audio)", "(no speech)",
            "[MUSIC PLAYING]", "[MUSIC]", "(music playing)", "(music)",
            "[SOUND]", "[NOISE]", "[SILENCE]", "[APPLAUSE]", "[LAUGHTER]",
            "(sound)", "(noise)", "(silence)", "(applause)", "(laughter)",
            "[INAUDIBLE]", "(inaudible)",
        ]
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        var cleaned = noiseTokens.reduce(text) { $0.replacingOccurrences(of: $1, with: "", options: .caseInsensitive) }
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // Catch remaining hallucination patterns like "[MUSIC PLAYING]" variants
        if let regex = try? NSRegularExpression(pattern: "\\[.*?\\]|\\(.*?\\)", options: .caseInsensitive) {
            let range = NSRange(cleaned.startIndex..., in: cleaned)
            let stripped = regex.stringByReplacingMatches(in: cleaned, range: range, withTemplate: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            // Only use stripped version if removing brackets left nothing meaningful
            if stripped.isEmpty && !cleaned.isEmpty {
                return nil
            }
            // Remove bracket tokens but keep the rest
            cleaned = stripped
        }
        // Detect repetition hallucinations (e.g., "day." repeated, same word looping)
        if isRepetitionHallucination(cleaned) {
            print("[Transcriber] Detected repetition hallucination, discarding")
            return nil
        }

        return cleaned.isEmpty ? nil : cleaned
    }

    private func isRepetitionHallucination(_ text: String) -> Bool {
        let words = text.lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
        guard words.count >= 4 else { return false }

        // Check if any single word makes up >60% of all words
        var counts: [String: Int] = [:]
        for word in words { counts[word, default: 0] += 1 }
        if let maxCount = counts.values.max(), Double(maxCount) / Double(words.count) > 0.6 {
            return true
        }

        // Check for repeated short phrases (2-3 word patterns)
        for len in 1...3 where words.count >= len * 3 {
            let pattern = Array(words.prefix(len))
            var matches = 0
            for i in stride(from: 0, to: words.count - len + 1, by: len) {
                if Array(words[i..<min(i+len, words.count)]) == pattern { matches += 1 }
            }
            if matches >= 3 && Double(matches * len) / Double(words.count) > 0.5 {
                return true
            }
        }

        return false
    }
}
