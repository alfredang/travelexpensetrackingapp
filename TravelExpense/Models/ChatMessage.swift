import Foundation

/// One bubble in the assistant chat thread (in-memory only — expenses persist via SwiftData).
struct ChatMessage: Identifiable, Equatable {
    enum Role { case user, assistant }

    let id = UUID()
    let role: Role
    var text: String
    /// Set on assistant confirmations so the bubble can show a small expense summary card.
    var expenseSummary: ExpenseSummary?
    /// Set when the assistant scheduled an itinerary stop instead.
    var stopSummary: StopSummary?

    struct ExpenseSummary: Equatable {
        var itemName: String
        var foreignText: String
        var convertedText: String?
        var locationName: String?
        var usedAppleIntelligence: Bool
    }

    struct StopSummary: Equatable {
        var title: String
        var dateText: String
        var locationName: String?
        var usedAppleIntelligence: Bool
    }
}
