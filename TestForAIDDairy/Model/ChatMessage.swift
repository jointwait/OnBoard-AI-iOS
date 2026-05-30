//
//  ChatMessage.swift
//  TestForAIDDairy
//
//  Created by Anatolii Kvasov on 21.05.2026.
//

import Foundation
import SwiftData


@Model
final class ChatMessage {
    @Attribute(.unique) var id: UUID
    var role: Role
    var text: String
    var hasImage: Bool
    var hasAudio: Bool = false
    var createdAt: Date

    // Метрики продуктивності — заповнюються лише для .assistant.
    var ttftSeconds: Double?
    var decodeTokenCount: Int?
    var prefillTokenCount: Int?
    var decodeTokensPerSecond: Double?
    var prefillTokensPerSecond: Double?

    var usedWebSearch: Bool = false

    var conversation: Conversation?

    enum Role: String, Codable {
        case user, assistant
    }

    init(role: Role, text: String, hasImage: Bool = false, hasAudio: Bool = false) {
        self.id = UUID()
        self.role = role
        self.text = text
        self.hasImage = hasImage
        self.hasAudio = hasAudio
        self.createdAt = Date()
    }

    /// Зручний доступ до метрик одним struct-ом для UI.
    var stats: GenerationStats? {
        guard let ttftSeconds, let decodeTokenCount, let prefillTokenCount,
              let decodeTokensPerSecond, let prefillTokensPerSecond else {
            return nil
        }
        return GenerationStats(
            timeToFirstTokenSec: ttftSeconds,
            decodeTokenCount: decodeTokenCount,
            prefillTokenCount: prefillTokenCount,
            decodeTokensPerSecond: decodeTokensPerSecond,
            prefillTokensPerSecond: prefillTokensPerSecond
        )
    }
}


