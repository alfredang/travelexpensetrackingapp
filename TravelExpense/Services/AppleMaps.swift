import Foundation
import MapKit
import UIKit

/// Opens places in the Apple Maps app.
enum AppleMaps {

    /// Opens Apple Maps at the given place — by coordinate when we have one, otherwise as a
    /// search for the place name.
    static func open(name: String, latitude: Double?, longitude: Double?) {
        if let latitude, let longitude {
            let placemark = MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: latitude,
                                                                           longitude: longitude))
            let item = MKMapItem(placemark: placemark)
            item.name = name.isEmpty ? "Pinned Location" : name
            item.openInMaps()
        } else {
            var comps = URLComponents(string: "https://maps.apple.com/")!
            comps.queryItems = [URLQueryItem(name: "q", value: name)]
            if let url = comps.url { UIApplication.shared.open(url) }
        }
    }
}
