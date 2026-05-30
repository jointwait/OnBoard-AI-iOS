//
//  WebSearchService.swift
//  TestForAIDDairy
//

import Foundation

struct WebSearchResult {
    let title: String
    let snippet: String
    let url: String
}

struct WebSearchResponse {
    let answer: String?
    let results: [WebSearchResult]

    var isEmpty: Bool { (answer == nil || answer!.isEmpty) && results.isEmpty }
}

actor WebSearchService {

    private static let snippetLimit = 400

    func search(_ query: String, maxResults: Int = 3) async throws -> WebSearchResponse {
        let defaults = UserDefaults.standard
        let isCustom = defaults.string(forKey: "searchProvider") == "custom"

        let apiKey: String
        let endpointURL: URL

        if isCustom {
            apiKey = defaults.string(forKey: "customSearchAPIKey") ?? ""
            let rawURL = defaults.string(forKey: "customSearchURL") ?? ""
            guard !apiKey.isEmpty, let parsed = URL(string: rawURL) else {
                throw URLError(.badURL)
            }
            endpointURL = parsed
        } else {
            apiKey = defaults.string(forKey: "tavilyAPIKey") ?? ""
            guard !apiKey.isEmpty else { throw URLError(.userAuthenticationRequired) }
            endpointURL = URL(string: "https://api.tavily.com/search")!
        }

        var request = URLRequest(url: endpointURL, timeoutInterval: 12)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let body = TavilyRequest(
            api_key: apiKey,
            query: query,
            search_depth: "basic",
            include_answer: true,
            max_results: maxResults
        )
        request.httpBody = try JSONEncoder().encode(body)

        print("[WebSearch] Запит: \(query)")
        let (data, response) = try await URLSession.shared.data(for: request)

        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard http.statusCode == 200 else {
            let body = String(data: data, encoding: .utf8) ?? ""
            print("[WebSearch] HTTP \(http.statusCode): \(body)")
            throw URLError(.badServerResponse)
        }

        let decoded = try JSONDecoder().decode(TavilyResponse.self, from: data)

        let results: [WebSearchResult] = (decoded.results ?? []).prefix(maxResults).map { item in
            let raw = item.content
            let snippet = raw.count > Self.snippetLimit
                ? String(raw.prefix(Self.snippetLimit)) + "…"
                : raw
            return WebSearchResult(title: item.title, snippet: snippet, url: item.url)
        }

        print("[WebSearch] answer=\(decoded.answer != nil), results=\(results.count)")
        return WebSearchResponse(answer: decoded.answer, results: results)
    }

    // Keyword heuristic: does this query need web results?
    // NOTE: Time/date queries are excluded — the model already receives current time
    // via <system_time> context injected in withTimeContext().
    static func needsSearch(_ prompt: String) -> Bool {
        let lower = prompt.lowercased()

        // 1. Explicit instructions to search the web
        let explicitSearch = [
            "знайди в інтернеті", "знайди в мережі", "знайди онлайн",
            "пошукай в інтернеті", "пошукай в мережі",
            "загугли", "загуглити", "в інтернеті",
            "search online", "look it up", "find online",
        ]

        // 2. Live data that genuinely changes and the model cannot know
        // ("зараз", "сьогодні" etc. are intentionally excluded — model uses <system_time>)
        let liveData = [
            "курс", "валют", "валюта", "долар", "євро", "гривн", "usd", "eur",
            "погода", "температура", "прогноз",
            "ціна", "вартість", "коштує",
            "акції", "біржа",
            "новини", "новина", "останні новини", "свіжі новини", "що нового",
            "нбу",
            "матч", "рахунок", "результат",
        ]

        // 3. Factual data that genuinely changes over time
        // Static knowledge (definitions, geography, history, science) is intentionally
        // excluded — the model knows it from training data and web search adds no value.
        let factual = [
            "президент", "прем'єр",
        ]

        return explicitSearch.contains { lower.contains($0) }
            || liveData.contains { lower.contains($0) }
            || factual.contains { lower.contains($0) }
    }
}

// MARK: - Tavily API models

private struct TavilyRequest: Encodable {
    let api_key: String
    let query: String
    let search_depth: String
    let include_answer: Bool
    let max_results: Int
}

private struct TavilyResponse: Decodable, Sendable {
    let answer: String?
    let results: [TavilyResult]?

    struct TavilyResult: Decodable, Sendable {
        let title: String
        let url: String
        let content: String
        let score: Double?
    }
}
