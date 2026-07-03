import SwiftUI
import SwiftData

/// The app's front door: a chat thread where the user types or speaks either an expense —
/// "Ramen lunch 1200 yen at Ichiran Shibuya" — or an itinerary plan — "visit Tokyo Tower
/// tomorrow 10am". The assistant words it nicely (Apple Intelligence on supported devices),
/// converts money, and saves to the right list.
struct AssistantChatView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage("preferredCurrency") private var preferredCurrency = "SGD"
    @AppStorage("localCurrency") private var localCurrency = "USD"

    @State private var speech = SpeechRecognizer()
    @State private var inputText = ""
    @State private var isBusy = false
    @State private var showSettings = false
    @State private var messages: [ChatMessage] = [
        ChatMessage(role: .assistant,
                    text: "Hi! Tell me what you spent — “Ramen lunch 1200 yen at Ichiran Shibuya” — or what you're planning — “Visit Tokyo Tower tomorrow 10am” — by text or with the mic. I'll log expenses in your home currency and put plans on your itinerary.")
    ]

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(messages) { message in
                            ChatBubble(message: message)
                                .id(message.id)
                        }
                        if isBusy {
                            HStack {
                                ProgressView()
                                Text("Working…").font(.footnote).foregroundStyle(.secondary)
                                Spacer()
                            }
                            .padding(.horizontal, 4)
                        }
                    }
                    .padding(16)
                }
                .background(Theme.bg)
                .onChange(of: messages.count) {
                    if let last = messages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
            .navigationTitle("Assistant")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Currency settings")
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .safeAreaInset(edge: .bottom) { inputBar }
        }
        .task {
            // Verification hook: `simctl launch … -demoExpense` exercises the full
            // parse → convert → save pipeline without needing the keyboard.
            if ProcessInfo.processInfo.arguments.contains("-demoExpense"), messages.count == 1 {
                inputText = "Ramen lunch 1200 yen at Ichiran Shibuya"
                send()
            }
            if ProcessInfo.processInfo.arguments.contains("-demoStop"), messages.count == 1 {
                inputText = "Visit teamLab Planets tomorrow 2pm"
                send()
            }
        }
        .onChange(of: speech.transcript) {
            if speech.isListening { inputText = speech.transcript }
        }
    }

    // MARK: - Input bar

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField("Expense or plan…", text: $inputText, axis: .vertical)
                .lineLimit(1...4)
                .textFieldStyle(.plain)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Theme.card, in: Capsule())
                .onSubmit(send)

            Button {
                Task {
                    await speech.requestAuthorization()
                    speech.toggle()
                }
            } label: {
                Image(systemName: speech.isListening ? "mic.fill" : "mic")
                    .font(.title3)
                    .frame(width: 44, height: 44)
                    .background(speech.isListening ? Color.red.opacity(0.15) : Theme.card,
                                in: Circle())
                    .foregroundStyle(speech.isListening ? .red : Theme.accent)
                    .symbolEffect(.pulse, isActive: speech.isListening)
            }
            .accessibilityLabel(speech.isListening ? "Stop dictation" : "Dictate an entry")

            Button(action: send) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(canSend ? Theme.accent : Color.secondary.opacity(0.4))
            }
            .disabled(!canSend)
            .accessibilityLabel("Send")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var canSend: Bool {
        !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isBusy
    }

    // MARK: - Pipeline

    private func send() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isBusy else { return }
        if speech.isListening { speech.stop() }
        inputText = ""
        messages.append(ChatMessage(role: .user, text: text))
        isBusy = true
        Task {
            await handle(text)
            isBusy = false
        }
    }

    @MainActor
    private func handle(_ text: String) async {
        let result = await ExpenseAssistant.draft(from: text, localCurrency: localCurrency)
        switch result.intent {
        case .expense(let parsed):
            await addExpense(parsed, usedAI: result.usedAppleIntelligence)
        case .itinerary(let stop):
            addStop(stop, usedAI: result.usedAppleIntelligence)
        }
    }

    @MainActor
    private func addExpense(_ parsed: ParsedExpense, usedAI: Bool) async {
        guard parsed.amount > 0 else {
            messages.append(ChatMessage(role: .assistant,
                text: "I couldn't find an amount in that. Try something like “Coffee 5.50 euros at Café de Flore”."))
            return
        }

        var converted: Double?
        var rate: Double?
        var rateNote: String?
        do {
            let c = try await CurrencyService.convert(amount: parsed.amount,
                                                      from: parsed.currencyCode,
                                                      to: preferredCurrency)
            converted = c.converted
            rate = c.rate
        } catch {
            rateNote = "Saved, but I couldn't fetch the \(parsed.currencyCode) → \(preferredCurrency) rate right now — refresh in Expenses later."
        }

        let location = parsed.locationName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let expense = Expense(itemName: parsed.itemName,
                              date: .now,
                              foreignAmount: parsed.amount,
                              foreignCurrency: parsed.currencyCode,
                              convertedAmount: converted,
                              preferredCurrency: preferredCurrency,
                              exchangeRate: rate,
                              locationName: location)
        modelContext.insert(expense)
        try? modelContext.save()
        CloudBackup.backup(modelContext)

        var reply = "Added \(parsed.itemName) — \(parsed.amount.money(parsed.currencyCode))"
        if let converted { reply += " ≈ \(converted.money(preferredCurrency))" }
        reply += "."
        if let rateNote { reply += "\n\(rateNote)" }

        let summary = ChatMessage.ExpenseSummary(
            itemName: parsed.itemName,
            foreignText: parsed.amount.money(parsed.currencyCode),
            convertedText: converted?.money(preferredCurrency),
            locationName: location.isEmpty ? nil : location,
            usedAppleIntelligence: usedAI)
        messages.append(ChatMessage(role: .assistant, text: reply, expenseSummary: summary))
    }

    @MainActor
    private func addStop(_ stop: ParsedStop, usedAI: Bool) {
        let date = stop.date ?? Calendar.current.date(byAdding: .hour, value: 1, to: .now) ?? .now
        let location = stop.locationName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let item = ItineraryItem(title: stop.title,
                                 date: date,
                                 locationName: location)
        modelContext.insert(item)
        try? modelContext.save()
        CloudBackup.backup(modelContext)

        let when = date.formatted(.dateTime.weekday(.wide).month().day().hour().minute())
        var reply = "Planned “\(stop.title)” for \(when) — it's on your Itinerary."
        if !location.isEmpty { reply += " You can open \(location) in Apple Maps from the Itinerary tab." }

        let summary = ChatMessage.StopSummary(title: stop.title,
                                              dateText: when,
                                              locationName: location.isEmpty ? nil : location,
                                              usedAppleIntelligence: usedAI)
        messages.append(ChatMessage(role: .assistant, text: reply, stopSummary: summary))
    }
}

