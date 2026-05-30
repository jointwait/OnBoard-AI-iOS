//
//  ChatView.swift
//  TestForAIDDairy
//
//  Created by Anatolii Kvasov on 22.05.2026.
//

import SwiftUI
import PhotosUI


struct ChatView: View {
    let llmManager: LLMManager
    @State private var prompt: String = ""
    @State private var selectedItem: PhotosPickerItem?
    @State private var selectedImageData: Data?
    @State private var showSettings = false
    @State private var audioRecorder = AudioRecorder()
    @State private var recordedAudioURL: URL?
    @State private var audioError: String?
    @State private var isKeyboardVisible: Bool = false
    @State private var showCamera: Bool = false
    @State private var showPhotosPicker: Bool = false
    @FocusState private var isInputFocused: Bool

    var body: some View {
        VStack(spacing: 12) {
            chatHistory

            if llmManager.isSearching {
                webSearchIndicator
            }

            if let data = selectedImageData, let uiImage = UIImage(data: data) {
                imagePreview(uiImage: uiImage)
            }

            if audioRecorder.isRecording {
                recordingIndicator
            } else if recordedAudioURL != nil {
                audioPreview
            }

            if let audioError {
                Text(audioError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            inputBar
        }
        .padding()
        .navigationTitle(llmManager.currentConversation?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(modelStatusColor)
                        .frame(width: 8, height: 8)
                    Text(LocalizedStringKey(modelStatusText))
                        .font(.caption2)
                        .foregroundColor(.gray)
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(onClearAll: { llmManager.resetActiveConversation() })
        }
        .onChange(of: selectedItem) { _, newItem in
            Task { await loadImage(from: newItem) }
        }
        .onChange(of: selectedImageData) { _, newData in
            // Спрацьовує і для камери, і для галереї — підказуємо дефолтний prompt.
            if newData != nil, prompt.isEmpty {
                prompt = String(localized: "Що на зображенні?")
            }
        }
        // Слухаємо реальну видимість клавіатури — @FocusState не завжди достовірний
        // для багаторядкового TextField (`axis: .vertical`).
        .task {
            for await _ in NotificationCenter.default.notifications(named: UIResponder.keyboardWillShowNotification) {
                isKeyboardVisible = true
            }
        }
        .task {
            for await _ in NotificationCenter.default.notifications(named: UIResponder.keyboardWillHideNotification) {
                isKeyboardVisible = false
            }
        }
    }

    private var chatHistory: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    let sortedMessages = (llmManager.currentConversation?.messages ?? [])
                        .sorted { $0.createdAt < $1.createdAt }

                    if sortedMessages.isEmpty {
                        Text("Очікую Ваші запитання...")
                            .foregroundColor(.gray)
                            .font(.caption)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 40)
                    }
                    ForEach(sortedMessages) { message in
                        MessageBubble(message: message)
                            .id(message.id)
                    }
                }
                .padding(.vertical, 8)
            }
            // Початкова позиція скрола — біля низу.
            .defaultScrollAnchor(.bottom)
            .onChange(of: lastMessageText) { _, _ in
                scrollToLast(proxy, animated: true)
            }
            .onChange(of: llmManager.currentConversation?.messages.count) { _, _ in
                scrollToLast(proxy, animated: true)
            }
            .task(id: llmManager.currentConversation?.id) {
                try? await Task.sleep(for: .milliseconds(50))
                scrollToLast(proxy, animated: false)
                try? await Task.sleep(for: .milliseconds(200))
                scrollToLast(proxy, animated: false)
            }
        }
    }

    private var lastMessageText: String? {
        llmManager.currentConversation?.messages
            .sorted { $0.createdAt < $1.createdAt }
            .last?
            .text
    }

    private func scrollToLast(_ proxy: ScrollViewProxy, animated: Bool) {
        let sorted = (llmManager.currentConversation?.messages ?? [])
            .sorted { $0.createdAt < $1.createdAt }
        guard let lastId = sorted.last?.id else { return }
        if animated {
            withAnimation(.easeOut(duration: 0.15)) {
                proxy.scrollTo(lastId, anchor: .bottom)
            }
        } else {
            proxy.scrollTo(lastId, anchor: .bottom)
        }
    }

    private func imagePreview(uiImage: UIImage) -> some View {
        HStack {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 80)
                .cornerRadius(8)
            Spacer()
            Button {
                selectedItem = nil
                selectedImageData = nil
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundColor(.gray)
            }
        }
    }

    private var webSearchIndicator: some View {
        HStack(spacing: 6) {
            ProgressView()
                .scaleEffect(0.75)
            Text("Шукаю в мережі…")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    private var recordingIndicator: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(Color.red)
                .frame(width: 10, height: 10)
                .opacity(0.9)
            Text("Йде запис…")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Стоп") {
                let url = audioRecorder.stop()
                recordedAudioURL = url
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 4)
    }

    private var audioPreview: some View {
        HStack(spacing: 8) {
            Image(systemName: "waveform")
                .font(.title3)
                .foregroundStyle(Color.accentColor)
            Text("Запис готовий")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                audioRecorder.discard()
                recordedAudioURL = nil
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundColor(.gray)
            }
        }
        .padding(.horizontal, 4)
    }

    private var inputBar: some View {
        HStack {
            Menu {
                Button {
                    showCamera = true
                } label: {
                    Label("Зробити фото", systemImage: "camera")
                }
                .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))

                Button {
                    showPhotosPicker = true
                } label: {
                    Label("З галереї", systemImage: "photo.on.rectangle")
                }
            } label: {
                Image(systemName: "paperclip")
                    .font(.title3)
            }
            .disabled(!llmManager.isReady || llmManager.isGenerating || audioRecorder.isRecording)
            .photosPicker(isPresented: $showPhotosPicker,
                          selection: $selectedItem,
                          matching: .images,
                          photoLibrary: .shared())
            .sheet(isPresented: $showCamera) {
                CameraPicker(imageData: $selectedImageData)
                    .ignoresSafeArea()
            }

            TextField(LocalizedStringKey(inputPlaceholder), text: $prompt, axis: .vertical)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .lineLimit(1...5)
                // Дозволяємо тап навіть коли модель вивантажена — щоб завантажити її
                .disabled(llmManager.isGenerating || llmManager.isLoading)
                .focused($isInputFocused)
                .onChange(of: isInputFocused) { _, focused in
                    guard focused, !llmManager.isReady, !llmManager.isLoading else { return }
                    Task { await llmManager.resumeIfNeeded() }
                }

            if isKeyboardVisible {
                Button {
                    isInputFocused = false
                    // Резервний шлях, якщо @FocusState не зчитався: ховаємо клавіатуру вручну.
                    UIApplication.shared.sendAction(
                        #selector(UIResponder.resignFirstResponder),
                        to: nil, from: nil, for: nil
                    )
                } label: {
                    Image(systemName: "keyboard.chevron.compact.down")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }

            Button(action: toggleRecording) {
                Image(systemName: audioRecorder.isRecording ? "mic.fill" : "mic")
                    .font(.title3)
                    .foregroundStyle(audioRecorder.isRecording ? .red : .accentColor)
            }
            .disabled(!llmManager.isReady || llmManager.isGenerating)

            Button(action: send) {
                if llmManager.isGenerating {
                    ProgressView()
                } else {
                    Image(systemName: "paperplane.fill")
                }
            }
            .disabled(!canSend)
        }
    }

    private var inputPlaceholder: String {
        if llmManager.isLoading { return "Завантажую модель…" }
        if !llmManager.isReady  { return "Торкніться для завантаження…" }
        return "Введіть запит..."
    }

    private var modelStatusText: String {
        if llmManager.isLoading { return "Завантаження…" }
        if llmManager.isReady   { return "Готова" }
        return "Вимкнена"
    }

    private var modelStatusColor: Color {
        if llmManager.isLoading { return .orange }
        if llmManager.isReady   { return .green }
        return .red
    }

    private var canSend: Bool {
        guard llmManager.isReady, !llmManager.isGenerating, !audioRecorder.isRecording else { return false }
        return !prompt.isEmpty || selectedImageData != nil || recordedAudioURL != nil
    }

    private func send() {
        isInputFocused = false
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)

        let imageData = selectedImageData
        let audioURL = recordedAudioURL
        let userPrompt = prompt

        let finalPrompt: String
        if !userPrompt.isEmpty {
            finalPrompt = userPrompt
        } else if imageData != nil {
            finalPrompt = String(localized: "Що на зображенні?")
        } else {
            finalPrompt = ""
        }

        prompt = ""
        selectedItem = nil
        selectedImageData = nil
        recordedAudioURL = nil
        audioError = nil

        Task {
            if let audioURL {
                await llmManager.generateResponse(prompt: finalPrompt, audioURL: audioURL)
                try? FileManager.default.removeItem(at: audioURL)
            } else if let imageData {
                await llmManager.generateResponse(prompt: finalPrompt, imageData: imageData)
            } else {
                await llmManager.generateResponse(prompt: finalPrompt)
            }
        }
    }

    private func toggleRecording() {
        audioError = nil
        if audioRecorder.isRecording {
            recordedAudioURL = audioRecorder.stop()
            return
        }
        // Якщо вже є попередній запис — викинути перед новим
        if recordedAudioURL != nil {
            audioRecorder.discard()
            recordedAudioURL = nil
        }
        Task {
            do {
                try await audioRecorder.start()
            } catch {
                audioError = error.localizedDescription
            }
        }
    }

    private func loadImage(from item: PhotosPickerItem?) async {
        guard let item else {
            selectedImageData = nil
            return
        }
        if let data = try? await item.loadTransferable(type: Data.self) {
            selectedImageData = data
        }
    }
}
