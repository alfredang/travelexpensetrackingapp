import SwiftUI

/// House-style about tab: app card, developer card, data-source attribution, version.
struct AboutView: View {
    private let developerURL = URL(string: "https://www.tertiaryinfotech.com")!
    private let ratesURL = URL(string: "https://frankfurter.dev")!

    private var versionString: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // App card
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            Image(systemName: "airplane.circle.fill")
                                .font(.system(size: 44))
                                .foregroundStyle(Theme.accent)
                            Text("Travel Expense")
                                .font(.title3.bold())
                        }
                        Text("Log travel spending by chat or voice, in any currency. On-device intelligence words each item nicely, live rates convert it to your home currency, purchases link to Apple Maps, and your trip itinerary lives on a map — all synced privately through iCloud.")
                            .foregroundStyle(.secondary)
                    }
                    .cardSurface()

                    // Developer card
                    VStack(alignment: .leading, spacing: 8) {
                        Text("DEVELOPER")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 0) {
                            Label("Tertiary Infotech Academy Pte Ltd", systemImage: "building.2.fill")
                                .padding(.vertical, 14)
                            Divider()
                            Link(destination: developerURL) {
                                Label("tertiaryinfotech.com", systemImage: "globe")
                            }
                            .padding(.vertical, 14)
                        }
                    }
                    .cardSurface()

                    // Data source card
                    VStack(alignment: .leading, spacing: 8) {
                        Text("DATA SOURCE")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 0) {
                            Label("Exchange rates: Frankfurter — European Central Bank reference rates",
                                  systemImage: "chart.line.uptrend.xyaxis")
                                .padding(.vertical, 14)
                            Divider()
                            Link(destination: ratesURL) {
                                Label("frankfurter.dev", systemImage: "globe")
                            }
                            .padding(.vertical, 14)
                        }
                    }
                    .cardSurface()

                    // Version row
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(versionString).foregroundStyle(.secondary)
                    }
                    .cardSurface()
                }
                .padding(22)
            }
            .background(Theme.bg)
            .navigationTitle("About")
        }
    }
}

#Preview {
    AboutView()
}
