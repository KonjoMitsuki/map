import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

public struct Viewport: Codable, Equatable, Sendable {
    public var center: GeoPoint
    public var widthDegrees: Double

    public init(center: GeoPoint, widthDegrees: Double) {
        self.center = center
        self.widthDegrees = widthDegrees
    }
}

/// 北向き2DのWeb Mercator。白地図と地理院タイルで座標変換を共用する。
public struct Projection: Sendable {
    public struct Tile: Identifiable, Sendable {
        public let x: Int
        public let y: Int
        public let zoom: Int
        public let frame: CGRect
        public var id: String { "\(zoom)/\(x)/\(y)" }
    }

    private let size: CGSize
    private let world: CGFloat
    private let origin: CGPoint

    public init(viewport: Viewport, size: CGSize, drag: CGSize = .zero, scale: Double = 1) {
        self.size = size
        let desired = max(1, Double(size.width)) * 360 / max(0.00001, viewport.widthDegrees) * scale
        world = CGFloat(min(256 * pow(2.0, 21.0), max(256 * 32, desired)))
        let center = Self.normalized(viewport.center)
        origin = CGPoint(x: center.x * world - size.width / 2 - drag.width,
                         y: center.y * world - size.height / 2 - drag.height)
    }

    public var viewport: Viewport {
        Viewport(center: coordinate(at: CGPoint(x: size.width / 2, y: size.height / 2)),
                 widthDegrees: Double(max(1, size.width) * 360 / world))
    }

    private static func normalized(_ point: GeoPoint) -> CGPoint {
        let latitude = min(85.05112878, max(-85.05112878, point.latitude))
        return CGPoint(x: (point.longitude + 180) / 360,
                       y: (1 - asinh(tan(latitude * .pi / 180)) / .pi) / 2)
    }

    public func coordinate(at point: CGPoint) -> GeoPoint {
        let x = Double((origin.x + point.x) / world)
        let y = Double(min(1, max(0, (origin.y + point.y) / world)))
        return GeoPoint(atan(sinh(.pi * (1 - 2 * y))) * 180 / .pi, (x - floor(x)) * 360 - 180)
    }

    public func position(of point: GeoPoint) -> CGPoint {
        let p = Self.normalized(point)
        let x = p.x * world - origin.x
        let wrap = ((x - size.width / 2) / world).rounded()
        return CGPoint(x: x - wrap * world, y: p.y * world - origin.y)
    }

    public var tiles: [Tile] {
        let zoom = min(18, max(5, Int(floor(log2(world / 256)))))
        let count = 1 << zoom
        let edge = world / CGFloat(count)
        let left = Int(floor(origin.x / edge))
        let top = Int(floor(origin.y / edge))
        let right = Int(ceil((origin.x + size.width) / edge))
        let bottom = Int(ceil((origin.y + size.height) / edge))
        var result: [Tile] = []
        for y in top..<bottom where (0..<count).contains(y) {
            for x in left..<right {
                let frameX = CGFloat(x) * edge - origin.x
                let frameY = CGFloat(y) * edge - origin.y
                let frame = CGRect(x: frameX, y: frameY, width: edge, height: edge)
                result.append(Tile(x: (x % count + count) % count, y: y, zoom: zoom, frame: frame))
            }
        }
        return result
    }
}
