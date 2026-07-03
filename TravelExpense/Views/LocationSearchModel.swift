import Foundation
import MapKit

/// Live place autocomplete backed by `MKLocalSearchCompleter`, shared by the expense
/// editor and the itinerary form.
@Observable
@MainActor
final class LocationSearchModel: NSObject, MKLocalSearchCompleterDelegate {

    var query: String = "" {
        didSet { completer.queryFragment = query }
    }
    private(set) var results: [MKLocalSearchCompletion] = []

    @ObservationIgnored private lazy var completer: MKLocalSearchCompleter = {
        let c = MKLocalSearchCompleter()
        c.delegate = self
        c.resultTypes = [.pointOfInterest, .address]
        return c
    }()

    struct ResolvedPlace {
        var name: String
        var latitude: Double?
        var longitude: Double?
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let items = completer.results
        Task { @MainActor in self.results = items }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in self.results = [] }
    }

    /// Resolves a completion into a name + coordinate via `MKLocalSearch`.
    func resolve(_ completion: MKLocalSearchCompletion) async -> ResolvedPlace {
        let request = MKLocalSearch.Request(completion: completion)
        if let item = try? await MKLocalSearch(request: request).start().mapItems.first {
            return ResolvedPlace(name: item.name ?? completion.title,
                                 latitude: item.placemark.coordinate.latitude,
                                 longitude: item.placemark.coordinate.longitude)
        }
        return ResolvedPlace(name: completion.title, latitude: nil, longitude: nil)
    }
}
