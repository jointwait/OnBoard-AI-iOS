//
//  LLMManager+Generation.swift
//  TestForAIDDairy
//

import Foundation
import SwiftData
import LiteRTLM

extension LLMManager {

    // MARK: - Public generate API

    func generateResponse(prompt: String) async {
        await ensureConversation()
        guard let conv = currentConversation, let modelContext else { return }

        // `web:` на початку — примусовий веб-пошук. Очищений текст іде в модель і в UI.
        let (cleanPrompt, forcedWeb) = Self.detectWebTrigger(prompt)
        let storedPrompt = forcedWeb ? cleanPrompt : prompt

        let userMsg = ChatMessage(role: .user, text: storedPrompt)
        modelContext.insert(userMsg)
        userMsg.conversation = conv
        if conv.messages.count == 1 { conv.title = Self.makeTitle(from: storedPrompt) }
        conv.updatedAt = Date()
        try? modelContext.save()

        // Easter-egg-тригер «DDiary» перемикає роль моделі на цей конкретний запит.
        // Оригінальний `cleanPrompt` лишається для веб-пошуку та для збереженого UI-повідомлення.
        let modelText = Self.applyRoleOverride(cleanPrompt)

        // Перший DDiary-запит у розмові — переходимо на нижчу температуру.
        // Sticky: режим лишається до кінця розмови, щоб не платити recreation latency.
        if Self.hasDDiaryTrigger(cleanPrompt), !isInDDiaryMode {
            isInDDiaryMode = true
            await recreateLiteRTConversation()
        }

        // Path A: примусовий `web:` АБО keyword-triggered search.
        if forcedWeb || WebSearchService.needsSearch(cleanPrompt) {
            let searchQuery = await rewriteQueryWithContext(prompt: cleanPrompt)
            let outcome = await fetchWebContext(query: searchQuery)
            // Якщо користувач явно попросив `web:`, але пошук не відбувся — повідомляємо префіксом.
            let needsFallbackPrefix = outcome.networkFailed || (forcedWeb && !outcome.didSearch)
            let message = Message(composeText(askText: modelText, webContext: outcome.contextString))
            await streamMessage(message,
                                usedWebSearch: outcome.didSearch,
                                textPrefix: needsFallbackPrefix ? Self.noWebFallbackPrefix : nil)
            return
        }

        // Path B: stream without web first; if model admits uncertainty, retry with web
        let uncertain = await streamMessage(
            Message(Self.withTimeContext(modelText)),
            usedWebSearch: false,
            detectUncertainty: true
        )

        guard uncertain else { return }

        // Model said it can't answer — rebuild LiteRT state after cancel, then web search
        await recreateLiteRTConversation()

        let searchQuery = await rewriteQueryWithContext(prompt: cleanPrompt)
        let outcome = await fetchWebContext(query: searchQuery)
        let message = Message(composeText(askText: modelText, webContext: outcome.contextString))
        await streamMessage(message,
                            usedWebSearch: outcome.didSearch,
                            textPrefix: outcome.networkFailed ? Self.noWebFallbackPrefix : nil)
    }

    func generateResponse(prompt: String, imageURL: URL) async {
        await ensureConversation()
        guard let conv = currentConversation, let modelContext else { return }

        let userMsg = ChatMessage(role: .user, text: prompt, hasImage: true)
        modelContext.insert(userMsg)
        userMsg.conversation = conv
        if conv.messages.count == 1 { conv.title = Self.makeTitle(from: prompt) }
        conv.updatedAt = Date()
        try? modelContext.save()

        await streamMessage(Message(contents: [
            .imageFile(imageURL.path),
            .text(Self.withTimeContext(prompt)),
        ]))
    }

    func generateResponse(prompt: String, imageData: Data) async {
        await ensureConversation()
        guard let conv = currentConversation, let modelContext else { return }

        let userMsg = ChatMessage(role: .user, text: prompt, hasImage: true)
        modelContext.insert(userMsg)
        userMsg.conversation = conv
        if conv.messages.count == 1 { conv.title = Self.makeTitle(from: prompt) }
        conv.updatedAt = Date()
        try? modelContext.save()

        await streamMessage(Message(contents: [
            .imageData(imageData),
            .text(Self.withTimeContext(prompt)),
        ]))
    }

