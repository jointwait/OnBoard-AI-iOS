//
//  AudioRecorder.swift
//  TestForAIDDairy
//

import Foundation
import AVFoundation
import Observation

/// Записує голос у WAV (16-bit PCM, 16 kHz, моно) — формат, який очікують
/// аудіо-моделі типу Gemma. Файл зберігається у тимчасовій теці й передається
/// у LLM як `Content.audioFile(path:)`.
@Observable
@MainActor
final class AudioRecorder {

    enum RecorderError: LocalizedError {
        case permissionDenied
        var errorDescription: String? {
            switch self {
            case .permissionDenied: return "Доступ до мікрофона заборонено."
            }
        }
    }

    var isRecording: Bool = false
    var currentURL: URL?

    @ObservationIgnored private var recorder: AVAudioRecorder?

    func start() async throws {
        guard await AVAudioApplication.requestRecordPermission() else {
            throw RecorderError.permissionDenied
        }

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord,
                                mode: .default,
                                options: [.defaultToSpeaker, .allowBluetoothHFP])
        try session.setActive(true)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("recording-\(UUID().uuidString).wav")

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000.0,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsFloatKey: false,
        ]

        let rec = try AVAudioRecorder(url: url, settings: settings)
        rec.record()
        recorder = rec
        currentURL = url
        isRecording = true
    }

    /// Зупиняє запис і повертає URL .wav-файлу (або `nil`, якщо запис не велося).
    @discardableResult
    func stop() -> URL? {
        recorder?.stop()
        recorder = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return currentURL
    }

    /// Видаляє тимчасовий файл (після успішної відправки або скасування).
    func discard() {
        if let url = currentURL {
            try? FileManager.default.removeItem(at: url)
        }
        currentURL = nil
    }
}
