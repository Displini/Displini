import Foundation

/// Where a task is. Only `name` is always there: a place that was typed has no address or coordinates.
public struct TaskPlace: Hashable, Sendable {
    public var name: String
    public var address: String
    public var latitude: Double?
    public var longitude: Double?

    /// Returns nil without a name.
    public init?(name: String, address: String = "", latitude: Double? = nil, longitude: Double? = nil) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        self.name = name
        self.address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        // Half a position is none.
        if let latitude, let longitude, (-90...90).contains(latitude), (-180...180).contains(longitude) {
            self.latitude = latitude
            self.longitude = longitude
        }
    }

    /// Opens Apple Maps: at the exact point if it is known, and otherwise as a search.
    public var mapsURL: URL {
        var parts = URLComponents(string: "https://maps.apple.com/")!
        if let latitude, let longitude {
            parts.queryItems = [
                URLQueryItem(name: "ll", value: "\(latitude),\(longitude)"), URLQueryItem(name: "q", value: name),
            ]
        } else {
            let words = address.isEmpty ? name : "\(name), \(address)"
            parts.queryItems = [URLQueryItem(name: "q", value: words)]
        }
        // A plus sign would be read as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return parts.url!
    }
}

public extension PlannerTask {
    var place: TaskPlace? {
        get { TaskPlace(name: placeName, address: placeAddress, latitude: placeLatitude, longitude: placeLongitude) }
        set {
            placeName = newValue?.name ?? ""
            placeAddress = newValue?.address ?? ""
            placeLatitude = newValue?.latitude
            placeLongitude = newValue?.longitude
        }
    }
}

public extension SavedTask {
    var place: TaskPlace? {
        get { TaskPlace(name: placeName, address: placeAddress, latitude: placeLatitude, longitude: placeLongitude) }
        set {
            placeName = newValue?.name ?? ""
            placeAddress = newValue?.address ?? ""
            placeLatitude = newValue?.latitude
            placeLongitude = newValue?.longitude
        }
    }
}

public extension JournalEntry {
    var place: TaskPlace? {
        get { TaskPlace(name: placeName, address: placeAddress, latitude: placeLatitude, longitude: placeLongitude) }
        set {
            placeName = newValue?.name ?? ""
            placeAddress = newValue?.address ?? ""
            placeLatitude = newValue?.latitude
            placeLongitude = newValue?.longitude
        }
    }
}