    func generateResponse(prompt: String, audioURL: URL) async {
        await ensureConversation()
        guard let conv = currentConversation, let modelContext else { return }

        // Локально транскрибуємо голос, щоб мати текстовий запит для web-пошуку
        // та зрозумілий зміст у меседжі. Якщо користувач уже надрукував prompt
        // паралельно з записом — використовуємо саме його.
        var resolvedText = prompt
        if resolvedText.isEmpty {
            do {
                resolvedText = try await speechTranscriber.transcribe(url: audioURL)
                print("[LLM] 🎙️ Транскрипція: \(resolvedText)")
            } catch {
                print("[LLM] Транскрипція не вдалася: \(error.localizedDescription)")
            }
        }

        // `web:` на початку (друкований ввід або транскрипт) — примусовий веб-пошук.
        let (cleanResolvedText, forcedWeb) = Self.detectWebTrigger(resolvedText)

        let displayText = cleanResolvedText.isEmpty ? "[Аудіо]" : cleanResolvedText
        let userMsg = ChatMessage(role: .user, text: displayText, hasAudio: true)
        modelContext.insert(userMsg)
        userMsg.conversation = conv
        if conv.messages.count == 1 { conv.title = Self.makeTitle(from: displayText) }
        conv.updatedAt = Date()
        try? modelContext.save()

        let askText = cleanResolvedText.isEmpty
            ? Self.audioOnlyInstruction
            : Self.applyRoleOverride(cleanResolvedText)
        // Без транскрипту веб-пошук неможливий — Tavily потребує рядкового query.
        let searchQuery = cleanResolvedText.isEmpty ? nil : cleanResolvedText

        // Перший DDiary-запит через транскрипт — переходимо на нижчу температуру.
        if !cleanResolvedText.isEmpty,
           Self.hasDDiaryTrigger(cleanResolvedText),
           !isInDDiaryMode {
            isInDDiaryMode = true
            await recreateLiteRTConversation()
        }

        func audioMessage(textBody: String) -> Message {
            Message(contents: [.audioFile(audioURL.path), .text(textBody)])
        }

        // Path A: примусовий `web:` АБО keyword-triggered.
        if let query = searchQuery, forcedWeb || WebSearchService.needsSearch(query) {
            let rewritten = await rewriteQueryWithContext(prompt: query)
            let outcome = await fetchWebContext(query: rewritten)
            let needsFallbackPrefix = outcome.networkFailed || (forcedWeb && !outcome.didSearch)
            let body = composeText(askText: askText, webContext: outcome.contextString)
            await streamMessage(audioMessage(textBody: body),
                                usedWebSearch: outcome.didSearch,
                                textPrefix: needsFallbackPrefix ? Self.noWebFallbackPrefix : nil)
            return
        }

        // Path B: stream first; on uncertainty — retry with web (only якщо є текстовий запит)
        let uncertain = await streamMessage(
            audioMessage(textBody: Self.withTimeContext(askText)),
            usedWebSearch: false,
            detectUncertainty: searchQuery != nil
        )

        guard uncertain, let query = searchQuery else { return }

        await recreateLiteRTConversation()
        let rewritten = await rewriteQueryWithContext(prompt: query)
        let outcome = await fetchWebContext(query: rewritten)
        let body = composeText(askText: askText, webContext: outcome.contextString)
        await streamMessage(audioMessage(textBody: body),
                            usedWebSearch: outcome.didSearch,
                            textPrefix: outcome.networkFailed ? Self.noWebFallbackPrefix : nil)
    }

    func cancel() {
        try? liteRTConversation?.cancel()
    }

    // MARK: - Private helpers

    // MARK: - Repetition loop detection

    /// Returns true when the tail of the buffer is the same short token repeated 6+ times,
    /// OR a single non-whitespace character repeats 10+ times in a row (e.g. "УКВВВВВВВВВ").
    private static func isRepetitionLoop(_ buffer: String) -> Bool {
        guard buffer.count >= 30 else { return false }
        // Char-level loop: same non-whitespace char ≥10 times in tail.
        if buffer.suffix(60).range(of: #"(\S)\1{9,}"#, options: .regularExpression) != nil {
            return true
        }
        guard buffer.count >= 60 else { return false }
        let words = String(buffer.suffix(300))
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
        guard words.count >= 6 else { return false }
        let last = words.last!
        guard last.count <= 15 else { return false }
        return words.suffix(6).allSatisfy { $0 == last }
    }

