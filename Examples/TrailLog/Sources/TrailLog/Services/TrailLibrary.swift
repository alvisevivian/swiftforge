import Foundation

actor TrailLibrary {
    private var records: [UUID: Trail] = [:]

    func replaceAll(with trails: [Trail]) {
        records = Dictionary(trails.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
    }

    func toggleBookmark(for id: UUID) {
        records[id]?.isSaved.toggle()
    }

    func savedTrails() -> [Trail] {
        records.values.filter(\.isSaved)
    }
}
