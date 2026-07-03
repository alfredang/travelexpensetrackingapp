import SwiftUI

/// House-style feedback tab: Title + Message → WhatsApp.
struct FeedbackView: View {
    private let whatsAppNumber = "6588666375"        // +65 8866 6375, country code, no "+"/spaces

    @State private var title = ""
    @State private var message = ""

    private var canSend: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("We'd love to hear how Travel Expense can serve you better.")
                        .foregroundStyle(.secondary)

                    TextField("Title", text: $title)
                        .padding(14)
                        .background(Theme.card, in: Theme.rowShape)

                    ZStack(alignment: .topLeading) {
                        if message.isEmpty {
                            Text("Your message…")
                                .foregroundStyle(.secondary)
                                .padding(.top, 22)
                                .padding(.leading, 19)
                        }
                        TextEditor(text: $message)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 160)
                            .padding(14)
                    }
                    .background(Theme.card, in: Theme.rowShape)

                    Button(action: send) {
                        Label("Send via WhatsApp", systemImage: "paperplane.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .disabled(!canSend)
                }
                .padding(22)
            }
            .background(Theme.bg)
            .navigationTitle("Feedback")
        }
    }

    private func send() {
        var body = ""
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let m = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { body += "*\(t)*\n" }
        body += m

        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = "wa.me"
        comps.path = "/\(whatsAppNumber)"
        comps.queryItems = [URLQueryItem(name: "text", value: body)]   // percent-encodes correctly
        if let url = comps.url { UIApplication.shared.open(url) }
    }
}

#Preview {
    FeedbackView()
}