// MARK: - Bubbles

private struct ChatBubble: View {
    let message: ChatMessage

    var body: some View {
        HStack {
            if message.role == .user { Spacer(minLength: 48) }
            VStack(alignment: .leading, spacing: 8) {
                Text(message.text)
                if let summary = message.expenseSummary {
                    expenseCard(summary)
                }
                if let summary = message.stopSummary {
                    stopCard(summary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(message.role == .user ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.card),
                        in: Theme.rowShape)
            .foregroundStyle(message.role == .user ? .white : .primary)
            if message.role == .assistant { Spacer(minLength: 48) }
        }
    }

    @ViewBuilder
    private func expenseCard(_ s: ChatMessage.ExpenseSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(s.itemName).font(.subheadline.weight(.semibold))
                Spacer()
                Text(s.foreignText).font(.subheadline.weight(.semibold))
            }
            if let converted = s.convertedText {
                HStack {
                    Text("Converted").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Text(converted).font(.caption.weight(.medium)).foregroundStyle(Theme.accent)
                }
            }
            if let loc = s.locationName {
                Button {
                    AppleMaps.open(name: loc, latitude: nil, longitude: nil)
                } label: {
                    Label(loc, systemImage: "mappin.and.ellipse")
                        .font(.caption)
                        .foregroundStyle(Theme.accent)
                }
            }
            if s.usedAppleIntelligence {
                Label("Worded with Apple Intelligence", systemImage: "sparkles")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(Theme.bg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder
    private func stopCard(_ s: ChatMessage.StopSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(s.title, systemImage: "map.fill").font(.subheadline.weight(.semibold))
                Spacer()
            }
            Text(s.dateText).font(.caption).foregroundStyle(.secondary)
            if let loc = s.locationName {
                Button {
                    AppleMaps.open(name: loc, latitude: nil, longitude: nil)
                } label: {
                    Label(loc, systemImage: "mappin.and.ellipse")
                        .font(.caption)
                        .foregroundStyle(Theme.accent)
                }
            }
            if s.usedAppleIntelligence {
                Label("Planned with Apple Intelligence", systemImage: "sparkles")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(Theme.bg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

#Preview {
    MainTabView()
        .modelContainer(for: [Expense.self, ItineraryItem.self], inMemory: true)
}
