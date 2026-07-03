import SwiftUI
import SwiftData

@main
struct TravelExpenseApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([Expense.self, ItineraryItem.self])
        do {
            // Mirrors data to the user's private iCloud (CloudKit) database.
            let cloud = ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)
            return try ModelContainer(for: schema, configurations: [cloud])
        } catch {
            // iCloud unavailable (no account, or local dev build) — stay usable on-device.
            do {
                let local = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
                return try ModelContainer(for: schema, configurations: [local])
            } catch {
                fatalError("Could not create ModelContainer: \(error)")
            }
        }
    }()

    var body: some Scene {
        WindowGroup {
            MainTabView()
        }
        .modelContainer(sharedModelContainer)
    }
}
