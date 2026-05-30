//
//  HomeView.swift
//  TestForAIDDairy
//

import SwiftUI

/// Стартове view (центр NavigationSplitView), коли жодну розмову не відкрито.
/// Пояснює користувачу що це за модель, як її використовувати й де налаштувати інтернет.
struct HomeView: View {
    let onOpenConversations: () -> Void

    @State private var showSettings = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                aboutCard
                featuresCard
                internetCard
                temperatureCard
                privacyCard
            }
            .padding(20)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gear")
                }
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 14) {
           
            VStack(alignment: .leading, spacing: 4) {
                Text("Локальний AI на пристрої")
                    .font(.headline)
                Text("Gemma 4 E4B • LiteRT-LM")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    // MARK: - Cards

    private var aboutCard: some View {
        card(title: "Про модель", icon: "info.circle") {
            Text("Gemma 4 E4B — мовна модель від Google, що працює локально на вашому iPhone через LiteRT-LM. Файл моделі ≈ 3.7 ГБ запакований у застосунок і запускається на GPU.")
        }
    }

    private var featuresCard: some View {
        card(title: "Що вміє", icon: "sparkles") {
            VStack(alignment: .leading, spacing: 6) {
                featureRow(icon: "text.bubble", text: "Текстовий чат українською")
                featureRow(icon: "mic", text: "Голосові запитання (локальна транскрипція + аудіо в модель)")
                featureRow(icon: "photo.on.rectangle", text: "Аналіз зображень із галереї та з камери")
                featureRow(icon: "globe", text: "Веб-пошук для актуалізації даних (за потреби)")
            }
        }
    }

    private var internetCard: some View {
        card(title: "Інтернет (опційно)", icon: "globe") {
            VStack(alignment: .leading, spacing: 8) {
                Text("За замовчуванням модель працює офлайн. Щоб вмикався веб-пошук (курси валют, погода, свіжі новини, тощо):")
                bulletText("Відкрийте **Налаштування**.")
                bulletText("Оберіть **Tavily** (1 000 безкоштовних запитів/міс.) або **інший сервіс**.")
                bulletText("Зареєструйтесь Tavily або в одному з існуючих пошукових сервісів, отримайте API-ключ")
                bulletText("Вставте API-ключ у форму в **Налаштуваннях** і функція пошуку готова до використання моделлю.")

                Divider().padding(.vertical, 2)

                Text("**Примусовий пошук.** Почніть повідомлення з **`Web:`** — модель завжди розпочне готувати відповідь з інтернету. Текст після `Web:` стає запитом (з урахуванням контексту попередніх повідомлень).")
                bulletText("**Приклад:** `Web: Яка погода сьогодні у Львові?`")
                    .font(.caption2)
            }
        }
    }

    private var temperatureCard: some View {
        card(title: "Параметри генерації", icon: "thermometer.variable") {
            VStack(alignment: .leading, spacing: 8) {
                Text("**Температура** керує креативністю відповідей:")
                bulletText("**Низька (0.0–0.4)** - точні, передбачувані відповіді. Добре для фактів.")
                bulletText("**Середня (0.5–0.8)** - баланс. Значення за замовчуванням 0.7.")
                bulletText("**Висока (0.9–1.5)** - варіативні, творчі відповіді. Можливі неточності.")
                Text("**Top-P** - модель враховує лише ті токени, сумарна ймовірність яких ≤ P. Менше значення = вужчий вибір. За замовчуванням 0.95.")
                Text("**Top-K** - кількість токенів-кандидатів на кожному кроці. Менше = суворіший відбір. За замовчуванням 40.")
                Text("**Max Tokens** - максимальна довжина контексту (ваш запит + відповідь моделі). Більше = довші відповіді, але більше місця займає в пам'яті. За замовчуванням 4096. Потребує перезапуску моделі.")
                Text("Всі параметри змінюються в **Налаштуваннях**.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var privacyCard: some View {
        card(title: "Приватність", icon: "lock.shield") {
            Text("Усе спілкування з моделлю відбувається на пристрої — будь-які данні не передається на сервери Apple, Google чи розробника. Виняток — веб-пошук, якщо ви його ввімкнули: йде лише ваш запит, який потрапляє на Tavily або на обраний вами сервіс.")
        }
    }

    private var openSettingsButton: some View {
        Button {
            showSettings = true
        } label: {
            Label("Відкрити налаштування", systemImage: "gear")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }

    private var sideMenuHint: some View {
        Button(action: onOpenConversations) {
            HStack(spacing: 8) {
                Image(systemName: "sidebar.left")
                Text("Відкрити список розмов")
                    .font(.footnote)
            }
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.top, 4)
    }

    // MARK: - Helpers

    private func card<Content: View>(
        title: LocalizedStringKey,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.headline)
            content()
                .font(.callout)
                .foregroundStyle(.primary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func featureRow(icon: String, text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .frame(width: 22)
                .foregroundStyle(.tint)
            Text(text)
        }
    }

    private func bulletText(_ markdown: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•")
            Text(markdown)
            Spacer(minLength: 0)
        }
    }
}
