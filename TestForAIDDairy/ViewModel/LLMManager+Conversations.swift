//
//  LLMManager+Conversations.swift
//  TestForAIDDairy
//

import UIKit
import SwiftData
import LiteRTLM

extension LLMManager {

    // MARK: - Conversation switching

    /// Створює нову розмову; якщо движок було вивантажено idle-таймером,
    /// заразом і перезавантажує модель.
    func startNewConversation() async {
        guard let modelContext else { return }
        discardEmptyCurrentConversation()
        isInDDiaryMode = false
        let conv = Conversation()
        modelContext.insert(conv)
        try? modelContext.save()
        currentConversation = conv
        registerActivity()
        if engine == nil {
            // loadModel сам викличе recreateLiteRTConversation, бо currentConversation вже виставлено.
            await loadModel()
        } else {
            await recreateLiteRTConversation()
        }
    }

    /// Перемикає на обрану розмову, підвантажуючи її історію в LiteRT-LM.
    /// Якщо движок було вивантажено — також його завантажить.
    func selectConversation(_ conv: Conversation) async {
        discardEmptyCurrentConversation()
        isInDDiaryMode = false
        currentConversation = conv
        registerActivity()
        if engine == nil {
            await loadModel()
        } else {
            await recreateLiteRTConversation()
        }
    }

    /// Знімає поточну розмову (для повернення на HomeView). Якщо поточна розмова порожня —
    /// тихо видаляє її, щоб не лишався «фантомний» draft у списку.
    func exitToHome() {
        discardEmptyCurrentConversation()
        isInDDiaryMode = false
        currentConversation = nil
        liteRTConversation = nil
    }

    /// Silently deletes the active conversation if it has no messages.
    private func discardEmptyCurrentConversation() {
        guard let modelContext,
              let prev = currentConversation,
              prev.messages.isEmpty else { return }
        currentConversation = nil
        liteRTConversation = nil
        modelContext.delete(prev)
        try? modelContext.save()
    }

    func deleteConversation(_ conv: Conversation) {
        guard let modelContext else { return }
        let wasActive = currentConversation?.id == conv.id
        modelContext.delete(conv)
        try? modelContext.save()
        if wasActive {
            currentConversation = nil
            liteRTConversation = nil
        }
    }

    func resetActiveConversation() {
        currentConversation = nil
        liteRTConversation = nil
    }

    func renameConversation(_ conv: Conversation, to newTitle: String) {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        conv.title = trimmed
        conv.updatedAt = Date()
        try? modelContext?.save()
    }

    // MARK: - LiteRT session recreation

    func recreateLiteRTConversation() async {
        guard let engine, let currentConversation else { return }
        do {
            // У DDiary-режимі (медичні запити) використовуємо нижчу температуру для детермінізму.
            let temperature: Float
            if isInDDiaryMode {
                let stored = UserDefaults.standard.double(forKey: "ddiaryTemperature")
                temperature = Float(stored > 0 ? stored : 0.4)
            } else {
                let stored = UserDefaults.standard.double(forKey: "samplerTemperature")
                temperature = Float(stored > 0 ? stored : 0.7)
            }
            let storedTopK = UserDefaults.standard.integer(forKey: "samplerTopK")
            let storedTopP = UserDefaults.standard.double(forKey: "samplerTopP")
            let topK = storedTopK > 0 ? storedTopK : 40
            let topP = Float(storedTopP > 0 ? storedTopP : 0.95)
            let samplerConfig = try SamplerConfig(topK: topK, topP: topP, temperature: temperature)
            let device = UIDevice.current
            let deviceDescription = "\(device.model) running \(device.systemName) \(device.systemVersion)"

            // Token-aware обрізка історії: рахуємо приблизно ~2 chars/token (Cyrillic + Latin mix).
            // Резервуємо місце для системного промпта, нового запиту користувача та відповіді моделі.
            let storedMaxTokens = UserDefaults.standard.integer(forKey: "maxNumTokens")
            let maxTokens = storedMaxTokens >= 512 ? storedMaxTokens : 4096
            let reserveTokens = 1800
            let historyBudget = max(500, maxTokens - reserveTokens)

            let sortedMessages = currentConversation.messages.sorted { $0.createdAt < $1.createdAt }
            var includedMessages: [ChatMessage] = []
            var usedTokens = 0
            for msg in sortedMessages.reversed() {
                let estTokens = max(1, msg.text.count / 2)
                if usedTokens + estTokens > historyBudget { break }
                includedMessages.insert(msg, at: 0)
                usedTokens += estTokens
            }
            // Жорсткий cap, навіть якщо повідомлення короткі.
            let recentMessages = Array(includedMessages.suffix(Self.maxHistoryMessages))
            let pastMessages: [Message] = recentMessages.map { msg in
                Message(msg.text, role: msg.role == .user ? .user : .model)
            }

            let config = ConversationConfig(
                systemMessage: Message(
                    Self.systemPrompt(
                        deviceDescription: deviceDescription,
                        deviceModel: device.model
                    )
                ),
                initialMessages: pastMessages,
                samplerConfig: samplerConfig
            )
            self.liteRTConversation = try await engine.createConversation(with: config)
        } catch {
            print("[LLM] Не вдалося створити Conversation: \(error)")
        }
    }
}
