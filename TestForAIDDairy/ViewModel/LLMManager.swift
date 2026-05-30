//
//  LLMManager.swift
//  TestForAIDDairy
//

import SwiftUI
import UIKit
import Observation
import SwiftData
import LiteRTLM

@Observable
@MainActor
final class LLMManager {

    // MARK: - Observable state (drives UI)
    var currentConversation: Conversation?
    var isGenerating: Bool = false
    var isReady: Bool = false
    var isSearching: Bool = false
    var isLoading: Bool = false

    // MARK: - Internal stored properties (used across extension files)
    @ObservationIgnored var engine: Engine?
    @ObservationIgnored let webSearch = WebSearchService()
    @ObservationIgnored let speechTranscriber = SpeechTranscriber()
    @ObservationIgnored var liteRTConversation: LiteRTLM.Conversation?
    @ObservationIgnored var modelContext: ModelContext?
    @ObservationIgnored var rawBuffer: String = ""
    @ObservationIgnored var idleUnloadTask: Task<Void, Never>?
    /// Поточна розмова знаходиться у "медичному" режимі (хоч одне повідомлення активувало DDiary).
    /// Скидається на новій розмові або переключенні. Тригерить нижчу температуру у LiteRT.
    @ObservationIgnored var isInDDiaryMode: Bool = false

    // MARK: - Constants
    /// Скільки часу без активності тримати модель завантаженою.
    static let idleTimeout: Duration = .seconds(120)
    /// maxNumTokens=4096; ~50 повідомлень ≈ ~3000 токенів, ще ~1000 лишається для нової відповіді.
    static let maxHistoryMessages: Int = 50

    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
    }
}
