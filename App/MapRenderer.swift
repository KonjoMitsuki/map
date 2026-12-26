import MapKit
import MopedCore
import SwiftUI

/// 地図へ渡すデータに測位の開始・停止や保存の責務を持たせない。
struct Overlays {
    let approvedRoute:[GeoPoint]
    let history: [TrackLine]
    let live: [TrackLine]
    let marks: [Mark]
    let current: GeoPoint?
    let edit: (Mark) -> Void
    let moved: () -> Void

    var pins: [Mark] { marks.filter(\.isPin) }
    var strokes: [Mark] { marks.filter { !$0.isPin } }
}

struct MapRenderer: View {
    @ObservedObject var map: MapCoordinator
    let overlays: Overlays

    var body: some View {
        switch map.settings.background {
        case .apple: AppleRenderer(map: map, overlays: overlays)
        case .standard, .pale, .blank: FlatRenderer(map: map, overlays: overlays)
        }
    }
}

private struct AppleRenderer: View {
    @ObservedObject var map: MapCoordinator
    let overlays: Overlays
    @State private var position: MapCameraPosition

    init(map: MapCoordinator, overlays: Overlays) {
        self.map = map
        self.overlays = overlays
        _position = State(initialValue: .region(map.viewport.region))
    }

    var body: some View {
        MapReader { proxy in
            Map(position: $position, interactionModes: map.drawing ? [] : [.pan, .zoom, .rotate]) {
                ForEach(overlays.history.filter { $0.points.count > 1 }) { line in
                    MapPolyline(coordinates: line.points.map(\.coordinate))
                        .stroke(Color.teal.opacity(0.8), lineWidth: 4)
                }
                ForEach(overlays.live.filter { $0.points.count > 1 }) { line in
                    MapPolyline(coordinates: line.points.map(\.coordinate))
                        .stroke(Color.indigo, lineWidth: 5)
                }
                ForEach(overlays.strokes) { mark in
                    MapPolyline(coordinates: mark.points.map(\.coordinate))
                        .stroke(mark.ink.color.opacity(mark.tool?.opacity ?? 1), lineWidth: mark.width)
                }
                if map.draft.count > 1 {
                    MapPolyline(coordinates: map.drawingTool.displayPoints(map.draft).map(\.coordinate))
                        .stroke(Color.orange.opacity(map.drawingTool.opacity), lineWidth: map.drawingTool.defaultWidth)
                }
                ForEach(overlays.pins) { pin in
                    Annotation(pin.title, coordinate: pin.points[0].coordinate) {
                        PinView(mark: pin, edit: overlays.edit)
                    }
                }
                if let place = map.selection.preview {
                    Marker(place.name, coordinate: place.point.coordinate).tint(.pink)
                }
                if let destination = map.selection.destination, destination.id != map.selection.preview?.id {
                    Marker("目的地：" + destination.name, systemImage: "flag.fill", coordinate: destination.point.coordinate)
                        .tint(.indigo)
                }
                if let current = overlays.current {
                    Annotation("現在地", coordinate: current.coordinate) { PositionDot() }
                        .annotationTitles(.hidden)
                }
            }
            .mapControls {
                MapCompass()
                MapScaleView(anchorEdge: .leading)
            }
            .onMapCameraChange(frequency: .onEnd) { context in
                guard map.settings.background == .apple else { return }
                if position.positionedByUser { overlays.moved() }
                let c = context.camera.centerCoordinate
                let width = context.region.span.longitudeDelta
                guard CLLocationCoordinate2DIsValid(c), width.isFinite, width > 0 else { return }
                map.didMove(to: Viewport(center: GeoPoint(c.latitude, c.longitude), widthDegrees: width),
                            byUser: position.positionedByUser)
            }
            .onChange(of: map.cameraRequest) {
                position = .region(map.viewport.region)
            }
            .overlay {
                if map.drawing {
                    DrawingInput(points: $map.draft) { point in
                        guard let c = proxy.convert(point, from: .local) else { return nil }
                        return GeoPoint(c.latitude, c.longitude)
                    }
                }
            }
        }
    }
}

struct DrawingInput: View {
    @Binding var points: [GeoPoint]
    let convert: (CGPoint) -> GeoPoint?
    @State private var last: CGPoint?

    var body: some View {
        Color.clear.contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                let p = event.location
                if let last, hypot(last.x - p.x, last.y - p.y) < 3 { return }
                guard let geo = convert(p), geo.isValid else { return }
                if last == nil { points = [] }
                last = p
                points.append(geo)
            }.onEnded { _ in last = nil })
    }
}

struct PinView: View {
    let mark: Mark
    let edit: (Mark) -> Void

    var body: some View {
        Button { edit(mark) } label: {
            Image(systemName: mark.kind.icon)
                .font(.title)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, mark.ink.color)
                .shadow(radius: 2, y: 1)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(mark.kind.name)・\(mark.title)")
    }
}

struct PositionDot: View {
    var body: some View {
        Circle().fill(.blue).frame(width: 17, height: 17)
            .overlay(Circle().stroke(.white, lineWidth: 3))
            .shadow(radius: 3)
            .accessibilityLabel("現在地")
    }
}
