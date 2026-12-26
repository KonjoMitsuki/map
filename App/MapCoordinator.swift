import MapKit
import MopedCore
import Network
import SwiftUI

extension GeoPoint {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

extension BackgroundMap {
    var title: String {
        switch self {
        case .apple: "Appleマップ"
        case .standard: "地理院地図・標準"
        case .pale: "地理院地図・淡色"
        case .blank: "開拓白地図"
        }
    }
}

extension Mark.Ink {
    var color: Color {
        switch self {
        case .blue: .blue
        case .red: .red
        case .orange: .orange
        case .purple: .purple
        }
    }

    var name: String {
        switch self {
        case .blue: "青"
        case .red: "赤"
        case .orange: "オレンジ"
        case .purple: "紫"
        }
    }
}

extension Mark.Tool {
    var title: String {
        switch self { case .pen: "線"; case .outline: "囲み"; case .highlighter: "マーカー" }
    }
    var icon: String {
        switch self { case .pen: "pencil.tip"; case .outline: "lasso"; case .highlighter: "highlighter" }
    }
}

extension Mark.Reason {
    var name: String {
        switch self {
        case .unspecified: "指定なし"
        case .trafficRestriction: "通行規制"
        case .danger: "危険箇所"
        case .steep: "急坂"
        }
    }
}
extension Mark.Direction {
    var name: String {
        switch self { case .both: "両方向"; case .drawn: "描いた方向"; case .reverse: "逆方向" }
    }
}

extension Mark.Kind {
    var name: String {
        switch self {
        case .note: "メモ"
        case .caution: "注意"
        case .prohibited: "回避対象"
        }
    }

    var icon: String {
        switch self {
        case .note: "mappin.circle.fill"
        case .caution: "exclamationmark.triangle.fill"
        case .prohibited: "minus.circle.fill"
        }
    }
}

extension TravelMode {
    var title: String {
        switch self {
        case .unclassified: "未分類"
        case .moped: "原付"
        case .bicycle: "自転車"
        case .walking: "徒歩"
        case .other: "その他"
        }
    }
}

struct MapSettings: Codable {
    var background = BackgroundMap.apple
    var pins = true
    var strokes = true
    var restrictions = true
    var tracks = true
    var periodDays = 0
    var travelFilter: TravelMode?
}

@MainActor
final class MapCoordinator: ObservableObject {
    @Published var settings: MapSettings {
        didSet {
            if oldValue.background != settings.background {
                cancelSearch()
                selection.clear()
                endpoints.changingBackground(to: settings.background)
                tiles.reset()
            }
            if let data = try? JSONEncoder().encode(settings) {
                UserDefaults.standard.set(data, forKey: "mapSettings")
            }
        }
    }
    @Published var viewport = Viewport(center: GeoPoint(35.6812, 139.7671), widthDegrees: 0.025)
    @Published private(set) var cameraRequest = UUID()
    @Published var drawing = false
    @Published var drawingTool = Mark.Tool.pen
    @Published var draft: [GeoPoint] = []
    @Published private(set) var tiles = TileRecovery()
    @Published private(set) var offline = false

    @Published private(set) var navigation = NavigationMapGate()
    func beginGuidance(on allowed:Set<BackgroundMap>) -> Bool { navigation.begin(on:settings.background,allowed:allowed) }
    func clearNavigationPreparation() { navigation.end() }
    func chooseBackground(_ target: BackgroundMap) {
        if let allowed = navigation.request(target) { settings.background = allowed }
    }
    func resolveBackground(_ decision: NavigationMapGate.Resolution) {
        if let target = navigation.resolve(decision) { settings.background = target }
    }

    @Published var endpoints = RouteEndpoints()
    @Published var query = ""
    @Published private(set) var places: [ApplePlace] = []
    @Published private(set) var selection = ApplePlaceSelection()
    @Published private(set) var searching = false
    @Published private(set) var searchIssue: String?
    private var search: MKLocalSearch?
    private let network = NWPathMonitor()

