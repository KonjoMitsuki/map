import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
import MopedCore

final class ProjectionTests: XCTestCase {
    let size = CGSize(width: 390, height: 700)
    let view = Viewport(center: GeoPoint(35, 135), widthDegrees: 0.03)

    func testA02PointReturnsToSameCoordinateAfterPanAndZoom() {
        let original = Projection(viewport: view, size: size)
        let geo = original.coordinate(at: CGPoint(x: 140, y: 360))
        let moved = Projection(viewport: view, size: size, drag: CGSize(width: 10, height: 40), scale: 2)
        let position = moved.position(of: geo)
        XCTAssertEqual(position.x, 95, accuracy: 0.001)
        XCTAssertEqual(position.y, 410, accuracy: 0.001)
        let restored = Projection(viewport: moved.viewport, size: size)
        XCTAssertLessThan(restored.coordinate(at: position).meters(to: geo), 0.001)
    }

    func testM03TileBoundsAndDateline() {
        let p = Projection(viewport: Viewport(center: GeoPoint(0, 180), widthDegrees: 360),
                           size: CGSize(width: 512, height: 512))
        XCTAssertEqual(Set(p.tiles.map(\.id)), ["5/31/15", "5/31/16", "5/0/15", "5/0/16"])
        XCTAssertEqual(p.position(of: GeoPoint(0, -180)), CGPoint(x: 256, y: 256))
        let close = Projection(viewport: view, size: size, scale: 100)
        XCTAssertEqual(close.tiles.first?.zoom, 18)
        XCTAssertTrue(close.tiles.contains { $0.frame.contains(CGPoint(x: 195, y: 350)) })
    }
}
