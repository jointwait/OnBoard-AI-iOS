//
//  GenerationStats.swift
//  TestForAIDDairy
//
//  Created by Anatolii Kvasov on 22.05.2026.
//

import Foundation


/// Метрики продуктивності одного циклу генерації.
struct GenerationStats: Equatable {
    let timeToFirstTokenSec: Double
    let decodeTokenCount: Int
    let prefillTokenCount: Int
    let decodeTokensPerSecond: Double
    let prefillTokensPerSecond: Double

    /// Загальний час відповіді: очікування першого токена + час декодування решти.
    var totalTimeSec: Double {
        guard decodeTokensPerSecond > 0 else { return timeToFirstTokenSec }
        return timeToFirstTokenSec + Double(decodeTokenCount) / decodeTokensPerSecond
    }
}
