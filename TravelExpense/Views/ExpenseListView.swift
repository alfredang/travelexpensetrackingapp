import SwiftUI
import SwiftData

/// All logged expenses: item name, date, foreign price and the converted preferred-currency
/// price, grouped by day, with a running total and a preferred-currency picker.
struct ExpenseListView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage("preferredCurrency") private var preferredCurrency = "SGD"
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]

    @State private var editingExpense: Expense?
    @State private var showSettings = false
    @State private var isRefreshing = false

    var body: some View {
        NavigationStack {
            Group {
                if expenses.isEmpty {
                    ContentUnavailableView(
                        "No expenses yet",
                        systemImage: "creditcard",
                        description: Text("Tell the Assistant what you spent — by text or voice — and it appears here."))
                } else {
                    expenseList
                }
            }
            .navigationTitle("Expenses")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { currencyMenu }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Currency settings")
                }
            }
            .sheet(item: $editingExpense) { expense in
                ExpenseDetailView(expense: expense)
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .onChange(of: preferredCurrency) { _, newCode in
                Task { await reconvertAll(to: newCode) }
            }
        }
    }

    private var expenseList: some View {
        List {
            Section {
                totalCard
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            ForEach(groupedByDay, id: \.day) { group in
                Section(group.day.formatted(date: .abbreviated, time: .omitted)) {
                    ForEach(group.items) { expense in
                        ExpenseRow(expense: expense) { editingExpense = expense }
                    }
                    .onDelete { offsets in
                        for i in offsets { modelContext.delete(group.items[i]) }
                        try? modelContext.save()
                        CloudBackup.backup(modelContext)
                    }
                }
            }
            Section {
            } footer: {
                Text("Exchange rates by Frankfurter (European Central Bank reference rates). Pull down to refresh conversions.")
                    .font(.caption2)
            }
        }
        .refreshable { await reconvertAll(to: preferredCurrency) }
    }

    private var totalCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("TRIP TOTAL")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
            Text(totalConverted.money(preferredCurrency))
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
                .foregroundStyle(.white)
            Text("\(expenses.count) expense\(expenses.count == 1 ? "" : "s") · converted to \(preferredCurrency)")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(
            LinearGradient(colors: [Theme.accent, Theme.accent.opacity(0.7)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: Theme.cardShape)
    }

    private var currencyMenu: some View {
        Menu {
            Picker("Preferred currency", selection: $preferredCurrency) {
                ForEach(CurrencyService.pickerCurrencies, id: \.self) { Text($0).tag($0) }
            }
        } label: {
            Label(preferredCurrency, systemImage: "dollarsign.arrow.circlepath")
        }
    }

    // MARK: - Derived data

    private var totalConverted: Double {
        expenses.compactMap(\.convertedAmount).reduce(0, +)
    }

    private var groupedByDay: [(day: Date, items: [Expense])] {
        let groups = Dictionary(grouping: expenses) { Calendar.current.startOfDay(for: $0.date) }
        return groups.keys.sorted(by: >).map { (day: $0, items: groups[$0] ?? []) }
    }

    // MARK: - Conversion refresh

    @MainActor
    private func reconvertAll(to code: String) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        var rateCache: [String: Double] = [:]
        for expense in expenses {
            let from = expense.foreignCurrency
            var rate = rateCache[from]
            if rate == nil {
                rate = try? await CurrencyService.convert(amount: 1, from: from, to: code).rate
                if let rate { rateCache[from] = rate }
            }
            expense.preferredCurrency = code
            if let rate {
                expense.exchangeRate = rate
                expense.convertedAmount = expense.foreignAmount * rate
            }
        }
        try? modelContext.save()
        CloudBackup.backup(modelContext)
    }
}

// MARK: - Row

private struct ExpenseRow: View {
    let expense: Expense
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(expense.itemName)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(expense.date.formatted(date: .omitted, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if expense.hasLocation {
                        Button {
                            AppleMaps.open(name: expense.locationName,
                                           latitude: expense.latitude,
                                           longitude: expense.longitude)
                        } label: {
                            Label(expense.locationName, systemImage: "mappin.and.ellipse")
                                .font(.caption)
                                .foregroundStyle(Theme.accent)
                                .lineLimit(1)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Open \(expense.locationName) in Apple Maps")
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(expense.foreignAmount.money(expense.foreignCurrency))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                    if let converted = expense.convertedAmount {
                        Text(converted.money(expense.preferredCurrency))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.accent)
                    } else {
                        Text("rate pending")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    MainTabView()
        .modelContainer(for: [Expense.self, ItineraryItem.self], inMemory: true)
}
