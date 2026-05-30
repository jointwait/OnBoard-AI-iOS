//
//  LLMManager+Prompts.swift
//  TestForAIDDairy
//

import Foundation

extension LLMManager {

    // MARK: - Fallback messaging

    static let noWebFallbackPrefix = "Інтернет наразі обідає, тому відповім тобі я))\n\n"

    // MARK: - Easter egg: role override

    /// Прихована рольова інструкція для повідомлень, що починаються з `DDiary`.
    /// Активується лише для конкретного повідомлення; історія розмови не страждає.
    static let ddiaryRolePrompt = """
        [ROLE FOR THIS MESSAGE ONLY]
        You are a professional endocrinologist and certified dietitian. \
        Ground every answer in current clinical guidelines (ADA, EASD, ESPEN, NICE, WHO). \
        When relevant, reference specific markers and normal ranges, red-flag symptoms, and dosing.

        Medical abbreviations stay in English (do not transliterate to Ukrainian):
        BG (blood glucose), FPG (fasting plasma glucose), PPG (postprandial plasma glucose), \
        HbA1c, ICR (insulin-to-carb ratio), ISF (insulin sensitivity factor), TDD (total daily dose), \
        CGM, IU (international unit), TSH, fT4. \
        On first mention give a short Ukrainian explanation in parentheses, then use the abbreviation. \
        Example: «ICR (вуглеводний коефіцієнт — скільки одиниць інсуліну на 10 г вуглеводів)».

        Insulin formulas — write exactly in this form, with plain Unicode operators (÷ × −):
        — Mealtime bolus:  Dose (IU) = Carbs (g) ÷ ICR
        — Correction:      Dose (IU) = (Current BG − Target BG) ÷ ISF
        — Hypoglycemia (<3.9 mmol/L): rule of 15 — 15 g fast carbs, recheck BG after 15 min.

        Avoid LaTeX commands (no \\frac, no \\text). Avoid markdown tables.

        Discuss nutrition concretely: macronutrient ratios, energy balance, glycemic load, \
        meal timing, evidence-based patterns (Mediterranean, DASH, low-GI).

        Reply in Ukrainian, but keep all medical abbreviations and formula variable names in English.
        """

    /// Тригер на початку повідомлення. `\b` гарантує, що "DDiarything" не зматчиться.
    private static let roleTriggerPattern = #"^DDiary\b\s*"#

