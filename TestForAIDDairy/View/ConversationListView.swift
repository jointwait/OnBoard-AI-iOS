//
//  ConversationListView.swift
//  TestForAIDDairy
//
//  Created by Anatolii Kvasov on 22.05.2026.
//

import SwiftUI


// MARK: - Sidebar (Navigation Drawer)
struct ConversationListView: View {
    let conversations: [Conversation]
    let llmManager: LLMManager
    let onClose: () -> Void

    @State private var renamingConversation: Conversation?
    @State private var renameDraft: String = ""
    @State private var conversationToDelete: Conversation?
    @State private var showSettings = false

    var body: some View {
        List(selection: selectionBinding) {
            ForEach(conversations) { conv in
                NavigationLink(value: conv) {
                    ConversationRow(conversation: conv)
                }
                .listRowBackground(Color(uiColor: .systemBackground))
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        requestDelete(conv)
                    } label: {
                        Label("", systemImage: "trash")
                    }
                    Button {
                        renamingConversation = conv
                        renameDraft = conv.title
                    } label: {
                        Label("", systemImage: "pencil")
                    }
                    .tint(.blue)
                }
                .contextMenu {
                    Button {
                        renamingConversation = conv
                        renameDraft = conv.title
                    } label: {
                        Label("", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        requestDelete(conv)
                    } label: {
                        Label("", systemImage: "trash")
                    }
                }
            }
        }
        .navigationTitle("Розмови")
        .overlay {
            if conversations.isEmpty {
                ContentUnavailableView(
                    "Поки що порожньо",
                    systemImage: "bubble.left",
                    description: Text("Натисніть на олівець, щоб створити нову розмову")
                )
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: onClose) {
                    Image(systemName: "chevron.left")
                }
            }
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gear")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await llmManager.startNewConversation() }
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .disabled(llmManager.isGenerating || llmManager.isLoading)
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(onClearAll: { llmManager.resetActiveConversation() })
        }
        .safeAreaInset(edge: .bottom) {
            modelStatusBar
        }
        .alert("Перейменувати розмову", isPresented: renameAlertBinding) {
            TextField("Назва", text: $renameDraft)
            Button("Скасувати", role: .cancel) {
                renamingConversation = nil
            }
            Button("Зберегти") {
                if let conv = renamingConversation {
                    llmManager.renameConversation(conv, to: renameDraft)
                }
                renamingConversation = nil
            }
        }
        .alert("Видалити розмову?", isPresented: deleteAlertBinding) {
            Button("Видалити", role: .destructive) {
                if let conv = conversationToDelete {
                    llmManager.deleteConversation(conv)
                }
                conversationToDelete = nil
            }
            Button("Скасувати", role: .cancel) {
                conversationToDelete = nil
            }
        } message: {
            Text(conversationToDelete?.title ?? "")
        }
    }

    private var modelStatusBar: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(llmManager.isReady ? Color.green : Color.red)
                .frame(width: 8, height: 8)
            Text(llmManager.isReady ? "Модель завантажена" : "Очікуємо завантаження…")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
    }

    private var selectionBinding: Binding<Conversation?> {
        Binding(
            get: { llmManager.currentConversation },
            set: { newValue in
                guard let newValue, newValue.id != llmManager.currentConversation?.id else { return }
                Task { await llmManager.selectConversation(newValue) }
            }
        )
    }

    private func requestDelete(_ conv: Conversation) {
        if conv.messages.isEmpty {
            llmManager.deleteConversation(conv)
        } else {
            conversationToDelete = conv
        }
    }

    private var renameAlertBinding: Binding<Bool> {
        Binding(
            get: { renamingConversation != nil },
            set: { if !$0 { renamingConversation = nil } }
        )
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(
            get: { conversationToDelete != nil },
            set: { if !$0 { conversationToDelete = nil } }
        )
    }
}
