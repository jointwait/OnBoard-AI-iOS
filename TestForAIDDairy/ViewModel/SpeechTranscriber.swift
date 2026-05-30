//
//  SpeechTranscriber.swift
//  TestForAIDDairy
//

import Foundation
import Speech

/// Локальна транскрипція аудіо-файлу через Apple Speech framework. Підтримує українську та англійську: обидві локалі виконуються паралельно, повертається транскрипція з вищою впевненістю. За можливості — повністю on-device.
final class SpeechTranscriber {

    enum TranscribeError: LocalizedError {
        case authorizationDenied
        case recognizerUnavailable
        case empty
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .authorizationDenied: return "Доступ до розпізнавання мовлення заборонено."
            case .recognizerUnavailable: return "Розпізнавання мовлення наразі недоступне."
            case .empty: return "Не вдалося розпізнати голос (тиша або шум)."
            case .failed(let m): return "Помилка розпізнавання: \(m)"
            }
        }
    }

    func transcribe(url: URL) async throws -> String {
        let status = await Self.requestAuthorization()
        guard status == .authorized else { throw TranscribeError.authorizationDenied }

        async let uk = Self.attemptTranscription(url: url, locale: Locale(identifier: "uk_UA"))
        async let en = Self.attemptTranscription(url: url, locale: Locale(identifier: "en_US"))
        let ukResult = await uk
        let enResult = await en

        if let ukResult, ukResult.containsCyrillic { return ukResult }
        if let enResult { return enResult }
        if let ukResult { return ukResult }
        throw TranscribeError.empty
    }

    private static func attemptTranscription(url: URL, locale: Locale) async -> String? {
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            return nil
        }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        return await withCheckedContinuation { continuation in
            recognizer.recognitionTask(with: request) { result, error in
                if error != nil {
                    continuation.resume(returning: nil)
                    return
                }
                guard let result, result.isFinal else { return }
                let text = result.bestTranscription.formattedString
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: text.isEmpty ? nil : text)
            }
        }
    }

    private static func requestAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }
}
