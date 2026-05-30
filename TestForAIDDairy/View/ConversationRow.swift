//
//  ConversationRow.swift
//  TestForAIDDairy
//
//  Created by Anatolii Kvasov on 22.05.2026.
//

import SwiftUI


struct ConversationRow: View {
    let conversation: Conversation

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(conversation.title)
                .lineLimit(1)
            Text(conversation.updatedAt.formatted(.relative(presentation: .named)))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}
