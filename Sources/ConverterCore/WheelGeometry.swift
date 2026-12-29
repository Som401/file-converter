import CoreGraphics
import Foundation

/// The format wheel is a ring cut into equal slices. Slice 0 is centered at the
/// top and the rest follow clockwise. Points use a y axis that points up.
public struct WheelGeometry: Sendable {
    public let innerRadius: CGFloat
    public let outerRadius: CGFloat

    public init(innerRadius: CGFloat, outerRadius: CGFloat) {
        self.innerRadius = innerRadius
        self.outerRadius = outerRadius
    }

    /// The slice under a point measured from the wheel's center, or nil in the
    /// middle and outside the ring.
    public func slice(at offset: CGPoint, count: Int) -> Int? {
        let distance = hypot(offset.x, offset.y)
        guard count > 0, distance >= innerRadius, distance <= outerRadius else { return nil }
        let size = 2 * CGFloat.pi / CGFloat(count)
        var angle = atan2(offset.x, offset.y) + size / 2
        if angle < 0 { angle += 2 * .pi }
        return Int(angle / size) % count
    }

    /// The middle of a slice, measured from the wheel's center.
    public func center(of slice: Int, count: Int) -> CGPoint {
        let angle = 2 * CGFloat.pi * CGFloat(slice) / CGFloat(max(count, 1))
        let radius = (innerRadius + outerRadius) / 2
        return CGPoint(x: sin(angle) * radius, y: cos(angle) * radius)
    }
}
