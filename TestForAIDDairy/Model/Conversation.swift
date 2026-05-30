//
//  Conversation.swift
//  TestForAIDDairy
//
//  Created by Anatolii Kvasov on 22.05.2026.
//

import Foundation
import SwiftData


@Model
final class Conversation {
    @Attribute(.unique) var id: UUID
    var title: String
    var createdAt: Date
    var updatedAt: Date

    @Relationship(deleteRule: .cascade, inverse: \ChatMessage.conversation)
    var messages: [ChatMessage] = []

    init(title: String = String(localized: "Нова розмова")) {
        self.id = UUID()
        self.title = title
        self.createdAt = Date()
        self.updatedAt = Date()
    }
}
