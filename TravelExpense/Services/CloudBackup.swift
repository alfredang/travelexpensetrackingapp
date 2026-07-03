import Foundation
import SwiftData

/// iCloud storage for v1.0: mirrors all user data to iCloud Key-Value storage
/// (`NSUbiquitousKeyValueStore`), so a fresh install on any device signed into the same
/// iCloud account restores expenses and itinerary automatically.
///
/// Full SwiftData + CloudKit mirroring is already wired in `TravelExpenseApp` and takes
/// over in v1.1 once the CloudKit container is provisioned; this key-value mirror is the
/// dependable, entitlement-light way to keep the data in iCloud meanwhile (well under the
/// 1 MB key-value quota for typical trips).
enum CloudBackup {

    private static let expensesKey = "expenses.v1"
    private static let itineraryKey = "itinerary.v1"

    // MARK: - DTOs

    private struct ExpenseDTO: Codable {
        var itemName: String
        var date: Date
        var foreignAmount: Double
        var foreignCurrency: String
        var convertedAmount: Double?
        var preferredCurrency: String
        var exchangeRate: Double?
        var locationName: String
        var latitude: Double?
        var longitude: Double?

        init(_ e: Expense) {
            itemName = e.itemName; date = e.date
            foreignAmount = e.foreignAmount; foreignCurrency = e.foreignCurrency
            convertedAmount = e.convertedAmount; preferredCurrency = e.preferredCurrency
            exchangeRate = e.exchangeRate; locationName = e.locationName
            latitude = e.latitude; longitude = e.longitude
        }

        var model: Expense {
            Expense(itemName: itemName, date: date,
                    foreignAmount: foreignAmount, foreignCurrency: foreignCurrency,
                    convertedAmount: convertedAmount, preferredCurrency: preferredCurrency,
                    exchangeRate: exchangeRate, locationName: locationName,
                    latitude: latitude, longitude: longitude)
        }
    }

    private struct ItineraryDTO: Codable {
        var title: String
        var date: Date
        var notes: String
        var locationName: String
        var latitude: Double?
        var longitude: Double?

        init(_ i: ItineraryItem) {
            title = i.title; date = i.date; notes = i.notes
            locationName = i.locationName; latitude = i.latitude; longitude = i.longitude
        }

        var model: ItineraryItem {
            ItineraryItem(title: title, date: date, notes: notes,
                          locationName: locationName, latitude: latitude, longitude: longitude)
        }
    }

    // MARK: - API

    /// Pushes a full snapshot of the local store to iCloud. Call after any data change.
    static func backup(_ context: ModelContext) {
        let store = NSUbiquitousKeyValueStore.default
        if let expenses = try? context.fetch(FetchDescriptor<Expense>()),
           let data = try? JSONEncoder().encode(expenses.map(ExpenseDTO.init)) {
            store.set(data, forKey: expensesKey)
        }
        if let items = try? context.fetch(FetchDescriptor<ItineraryItem>()),
           let data = try? JSONEncoder().encode(items.map(ItineraryDTO.init)) {
            store.set(data, forKey: itineraryKey)
        }
        store.synchronize()
    }

    /// On first launch of a fresh install, pulls the iCloud snapshot into the local store.
    /// Local data always wins — restore only fills an empty store, never overwrites.
    static func restoreIfNeeded(_ context: ModelContext) {
        let store = NSUbiquitousKeyValueStore.default
        store.synchronize()

        var restored = false
        if (try? context.fetchCount(FetchDescriptor<Expense>())) == 0,
           let data = store.data(forKey: expensesKey),
           let dtos = try? JSONDecoder().decode([ExpenseDTO].self, from: data) {
            dtos.forEach { context.insert($0.model) }
            restored = !dtos.isEmpty
        }
        if (try? context.fetchCount(FetchDescriptor<ItineraryItem>())) == 0,
           let data = store.data(forKey: itineraryKey),
           let dtos = try? JSONDecoder().decode([ItineraryDTO].self, from: data) {
            dtos.forEach { context.insert($0.model) }
            restored = restored || !dtos.isEmpty
        }
        if restored { try? context.save() }
    }
}
