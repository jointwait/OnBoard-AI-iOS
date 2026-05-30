//
//  TestForAIDDairyApp.swift
//  TestForAIDDairy
//
//  Created by Anatolii Kvasov on 20.05.2026.
//

import SwiftUI
import SwiftData

@main
struct TestForAIDDairyApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [Conversation.self, ChatMessage.self])
    }
}
