import Foundation
import SwiftData

/// One planned stop/activity on the trip itinerary. CloudKit-safe (defaults, no uniques).
@Model
final class ItineraryItem {
    var title: String = ""
    var date: Date = Date()
    var notes: String = ""
    var locationName: String = ""
    var latitude: Double?
    var longitude: Double?
    var createdAt: Date = Date()

    init(title: String,
         date: Date,
         notes: String = "",
         locationName: String = "",
         latitude: Double? = nil,
         longitude: Double? = nil) {
        self.title = title
        self.date = date
        self.notes = notes
        self.locationName = locationName
        self.latitude = latitude
        self.longitude = longitude
        self.createdAt = .now
    }

    var hasCoordinate: Bool { latitude != nil && longitude != nil }
    var hasLocation: Bool { !locationName.trimmingCharacters(in: .whitespaces).isEmpty }
}