    private let bookmark: ViewportBookmark?
    @Published private(set) var bookmarkWriteFailed = false

    // StartupViewが作成したバックアップ対象外のアプリ専用フォルダを使う。
    init() {
        bookmark = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first.map { ViewportBookmark(url: $0.appendingPathComponent("MopedMap/viewport.json")) }
        if let data = UserDefaults.standard.data(forKey: "mapSettings"),
           let saved = try? JSONDecoder().decode(MapSettings.self, from: data) {
            settings = saved
        } else {
            settings = MapSettings()
        }
        if let saved = bookmark?.read() { viewport = saved }
        network.pathUpdateHandler = { [weak self] path in
            let disconnected = path.status != .satisfied
            Task { @MainActor in self?.offline = disconnected }
        }
        network.start(queue: DispatchQueue(label: "MopedMap.Network"))
    }

    deinit { network.cancel() }

    func center(on point: GeoPoint, width: Double? = nil) {
        viewport = Viewport(center: point, widthDegrees: width ?? viewport.widthDegrees)
        cameraRequest = UUID()
    }

    func didMove(to newViewport: Viewport, byUser: Bool) {
        viewport = newViewport
        // 自動追従・検索結果の選択・初回描画では外部地点や現在地を永続化しない。
        guard byUser else { return }
        do {
            guard let bookmark else { throw CocoaError(.fileNoSuchFile) }
            try bookmark.write(newViewport)
            bookmarkWriteFailed = false
        } catch { bookmarkWriteFailed = true }
    }

    func cancelSearch() {
        search?.cancel()
        search = nil
        searching = false
        places = []
        searchIssue = nil
    }

    func searchPlaces() {
        cancelSearch()
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard settings.background.canSearchApple, !text.isEmpty else { return }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        request.region = viewport.region
        let operation = MKLocalSearch(request: request)
        search = operation
        searching = true
        operation.start { [weak self, weak operation] response, error in
            guard let self, let operation, self.search === operation,
                  self.settings.background.canSearchApple else { return }
            self.search = nil
            self.searching = false
            self.places = (response?.mapItems ?? []).compactMap { item -> ApplePlace? in
                let coordinate: CLLocationCoordinate2D
                if #available(iOS 26, *) {
                    coordinate = item.location.coordinate
                } else {
                    coordinate = item.placemark.coordinate
                }
                let point = GeoPoint(coordinate.latitude, coordinate.longitude)
                guard point.isValid else { return nil }
                return ApplePlace(name: item.name ?? text, point: point)
            }
            if self.places.isEmpty {
                self.searchIssue = error == nil ? "候補が見つかりません。" : "検索に失敗しました。通信状態と検索語を確認してください。"
            }
        }
    }

    func select(_ place: ApplePlace?) {
        guard settings.background.canSearchApple else { return }
        selection.show(place, on: settings.background)
        if let place { center(on: place.point, width: 0.008) }
    }

    func retryTiles() { tiles.reset() }
    func reportTileFailure(_ id: UUID) { tiles.reportFailure(from: id) }

    func confirmDestination() {
        selection.confirm(on: settings.background)
        if let place = selection.destination {
            endpoints.destination = .init(name: place.name, point: place.point, source: .apple)
        }
    }
    func clearDestination() {
        selection.clear()
        if endpoints.destination?.source == .apple { endpoints.destination = nil }
    }

    func isVisible(_ mark: Mark) -> Bool {
        if mark.kind != .note { return settings.restrictions }
        return mark.isPin ? settings.pins : settings.strokes
    }

    func revealLayer(for mark: Mark) {
        if mark.kind != .note { settings.restrictions = true }
        else if mark.isPin { settings.pins = true }
        else { settings.strokes = true }
    }
}

extension Viewport {
    var region: MKCoordinateRegion {
        let width = min(180, max(0.00001, widthDegrees))
        return MKCoordinateRegion(center: center.coordinate,
                                  span: MKCoordinateSpan(latitudeDelta: width / 4, longitudeDelta: width))
    }
}