    /// Strips the repetitive tail that triggered `isRepetitionLoop`.
    private static func trimRepetitiveTail(_ buffer: String) -> String {
        // First: cut off any char-repetition run (e.g. "...УКВВВВВВВВВ" → "...УК")
        var working = buffer
        if let range = working.range(of: #"(\S)\1{2,}"#, options: [.regularExpression, .backwards]) {
            // Only trim if the run is long enough to be a loop (≥6 chars)
            if working.distance(from: range.lowerBound, to: range.upperBound) >= 6 {
                working = String(working[..<range.lowerBound])
            }
        }
        let words = working.components(separatedBy: .whitespacesAndNewlines)
        let nonEmpty = words.filter { !$0.isEmpty }
        guard let last = nonEmpty.last, last.count <= 15 else {
            return working.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // Walk backwards to find where repetition starts
        var cutAt = words.endIndex
        for idx in words.indices.reversed() {
            let w = words[idx]
            if w == last || w.isEmpty { cutAt = idx } else { break }
        }
        return words[..<cutAt]
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func ensureConversation() async {
        if currentConversation == nil {
            await startNewConversation()
        } else if engine == nil {
            // Розмова є, але модель було вивантажено по idle — підвантажуємо.
            await loadModel()
        }
    }

    /// Збирає текстове тіло повідомлення для моделі: web-контекст (якщо є) + system-time + основний запит.
    private func composeText(askText: String, webContext: String) -> String {
        let withTime = Self.withTimeContext(askText)
        return webContext.isEmpty ? withTime : "\(webContext)\n\(withTime)"
    }

    private struct WebFetchOutcome {
        let contextString: String   // порожньо, якщо нічого корисного не повернулось
        let didSearch: Bool         // true, якщо отримано релевантні результати
        let networkFailed: Bool     // HTTP виклик відбувся, але провалився
    }

    /// Виконує web-пошук, обновляє `isSearching`, і повертає structured outcome.
    /// `userAuthenticationRequired`/`badURL` трактуються як «провайдер не налаштований»
    /// (не помилка мережі — просто скіпаємо без префіксу).
    private func fetchWebContext(query: String) async -> WebFetchOutcome {
        isSearching = true
        defer { isSearching = false }

        do {
            let response = try await webSearch.search(query)
            if response.isEmpty {
                return WebFetchOutcome(contextString: "", didSearch: false, networkFailed: true)
            }
            return WebFetchOutcome(contextString: Self.formatWebContext(response),
                                   didSearch: true,
                                   networkFailed: false)
        } catch let urlError as URLError
            where urlError.code == .userAuthenticationRequired || urlError.code == .badURL {
            print("[LLM] Веб-пошук: не налаштовано (\(urlError.code))")
            return WebFetchOutcome(contextString: "", didSearch: false, networkFailed: false)
        } catch {
            print("[LLM] Веб-пошук не вдався: \(error)")
            return WebFetchOutcome(contextString: "", didSearch: false, networkFailed: true)
        }
    }

    // MARK: - Context-aware query rewriting

    /// Скільки останніх повідомлень історії показуємо переписувачу.
    private static let queryRewriteHistoryLimit = 6
    /// Жорсткий бюджет часу на переписування. Якщо не встигаємо — повертаємо `prompt` як є.
    private static let queryRewriteTimeout: Duration = .seconds(3)
    /// Скільки знаків читаємо із виходу rewriter-а, перш ніж зупинитись. Достатньо для запиту + можливого префіксу.
    private static let queryRewriteMaxChars = 300

    /// Створює одноразову LiteRT-сесію з вузьким системним промптом і просить модель
    /// перетворити поточне запитання + N попередніх повідомлень на один самодостатній
    /// пошуковий запит. Не торкається основної `liteRTConversation`.
    /// На будь-якій помилці або таймауті — повертає вихідний `prompt`.
    private func rewriteQueryWithContext(prompt: String) async -> String {
        guard let engine, let conv = currentConversation else { return prompt }

        // Останнє повідомлення в conv.messages — це щойно вставлений userMsg, тому dropLast().
        let sortedMessages = conv.messages.sorted { $0.createdAt < $1.createdAt }
        let history = Array(sortedMessages.dropLast().suffix(Self.queryRewriteHistoryLimit))
        guard !history.isEmpty else {
            print("[LLM] 🔁 Rewriter: історії немає, використовуємо оригінал: \(prompt)")
            return prompt
        }

        let rewriter: LiteRTLM.Conversation
        do {
            let samplerConfig = try SamplerConfig(topK: 1, topP: Float(1.0), temperature: Float(0.1))
            let config = ConversationConfig(
                systemMessage: Message(Self.queryRewriteSystemPrompt),
                initialMessages: [],
                samplerConfig: samplerConfig
            )
            rewriter = try await engine.createConversation(with: config)
        } catch {
            print("[LLM] Rewriter init failed: \(error)")
            return prompt
        }

        let userPromptText = Self.queryRewriteUserPrompt(
            history: history.map { (role: $0.role, text: $0.text) },
            userPrompt: prompt
        )

        let timeoutTask = Task { @MainActor in
            try? await Task.sleep(for: Self.queryRewriteTimeout)
            try? rewriter.cancel()
        }
        defer { timeoutTask.cancel() }

        var buffer = ""
        do {
            for try await chunk in rewriter.sendMessageStream(Message(userPromptText)) {
                buffer += chunk.toString
                // Зупиняємось щойно маємо хоч один змістовний рядок (після можливого префіксу-мітки)
                // або вибрали бюджет символів.
                if buffer.count >= Self.queryRewriteMaxChars { break }
                if let parsed = Self.extractRewrittenQuery(from: buffer),
                   buffer.contains("\n"), parsed.count >= 3 {
                    try? rewriter.cancel()
                    break
                }
            }
        } catch {
            // Cancel-induced throw (timeout) — продовжуємо з тим, що встигло прийти.
        }

        print("[LLM] 🔁 Rewriter raw: \(buffer.replacingOccurrences(of: "\n", with: "⏎"))")

        guard let cleaned = Self.extractRewrittenQuery(from: buffer), cleaned.count >= 3 else {
            print("[LLM] 🔁 Rewriter не дав корисного результату, використовуємо оригінал: \(prompt)")
            return prompt
        }
        print("[LLM] 🔁 Переписаний запит: \(cleaned)")
        return cleaned
    }

    /// Streams a response into a new assistant message.
    /// - Parameter detectUncertainty: When true, monitors the first ~250 chars of output.
    ///   If the model admits it can't answer (local-only phrases), cancels the stream,
    ///   deletes the partial message, and returns `true` so the caller can retry with web.
    /// - Parameter textPrefix: Optional text prepended to the assistant message before streaming begins.
    /// - Returns: `true` if uncertain response was detected and generation was cancelled.
    @discardableResult
    private func streamMessage(
        _ message: Message,
        usedWebSearch: Bool = false,
        detectUncertainty: Bool = false,
        textPrefix: String? = nil
    ) async -> Bool {
        guard let liteRTConversation, let conv = currentConversation,
              let modelContext else { return false }

        isGenerating = true
        rawBuffer = ""

        let assistantMsg = ChatMessage(role: .assistant, text: textPrefix ?? "")
        assistantMsg.usedWebSearch = usedWebSearch
        modelContext.insert(assistantMsg)
        assistantMsg.conversation = conv

        let clock = ContinuousClock()
        let startTime = clock.now
        var firstTokenAt: ContinuousClock.Instant?
        var detectedUncertainty = false

        do {
            for try await chunk in liteRTConversation.sendMessageStream(message) {
                rawBuffer += chunk.toString
                if firstTokenAt == nil, !rawBuffer.isEmpty { firstTokenAt = clock.now }

                // Repetition loop guard — stops degenerate generation (e.g. "\! \! \! \!...")
                if Self.isRepetitionLoop(rawBuffer) {
                    try? liteRTConversation.cancel()
                    assistantMsg.text = (textPrefix ?? "") + Self.cleanedText(
                        for: Self.trimRepetitiveTail(rawBuffer)
                    )
                    break
                }

                assistantMsg.text = (textPrefix ?? "") + Self.cleanedText(for: rawBuffer)

                // Uncertainty detection window: needs enough text to be sure (>60 chars)
                // but stops checking once we're past the opener (~250 chars).
                if detectUncertainty
                    && rawBuffer.count > 60
                    && rawBuffer.count < 250
                    && Self.isUncertainResponse(rawBuffer) {
                    detectedUncertainty = true
                    try? liteRTConversation.cancel()
                    break
                }
            }

            if !detectedUncertainty {
                let measuredTTFT = firstTokenAt.map { Self.seconds(from: startTime, to: $0) } ?? 0
                if let info = try? liteRTConversation.getBenchmarkInfo() {
                    assistantMsg.ttftSeconds = measuredTTFT
                    assistantMsg.decodeTokenCount = info.lastDecodeTokenCount
                    assistantMsg.prefillTokenCount = info.lastPrefillTokenCount
                    assistantMsg.decodeTokensPerSecond = info.lastDecodeTokensPerSecond
                    assistantMsg.prefillTokensPerSecond = info.lastPrefillTokensPerSecond
                }
            }
        } catch {
            if !detectedUncertainty {
                let desc = error.localizedDescription
                if desc.contains("too long") || desc.contains("INVALID_ARGUMENT") {
                    assistantMsg.text = String(localized: "Контекст розмови переповнений. Створіть нову розмову або збільшіть Max Tokens у Налаштуваннях.")
                } else {
                    let format = String(localized: "Помилка генерації: %@")
                    assistantMsg.text = String(format: format, desc)
                }
            }
        }

        if detectedUncertainty {
            modelContext.delete(assistantMsg)
            isGenerating = false
            return true
        }

        conv.updatedAt = Date()
        try? modelContext.save()
        isGenerating = false
        registerActivity()
        return false
    }
}
