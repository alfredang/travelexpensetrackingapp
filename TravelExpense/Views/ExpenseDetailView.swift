import SwiftUI
import SwiftData

/// Edit sheet for one expense — including attaching the purchase location, which links
/// out to Apple Maps.
struct ExpenseDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var expense: Expense

    @State private var search = LocationSearchModel()
    @State private var showLocationResults = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Item") {
                    TextField("Item name", text: $expense.itemName)
                    DatePicker("Date", selection: $expense.date)
                }

                Section("Amount") {
                    HStack {
                        TextField("Amount",
                                  value: $expense.foreignAmount,
                                  format: .number.precision(.fractionLength(0...2)))
                            .keyboardType(.decimalPad)
                        Picker("", selection: $expense.foreignCurrency) {
                            ForEach(CurrencyService.supportedCurrencies.sorted(), id: \.self) {
                                Text($0).tag($0)
                            }
                        }
                        .labelsHidden()
                    }
                    if let converted = expense.convertedAmount {
                        LabeledContent("Converted",
                                       value: converted.money(expense.preferredCurrency))
                    }
                }

                Section("Purchase location") {
                    TextField("Search for a place…", text: $search.query)
                        .onChange(of: search.query) { showLocationResults = true }
                    if showLocationResults {
                        ForEach(search.results, id: \.self) { completion in
                            Button {
                                Task {
                                    let place = await search.resolve(completion)
                                    expense.locationName = place.name
                                    expense.latitude = place.latitude
                                    expense.longitude = place.longitude
                                    search.query = ""
                                    showLocationResults = false
                                }
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(completion.title)
                                    Text(completion.subtitle)
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    if expense.hasLocation {
                        Button {
                            AppleMaps.open(name: expense.locationName,
                                           latitude: expense.latitude,
                                           longitude: expense.longitude)
                        } label: {
                            Label(expense.locationName, systemImage: "map.fill")
                        }
                        Button("Remove location", role: .destructive) {
                            expense.locationName = ""
                            expense.latitude = nil
                            expense.longitude = nil
                        }
                    }
                }
            }
            .navigationTitle("Edit Expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        Task {
                            await refreshConversion()
                            try? expense.modelContext?.save()
                            if let ctx = expense.modelContext { CloudBackup.backup(ctx) }
                        }
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func refreshConversion() async {
        if let c = try? await CurrencyService.convert(amount: expense.foreignAmount,
                                                      from: expense.foreignCurrency,
                                                      to: expense.preferredCurrency) {
            expense.convertedAmount = c.converted
            expense.exchangeRate = c.rate
        }
    }
}
