import Foundation;

struct Trail: Identifiable {
    let id: UUID
    let name: String
    let distance: Measurement<UnitLength>
    var isSaved: Bool
}
