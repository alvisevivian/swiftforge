import XCTest
import TrailDomain

final class TrailDistanceTests: XCTestCase {
    func testDistanceValidation() {
        XCTAssertEqual(TrailDistance.kilometers(2)?.converted(to: .meters).value, 2_000)
        XCTAssertNil(TrailDistance.kilometers(-1))
        XCTAssertNil(TrailDistance.kilometers(.infinity))
    }
}
