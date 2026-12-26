import MopedCore
import SwiftUI

/// Appleの地図を背面に残さず、白地図ではタイル用のビューも生成しない。
struct FlatRenderer: View {
    @ObservedObject var map: MapCoordinator
    let overlays: Overlays
    @GestureState private var drag = CGSize.zero
    @GestureState private var zoom: CGFloat = 1

    var body: some View {
        GeometryReader { bounds in
            let projection = Projection(viewport: map.viewport, size: bounds.size, drag: drag, scale: Double(zoom))
            ZStack(alignment: .topLeading) {
                Color(uiColor: .systemBackground)
                if map.settings.background != .blank {
                    ForEach(projection.tiles) { tile in
                        GSITile(tile: tile, background: map.settings.background, generation: map.tiles.generation,
                                failed: map.reportTileFailure)
                        .frame(width: tile.frame.width + 0.5, height: tile.frame.height + 0.5)
                        .position(x: tile.frame.midX, y: tile.frame.midY)
                    }
                }
                paths(projection)
                ForEach(overlays.pins) { pin in
                    PinView(mark: pin, edit: overlays.edit)
                        .position(projection.position(of: pin.points[0]))
                }
                if let point = overlays.current {
                    PositionDot().position(projection.position(of: point))
                }
            }
            .frame(width: bounds.size.width, height: bounds.size.height)
            .contentShape(Rectangle())
            .simultaneousGesture(pan(size: bounds.size), including: map.drawing ? .subviews : .all)
            .simultaneousGesture(pinch(size: bounds.size), including: map.drawing ? .subviews : .all)
            .overlay {
                if map.drawing {
                    DrawingInput(points: $map.draft) { projection.coordinate(at: $0) }
                }
            }
            .clipped()
        }
    }

    // 指1本の移動と2本の拡大で完了処理を共有しない。片方の未成立で確定値を失わない。
    private func pan(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .updating($drag) { value, state, _ in state = value.translation }
            .onChanged { _ in overlays.moved() }
            .onEnded { value in
                map.didMove(to: Projection(viewport: map.viewport, size: size,
                                           drag: value.translation).viewport, byUser: true)
            }
    }

    private func pinch(size: CGSize) -> some Gesture {
        MagnifyGesture()
            .updating($zoom) { value, state, _ in state = value.magnification }
            .onChanged { _ in overlays.moved() }
            .onEnded { value in
                map.didMove(to: Projection(viewport: map.viewport, size: size,
                                           scale: Double(value.magnification)).viewport, byUser: true)
            }
    }

    private func paths(_ projection: Projection) -> some View {
        Canvas { context, _ in
            func draw(_ points: [GeoPoint], color: Color, width: CGFloat) {
                guard let first = points.first else { return }
                var path = Path()
                path.move(to: projection.position(of: first))
                for point in points.dropFirst() { path.addLine(to: projection.position(of: point)) }
                context.stroke(path, with: .color(color),
                               style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
            if map.settings.background == .blank { draw(overlays.approvedRoute,color:.blue,width:6) }
            for line in overlays.history { draw(line.points, color: .teal.opacity(0.8), width: 4) }
            for line in overlays.live { draw(line.points, color: .indigo, width: 5) }
            for mark in overlays.strokes { draw(mark.points, color: mark.ink.color.opacity(mark.tool?.opacity ?? 1), width: mark.width) }
            draw(map.drawingTool.displayPoints(map.draft), color: Color.orange.opacity(map.drawingTool.opacity), width: map.drawingTool.defaultWidth)
        }
        .allowsHitTesting(false)
    }
}

private struct GSITile: View {
    let tile: Projection.Tile
    let background: BackgroundMap
    let generation: UUID
    let failed: (UUID) -> Void
    @State private var image: UIImage?
    private static let session = URLSession(configuration: .ephemeral)

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable()
            } else {
                Color(uiColor: .secondarySystemBackground)
            }
        }
        .task(id: "\(background.rawValue)/\(tile.id)/\(generation)") {
            image = nil
            guard background == .standard || background == .pale else { return }
            let type = background == .standard ? "std" : "pale"
            guard let url = URL(string: "https://cyberjapandata.gsi.go.jp/xyz/\(type)/\(tile.id).png")
            else { return }
            do {
                try await Task.sleep(for: .milliseconds(120))
                let (data, response) = try await Self.session.data(from: url)
                guard (response as? HTTPURLResponse)?.statusCode == 200,
                      let decoded = UIImage(data: data) else { throw URLError(.cannotDecodeContentData) }
                try Task.checkCancellation()
                image = decoded
            } catch {
                if !Task.isCancelled { failed(generation) }
            }
        }
    }
}
