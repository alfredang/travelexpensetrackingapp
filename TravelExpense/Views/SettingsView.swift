import SwiftUI

/// App settings: the local (spending) currency used when an entry names no currency,
/// and the home currency everything is converted to.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("localCurrency") private var localCurrency = "USD"
    @AppStorage("preferredCurrency") private var preferredCurrency = "SGD"

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Local currency", selection: $localCurrency) {
                        ForEach(CurrencyService.supportedCurrencies.sorted(), id: \.self) {
                            Text($0).tag($0)
                        }
                    }
                } header: {
                    Text("Spending currency")
                } footer: {
                    Text("The currency of the country you're travelling in. Used when you don't say one — “coffee 500” becomes 500 \(localCurrency).")
                }

                Section {
                    Picker("Convert to", selection: $preferredCurrency) {
                        ForEach(CurrencyService.pickerCurrencies, id: \.self) {
                            Text($0).tag($0)
                        }
                    }
                } header: {
                    Text("Home currency")
                } footer: {
                    Text("Every expense is converted to \(preferredCurrency) using live European Central Bank rates. Changing this re-converts your whole list.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    SettingsView()
}
