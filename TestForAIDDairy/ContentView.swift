//
//  ContentView.swift
//  TestForAIDDairy
//
//  Created by Anatolii Kvasov on 20.05.2026.
//

import SwiftUI

import SwiftData
import LiteRTLM

struct ContentView: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Conversation.updatedAt, order: .reverse) private var conversations: [Conversation]

    @State private var llmManager = LLMManager()
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    @State private var preferredCompactColumn: NavigationSplitViewColumn = .detail

    /// Нижній поріг номінальної RAM пристрою (у GiB). iOS репортить ~5.6 GiB на
    /// «6 ГБ»-моделях (частина іде під ядро), тому ставимо 5.5, щоб не зачепити їх.
    private static let minimumRequiredMemoryGiB: Double = 5.5

    private static var hasEnoughMemory: Bool {
        let bytes = ProcessInfo.processInfo.physicalMemory
        let giB = Double(bytes) / (1024 * 1024 * 1024)
        return giB >= minimumRequiredMemoryGiB
    }

    var body: some View {
        if Self.hasEnoughMemory {
            mainContent
        } else {
            UnsupportedDeviceView()
        }
    }

    private var mainContent: some View {
        NavigationSplitView(columnVisibility: $columnVisibility,
                            preferredCompactColumn: $preferredCompactColumn) {
            ConversationListView(
                conversations: conversations,
                llmManager: llmManager,
                onClose: {
                    llmManager.exitToHome()
                    preferredCompactColumn = .detail
                }
            )
            .navigationSplitViewColumnWidth(min: 220, ideal: 280)
        } detail: {
            if llmManager.currentConversation != nil {
                ChatView(llmManager: llmManager)
            } else {
                NavigationStack {
                    HomeView(onOpenConversations: { preferredCompactColumn = .sidebar })
                }
            }
        }
        .task {
            llmManager.setModelContext(modelContext)
            await llmManager.loadModel()
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                // Якщо модель була вивантажена за час неактивності — підвантажити.
                Task { await llmManager.resumeIfNeeded() }
            case .background:
                // iOS дає лише ~30 с фонової роботи, тож вивантажуємо одразу,
                // щоб не тримати ~4 ГБ моделі у пам'яті, поки застосунок неактивний.
                llmManager.unloadModel()
            case .inactive:
                break
            @unknown default:
                break
            }
        }
    }
}

/// Повноекранний guard-екран, що заміщує UI на пристроях із недостатнім обсягом RAM.
/// Модель не завантажується, у моделі-менеджер не передається контекст — нічого
/// важкого не відбувається, користувач лише читає попередження.
private struct UnsupportedDeviceView: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle.fill")
                .resizable()
                .scaledToFit()
                .frame(width: 72, height: 72)
                .foregroundStyle(.orange)

            Text("Пристрій не підтримується")
                .font(.title2.bold())
                .multilineTextAlignment(.center)

            Text("На цьому iPhone менше 6 ГБ оперативної пам’яті. Модель Gemma 4 E4B потребує значних ресурсів і на цьому пристрої може працювати нестабільно: спричиняти перезавантаження або шкодити батареї.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            Text("Щоб зберегти працездатність вашого iPhone, видаліть застосунок.")
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }
}
