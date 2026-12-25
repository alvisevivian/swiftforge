import Foundation;
import TrailDomain

struct Trail: Identifiable {
    let id: UUID
    let name: String
    let distance: Measurement<UnitLength>
    var isSaved: Bool

    static func measured(id: UUID, name: String, kilometers: Double) -> Trail? {
        guard let distance = TrailDistance.kilometers(kilometers) else { return nil }
        return Trail(id: id, name: name, distance: distance, isSaved: false)
    }
}
