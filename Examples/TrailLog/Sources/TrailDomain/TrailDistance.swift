import Foundation

public enum TrailDistance {
    public static func kilometers(_ value: Double) -> Measurement<UnitLength>? {
        guard value.isFinite, value >= 0 else { return nil }
        return Measurement(value: value, unit: .kilometers)
    }
}
