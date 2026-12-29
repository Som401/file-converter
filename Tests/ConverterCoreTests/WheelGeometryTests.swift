import XCTest
@testable import ConverterCore

final class WheelGeometryTests: XCTestCase {
    private let wheel = WheelGeometry(innerRadius: 44, outerRadius: 140)

    func testEverySliceCenterMapsBackToItsSlice() {
        for count in 1...12 {
            for slice in 0..<count {
                XCTAssertEqual(wheel.slice(at: wheel.center(of: slice, count: count), count: count), slice)
            }
        }
    }

    func testSlicesRunClockwiseFromTheTop() {
        XCTAssertEqual(wheel.slice(at: CGPoint(x: 0, y: 90), count: 4), 0)
        XCTAssertEqual(wheel.slice(at: CGPoint(x: 90, y: 0), count: 4), 1)
        XCTAssertEqual(wheel.slice(at: CGPoint(x: 0, y: -90), count: 4), 2)
        XCTAssertEqual(wheel.slice(at: CGPoint(x: -90, y: 0), count: 4), 3)
        XCTAssertEqual(wheel.slice(at: CGPoint(x: -5, y: 90), count: 4), 0)
    }

    func testMiddleAndOutsideSelectNothing() {
        XCTAssertNil(wheel.slice(at: .zero, count: 5))
        XCTAssertNil(wheel.slice(at: CGPoint(x: 0, y: 141), count: 5))
        XCTAssertNil(wheel.slice(at: CGPoint(x: 0, y: 90), count: 0))
    }
}
