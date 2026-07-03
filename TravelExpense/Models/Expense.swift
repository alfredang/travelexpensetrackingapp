import Foundation
import SwiftData

/// One travel purchase. CloudKit-safe: every stored property has a default and there are
/// no unique constraints, as required for SwiftData + CloudKit mirroring.
@Model
final class Expense {
    var itemName: String = ""
    var date: Date = Date()
    var foreignAmount: Double = 0
    /// ISO 4217 code the purchase was made in, e.g. "JPY".
    var foreignCurrency: String = "USD"
    /// Amount converted into `preferredCurrency` at `exchangeRate` (nil until a rate is fetched).
    var convertedAmount: Double?
    var preferredCurrency: String = "SGD"
    var exchangeRate: Double?
    /// Where the purchase happened — links out to Apple Maps.
    var locationName: String = ""
    var latitude: Double?
    var longitude: Double?
    var createdAt: Date = Date()

    init(itemName: String,
         date: Date = .now,
         foreignAmount: Double,
         foreignCurrency: String,
         convertedAmount: Double? = nil,
         preferredCurrency: String,
         exchangeRate: Double? = nil,
         locationName: String = "",
         latitude: Double? = nil,
         longitude: Double? = nil) {
        self.itemName = itemName
        self.date = date
        self.foreignAmount = foreignAmount
        self.foreignCurrency = foreignCurrency
        self.convertedAmount = convertedAmount
        self.preferredCurrency = preferredCurrency
        self.exchangeRate = exchangeRate
        self.locationName = locationName
        self.latitude = latitude
        self.longitude = longitude
        self.createdAt = .now
    }

    var hasLocation: Bool { !locationName.trimmingCharacters(in: .whitespaces).isEmpty }
}
