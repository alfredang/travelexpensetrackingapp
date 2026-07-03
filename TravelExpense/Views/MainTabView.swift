import SwiftUI

struct MainTabView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var selection: Int

    init() {
        // Verification hook: `simctl launch … -tabExpenses` / `-tabItinerary` opens on that tab.
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-tabExpenses") { _selection = State(initialValue: 1) }
        else if args.contains("-tabItinerary") { _selection = State(initialValue: 2) }
        else { _selection = State(initialValue: 0) }
    }

    var body: some View {
        TabView(selection: $selection) {
            AssistantChatView()
                .tabItem { Label("Assistant", systemImage: "bubble.left.and.text.bubble.right.fill") }
                .tag(0)
            ExpenseListView()
                .tabItem { Label("Expenses", systemImage: "list.bullet.rectangle.fill") }
                .tag(1)
            ItineraryView()
                .tabItem { Label("Itinerary", systemImage: "map.fill") }
                .tag(2)
            FeedbackView()
                .tabItem { Label("Feedback", systemImage: "bubble.left.and.bubble.right.fill") }
                .tag(3)
            AboutView()
                .tabItem { Label("About", systemImage: "info.circle.fill") }
                .tag(4)
        }
        .tint(Theme.accent)
        .task {
            // Fresh install on a new device: pull the iCloud key-value snapshot.
            CloudBackup.restoreIfNeeded(modelContext)
        }
    }
}

#Preview {
    MainTabView()
        .modelContainer(for: [Expense.self, ItineraryItem.self], inMemory: true)
}
