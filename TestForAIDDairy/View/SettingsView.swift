//
//  SettingsView.swift
//  TestForAIDDairy
//

import SwiftUI
import SwiftData

private enum SearchProvider: String, CaseIterable {
    case tavily
    case custom

    var displayName: LocalizedStringKey {
        switch self {
        case .tavily: return "Tavily"
        case .custom: return "Інший сервіс"
        }
    }

    var registrationURL: URL? {
        switch self {
        case .tavily: return URL(string: "https://app.tavily.com/home")
        case .custom: return nil
        }
    }
}

struct SettingsView: View {
    var onClearAll: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query private var conversations: [Conversation]

    @AppStorage("searchProvider") private var providerRaw: String = SearchProvider.tavily.rawValue
    @AppStorage("tavilyAPIKey") private var tavilyKey: String = ""
    @AppStorage("customSearchURL") private var customURL: String = ""
    @AppStorage("customSearchAPIKey") private var customKey: String = ""
    @AppStorage("samplerTemperature") private var temperature: Double = 0.7
    @AppStorage("ddiaryTemperature") private var ddiaryTemperature: Double = 0.4
    @AppStorage("samplerTopK") private var topK: Int = 40
    @AppStorage("samplerTopP") private var topP: Double = 0.95
    @AppStorage("maxNumTokens") private var maxNumTokens: Int = 4096

    @State private var isKeyVisible = false
    @State private var storeSize: Int64 = -1
    @State private var showClearConfirm = false

    private var provider: SearchProvider {
        SearchProvider(rawValue: providerRaw) ?? .tavily
    }

    private var activeKey: String {
        provider == .tavily ? tavilyKey : customKey
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Пошуковий сервіс") {
                    Picker("", selection: $providerRaw) {
                        ForEach(SearchProvider.allCases, id: \.rawValue) { p in
                            Text(p.displayName).tag(p.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

                    if let regURL = provider.registrationURL {
                        Link(destination: regURL) {
                            Label("Зареєструватись і отримати ключ", systemImage: "safari")
                        }
                    }
                }

                if provider == .custom {
                    Section {
                        TextField("https://api.example.com/search", text: $customURL)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .keyboardType(.URL)
                    } header: {
                        Text("URL сервісу")
                    }
                }

                Section {
                    HStack {
                        Group {
                            if isKeyVisible {
                                TextField("Введіть API-ключ...", text: keyBinding)
                            } else {
                                SecureField("Введіть API-ключ...", text: keyBinding)
                            }
                        }
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)

                        Button {
                            isKeyVisible.toggle()
                        } label: {
                            Image(systemName: isKeyVisible ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("API-ключ")
                } footer: {
                    if provider == .tavily {
                        Text("Безкоштовно: 1 000 запитів/міс.")
                    }
                }

                Section("Статус веб-пошуку") {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(activeKey.isEmpty ? Color.red : Color.green)
                            .frame(width: 8, height: 8)
                        if activeKey.isEmpty {
                            Text("Вимкнено (ключ не задано)").font(.subheadline)
                        } else {
                            Text("Активний").font(.subheadline)
                        }
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Температура")
                            Spacer()
                            Text(String(format: "%.1f", temperature))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $temperature, in: 0.0...1.5, step: 0.1) {
                            Text("Температура")
                        } minimumValueLabel: {
                            Text("0").font(.caption2)
                        } maximumValueLabel: {
                            Text("1.5").font(.caption2)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("DDiary температура")
                            Spacer()
                            Text(String(format: "%.1f", ddiaryTemperature))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $ddiaryTemperature, in: 0.0...1.0, step: 0.1) {
                            Text("DDiary температура")
                        } minimumValueLabel: {
                            Text("0").font(.caption2)
                        } maximumValueLabel: {
                            Text("1").font(.caption2)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Top-P")
                            Spacer()
                            Text(String(format: "%.2f", topP))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $topP, in: 0.0...1.0, step: 0.01) {
                            Text("Top-P")
                        } minimumValueLabel: {
                            Text("0").font(.caption2)
                        } maximumValueLabel: {
                            Text("1").font(.caption2)
                        }
                    }

                    Stepper(value: $topK, in: 1...100) {
                        HStack {
                            Text("Top-K")
                            Spacer()
                            Text("\(topK)")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }

                    Stepper(value: $maxNumTokens, in: 512...8192, step: 512) {
                        HStack {
                            Text("Max Tokens")
                            Spacer()
                            Text("\(maxNumTokens)")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Параметри генерації")
                } footer: {
                    Text("Зміни застосовуються з наступної розмови. DDiary температура використовується автоматично коли в розмові активовано медичну роль (запит з префіксом «DDiary»). Max Tokens — максимальна довжина контексту (потребує перезапуску моделі).")
                }
                Section("Дані застосунку") {
                    HStack {
                        Text("Збережено розмов")
                        Spacer()
                        Text("\(conversations.count)")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    HStack {
                        Text("Поточний розмір даних")
                        Spacer()
                        if storeSize < 0 {
                            ProgressView().scaleEffect(0.75)
                        } else {
                            Text(ByteCountFormatter.string(fromByteCount: storeSize, countStyle: .file))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    Button(role: .destructive) {
                        showClearConfirm = true
                    } label: {
                        Label("Видалити всі розмови", systemImage: "trash")
                    }
                    .disabled(conversations.isEmpty)
                }
            }
            .navigationTitle("Налаштування")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                storeSize = await calculateStoreSize()
            }
            .alert("Видалити всі розмови?", isPresented: $showClearConfirm) {
                Button("Видалити", role: .destructive) {
                    for conv in conversations { modelContext.delete(conv) }
                    try? modelContext.save()
                    onClearAll?()
                    storeSize = -1
                    Task { storeSize = await calculateStoreSize() }
                }
                Button("Скасувати", role: .cancel) { }
            } message: {
                Text("Ви видаляєте всі данні назавжди. Відновлення буде не можливе.")
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }

    private var keyBinding: Binding<String> {
        provider == .tavily ? $tavilyKey : $customKey
    }

    private func calculateStoreSize() async -> Int64 {
        await Task.detached(priority: .utility) {
            let fm = FileManager.default
            guard let appSupport = fm.urls(for: .applicationSupportDirectory,
                                           in: .userDomainMask).first else { return 0 }
            guard let enumerator = fm.enumerator(
                at: appSupport,
                includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) else { return 0 }
            var total: Int64 = 0
            while let url = enumerator.nextObject() as? URL {
                guard let rv = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                      rv.isRegularFile == true,
                      let size = rv.fileSize else { continue }
                total += Int64(size)
            }
            return total
        }.value
    }
}