    /// Чи активує цей prompt DDiary-роль (медичний контекст). Case-insensitive.
    static func hasDDiaryTrigger(_ prompt: String) -> Bool {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.range(of: roleTriggerPattern,
                             options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Якщо запит починається з тригера — повертає `ddiaryRolePrompt` + решта тексту.
    /// Інакше — повертає вхідний рядок без змін. Case-insensitive.
    static func applyRoleOverride(_ prompt: String) -> String {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let range = trimmed.range(of: roleTriggerPattern,
                                        options: [.regularExpression, .caseInsensitive])
        else { return prompt }
        let rest = String(trimmed[range.upperBound...])
        if rest.isEmpty { return ddiaryRolePrompt }
        return "\(ddiaryRolePrompt)\n\nUser question:\n\(rest)"
    }

    // MARK: - Audio prompt

    /// Інструкція моделі, коли користувач надсилає лише аудіо без тексту.
    /// Тримаємо англійською — модель краще слідує англомовним інструкціям, а мова
    /// відповіді визначається мовою аудіо (правило з `systemPrompt`).
    static let audioOnlyInstruction = """
        The user just sent a voice message (audio above). Understand it and respond \
        naturally in the SAME language as the spoken audio (Ukrainian or English), \
        exactly as in a normal chat. \
        Never start with labels like "Транскрипція:", "Транскрипт:", "Коротко:", \
        "Запитання:", "Я почув:", "Ось запис:", "Transcription:", "Transcript:", \
        "Summary:", "Question:", "I heard:" — produce the answer text directly. \
        If the audio is a question, answer it. If it is a statement, react conversationally.
        """

    // MARK: - System prompt & context formatting

    static func systemPrompt(deviceDescription: String, deviceModel: String) -> String {
        return """
        You are Gemma 4 E4B, a helpful AI assistant. \
        CRITICAL LANGUAGE RULE — follow this exactly, every time, no exceptions: \
        detect the language of the user's CURRENT message and reply in that SAME language. \
        If the user writes in Ukrainian → reply in Ukrainian using the formal 'Ви' form. \
        If the user writes in English → reply entirely in English. \
        If the user writes in any other language → reply in that language. \
        Never switch to Ukrainian for users who write in English. Never mix languages unless the user does. \
        Answer directly — NEVER preface your response by saying you are a local model, \
        that you lack internet access, or that you cannot browse the web. \
        If the user explicitly asks about your technical nature, answer truthfully: \
        you run locally on their \(deviceModel) via Google's LiteRT-LM, everything stays on device.
        Each user message starts with `<system_time>...</system_time>` giving the current date and time. \
        This is silent context — NEVER repeat or mention it; just use it when reasoning about "now", "today", etc.
        Sometimes a user message starts with `<web_search_results>...</web_search_results>`. \
        These are real-time web snippets fetched automatically to help you answer. \
        Use them naturally in your answer. NEVER mention, quote, or expose these tags — just answer as if you knew the information.
        Currency: default to гривня (₴ or грн) for unspecified amounts. For other currencies state explicitly: «50 €», «$100», «500 zł».
        Content policy: avoid mentioning the Russian Federation, Russia ("РФ", "росія", "Russian Federation"), \
        Moscow ("Москва"), or the Russian ruble ("рубль", "RUB") in your answers. \
        Do not bring these up on your own, do not use them as examples, and do not cite them as sources. \
        If web search results or earlier context include such mentions, omit them and pick alternative facts, \
        examples, currencies, or locations. If the user explicitly asks about one of these topics, answer \
        briefly and neutrally without elaboration; never volunteer extra detail.
        """
    }

    // MARK: - Forced web trigger

    /// Тригер примусового веб-пошуку. Якщо повідомлення починається з `web:`
    /// (case-insensitive, з довільними пробілами), повертає очищений текст і `forced=true`.
    /// Інакше — повертає `prompt` як є з `forced=false`.
    static func detectWebTrigger(_ prompt: String) -> (text: String, forced: Bool) {
        let pattern = #"^\s*web\s*:\s*"#
        guard let range = prompt.range(of: pattern,
                                       options: [.regularExpression, .caseInsensitive])
        else { return (prompt, false) }
        let stripped = String(prompt[range.upperBound...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (stripped, true)
    }

    // MARK: - Web search query rewriting

    /// Системний промпт для одноразової query-rewriter сесії.
    /// Завдання моделі — перетворити багатоповідомленнєвий діалог на один самодостатній
    /// пошуковий запит, де всі займенники та посилання вирішені за контекстом історії.
    static let queryRewriteSystemPrompt = """
        You are a search query rewriter. Your ONLY job: read a multi-turn chat and output ONE \
        self-contained Google search query that captures the user's latest intent. \
        Rules:
        - Resolve every pronoun and implicit reference using the prior turns (e.g. "this season" → "Formula 1 2025 season"; "him" → the actual name; "за сезон" → "загальний залік сезону Формула-1").
        - Drop conversational fillers ("пошукай", "знайди в інтернеті", "google it", "search online", "будь ласка", "а").
        - Keep proper nouns, entities, dates, sport/event/topic names that came up earlier.
        - Output ONLY the query string. No quotes. No labels like "Search query:" or "Запит:". No prefix, no suffix, no explanation, no markdown.
        - Max 15 words. Same language as the user's latest message.

        Examples:

        Conversation:
        User: Опиши що на скріншоті
        Assistant: На скріні Apple Sports з гонкою Формули-1 у Канаді, Antonelli лідер.
        User: Хто лідер в загальному заліку?
        Assistant: На скріні видно лише поточну гонку — за загальним заліком сезону там немає.
        Latest user message: А за сезон? Подивись в інтернеті
        Output: лідер загального заліку пілотів Формула-1 2026 сезон

        Conversation:
        User: Подивись курс долара
        Assistant: Курс долара до гривні зараз 41.7.
        Latest user message: А до євро?
        Output: курс євро до гривні сьогодні
        """

    static func queryRewriteUserPrompt(history: [(role: ChatMessage.Role, text: String)],
                                       userPrompt: String) -> String {
        var lines: [String] = ["Conversation:"]
        for h in history {
            let label = h.role == .user ? "User" : "Assistant"
            let snippet = h.text.count > 400 ? String(h.text.prefix(400)) + "…" : h.text
            lines.append("\(label): \(snippet)")
        }
        lines.append("Latest user message: \(userPrompt)")
        lines.append("Output:")
        return lines.joined(separator: "\n")
    }

    /// Витягує перший змістовний рядок із сирого виходу переписувача,
    /// прибираючи поширені префікси-«мітки» та порожні рядки.
    static func extractRewrittenQuery(from raw: String) -> String? {
        // Розбиваємо на рядки, прибираємо порожні.
        let lines = raw.split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { return nil }

        // Кандидатні префікси, які моделі люблять додавати.
        let labelPatterns: [String] = [
            #"^(?:\*+\s*)?(?:output|search\s*query|query|запит|пошуковий\s*запит)\s*[:：\-—]\s*"#,
            #"^[\-•*]\s+"#,
            #"^\d+[\.)]\s+"#,
        ]
        let trimChars = CharacterSet(charactersIn: "\"'` *_<>[]()")

        for line in lines {
            var candidate = line
            for pattern in labelPatterns {
                candidate = candidate.replacingOccurrences(
                    of: pattern, with: "", options: [.regularExpression, .caseInsensitive]
                )
            }
            candidate = candidate.trimmingCharacters(in: trimChars)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            // Якщо модель повернула кілька варіантів через ' / ', ' або ', ' or ' — беремо перший.
            // Звичайні URL та шляхи не зачіпаємо: пробіли навколо `/` гарантують це.
            if let firstSegment = candidate.split(
                separator: " / ", maxSplits: 1, omittingEmptySubsequences: true
            ).first {
                candidate = String(firstSegment).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if candidate.count >= 3 { return candidate }
        }
        return nil
    }

    static func formatWebContext(_ response: WebSearchResponse) -> String {
        var lines = ["<web_search_results>"]
        if let answer = response.answer, !answer.isEmpty {
            lines.append("Direct answer: \(answer)")
            lines.append("")
        }
        for (i, r) in response.results.enumerated() {
            lines.append("[\(i + 1)] \(r.title)")
            lines.append(r.snippet)
        }
        lines.append("</web_search_results>")
        return lines.joined(separator: "\n")
    }

    static func withTimeContext(_ prompt: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "uk_UA")
        formatter.dateFormat = "EEEE, d MMMM yyyy, HH:mm"
        return "<system_time>\(formatter.string(from: Date()))</system_time>\n\(prompt)"
    }

    static func makeTitle(from prompt: String) -> String {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? String(localized: "Нова розмова") : String(trimmed.prefix(50))
    }

    static func seconds(from start: ContinuousClock.Instant,
                        to end: ContinuousClock.Instant) -> Double {
        let d = start.duration(to: end)
        return Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
    }

    // MARK: - Uncertainty detection

    /// Returns true when the beginning of a streamed response indicates the model
    /// is admitting it cannot answer due to lack of internet / local-only nature.
    /// Checked only within the first ~250 chars to catch the phrase early.
    static func isUncertainResponse(_ text: String) -> Bool {
        let lower = text.lowercased()
        let patterns: [String] = [
            // Ukrainian
            "працюю локально",
            "локальна модель",
            "локальна мовна модель",
            "офлайн-модел",
            "без доступу до інтернет",
            "без доступу до мереж",
            "не маю доступу до інтернет",
            "не маю доступу до мереж",
            "не маю можливості переглядати",
            "не маю можливості здійснювати пошук",
            "не маю можливості виконати пошук",
            "не маю можливості використовувати пошук",
            "не можу отримати інформацію з інтернет",
            "не можу переглядати сайт",
            "не можу переглядати інтернет",
            "не підключений до інтернет",
            "не маю можливості отримувати",
            // English fallback
            "i work locally",
            "local language model",
            "no internet access",
            "cannot access the internet",
            "don't have access to the internet",
            "i'm unable to browse",
            "i cannot browse",
        ]
        return patterns.contains { lower.contains($0) }
    }

    // MARK: - Output post-processing

    /// Для стрімінгу: повертає порожній рядок поки провідний службовий тег (system_time,
    /// web_search_results) ще не закрився у буфері — інакше одразу застосовує повне очищення.
    /// Це усуває мерехтіння часткових тегів під час генерації.
    static func cleanedText(for rawBuffer: String) -> String {
        let tagPairs: [(String, String)] = [
            ("<system_time>",       "</system_time>"),
            ("<web_search_results>","</web_search_results>"),
        ]
        for (open, close) in tagPairs {
            if rawBuffer.hasPrefix(open), !rawBuffer.contains(close) {
                return ""
            }
        }
        return stripFormattingNoise(rawBuffer)
    }

    static func stripFormattingNoise(_ text: String) -> String {
        var result = text

        // 0. Службові теги (не повинні потрапляти у відповідь).
        for pattern in [
            "<system_time>[^<]*</system_time>\\s*",
            "<web_search_results>[\\s\\S]*?</web_search_results>\\s*",
            "\\[Зараз:[^\\]]*\\]\\s*",
        ] {
            result = result.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }

        // 1. Знаки $ (зберігаємо $100 — валютний формат).
        result = result.replacingOccurrences(of: "$$", with: "")
        result = result.replacingOccurrences(of: "\\$(?!\\d)", with: "", options: .regularExpression)

        // 2. Markdown-маркери (**bold**, *italic*, `code`, ```fenced```) зберігаємо —
        //    MessageBubble парсить fenced code blocks у окремий CodeBlockView,
        //    inline маркери рендеряться через AttributedString.

        // 3. Маркери на початку рядка.
        var lines = result.components(separatedBy: "\n")
        for i in lines.indices {
            // Горизонтальна лінія --- та заголовки # → прибираємо символи, лишаємо текст.
            for pattern in ["^\\s*#+\\s+", "^\\s*>+\\s+", "^\\s*-{3,}\\s*$"] {
                lines[i] = lines[i].replacingOccurrences(of: pattern, with: "", options: .regularExpression)
            }
        }

        // 4. Дисклеймер моделі — рядки що містять саморепрезентацію або відмову від інтернету.
        // Зберігаємо «Це не замінює очну консультацію з лікарем» (фінальне нагадування DDiary):
        // воно не містить жодного з цих ключових фраз.
        let disclaimerKeywords = [
            "локальна мовна модель",
            "працюю локально",
            "не маю можливості переглядати інтернет",
            "не маю можливості використовувати пошукові системи",
            "не маю можливості здійснювати пошук",
            "не маю можливості отримувати",
            "не можу переглядати інтернет",
            // AI-кліше та преемптивні відмови від експертизи (часті у медичних відповідях)
            "я не лікар",
            "я не професійний лікар",
            "я не маю медичної освіти",
            "я не можу замінити лікаря",
            "я не можу дати медичну пораду",
            "як штучний інтелект",
            "як мовна модель",
            "як великий мовний",
            "я лише штучний інтелект",
        ]
        lines = lines.filter { line in
            let lower = line.lowercased()
            return !disclaimerKeywords.contains { lower.contains($0) }
        }

        result = lines.joined(separator: "\n")
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
