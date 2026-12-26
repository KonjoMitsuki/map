import MopedCore
import SwiftUI

private enum Panel: Identifiable {
    case layers, search, library, endpoints, mark(Mark)

    var id: String {
        switch self {
        case .layers: "layers"
        case .search: "search"
        case .library: "library"
        case .endpoints: "endpoints"
        case .mark(let mark): mark.id.uuidString
        }
    }
}

struct MapScreen: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @StateObject private var recorder: LocationRecorder
    @StateObject private var library: Library
    @StateObject private var console = CourseConsole()
    @StateObject private var map = MapCoordinator()
    @State private var panel: Panel?
    @State private var pinning = false
    @State private var confirmFinish = false

    init(journal: Journal) {
        _recorder = StateObject(wrappedValue: LocationRecorder(journal: journal))
        _library = StateObject(wrappedValue: Library(journal: journal))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            notices
            MapRenderer(map: map, overlays: overlays)
                .id(map.settings.background)
                .overlay {
                    if pinning {
                        Image(systemName: "plus.circle")
                            .font(.title).foregroundStyle(.indigo).background(.regularMaterial, in: Circle())
                            .allowsHitTesting(false)
                    }
                }
            if map.settings.background == .standard || map.settings.background == .pale {
                Link("出典：国土地理院（地理院タイル）",
                     destination: URL(string: "https://maps.gsi.go.jp/development/ichiran.html")!)
                    .font(.caption).padding(6).frame(maxWidth: .infinity, alignment: .trailing)
                    .background(.regularMaterial)
            }
            controls
        }
        .tint(.indigo)
        .sheet(item: $panel) { sheet in
            switch sheet {
            case .endpoints:
                RouteEndpointSheet(console: console, map: map, recorder: recorder, library: library)
            case .layers:
                LayerSheet(map: map, library: library)
                    .presentationDetents([.medium, .large])
            case .search:
                SearchSheet(map: map) { place in
                    recorder.stopFollowing()
                    map.select(place)
                }
                .presentationDetents([.medium, .large])
            case .library:
                LibrarySheet(library: library, map: map, recorder: recorder) { point in
                    recorder.stopFollowing()
                    map.center(on: point, width: 0.018)
                }
            case .mark(let mark):
                MarkEditor(mark: mark, library: library, map: map) {
                    cancelEditing()
                }
            }
        }
        .onChange(of: phase, initial: true) { _, value in
            recorder.sceneChanged(value)
            if value == .background && console.active { console.stop("バックグラウンドになったため、案内を終了しました。走行記録は別に継続します。"); map.clearNavigationPreparation() }
        }
        .task(id: console.active) {
            guard console.active, !console.demo else {return}
            while !Task.isCancelled {
                try? await Task.sleep(for:.seconds(2))
                if Task.isCancelled {return}
                console.checkFreshness()
            }
        }
        .onChange(of: library.marks) { _, marks in console.checkMarks(marks) }
        .onChange(of: console.active) { _, active in
            if !active { recorder.stopNavigationLocation() }
            if !active, case .guiding = map.navigation.state {map.clearNavigationPreparation()}
        }
        .onChange(of: map.navigation.state) { _, state in
            if case .guiding = state {return}
            if console.active {console.stop("背景地図を変更したため案内を終了しました。")}
        }
        .onChange(of: recorder.current) { _, fix in
            console.live(fix)
            if recorder.following, let fix { map.center(on: fix.point) }
        }
        .onChange(of: recorder.following) { _, following in
            if following, let fix = recorder.current { map.center(on: fix.point) }
        }
        .onChange(of: recorder.lastClosed) {
            library.selectedTrip = nil
            reload()
        }
        .onChange(of: map.settings.periodDays) { reload() }
        .onChange(of: map.settings.travelFilter) { reload() }
        .onChange(of: map.settings.tracks) { reload() }
        .onChange(of: library.selectedTrip) { reload() }
        .task { await library.reload(settings: map.settings) }
        .confirmationDialog("今回の記録を終了しますか？", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("終了して履歴に保存") { recorder.finish() }
            Button("キャンセル", role: .cancel) {}
        }
    }

    private var overlays: Overlays {
        Overlays(approvedRoute: !console.demo && map.settings.background == .blank ? console.session?.course.shape ?? [] : [],
                 history: map.settings.tracks ? library.lines : [],
                 live: map.settings.tracks ? recorder.liveLines : [],
                 marks: library.marks.filter(map.isVisible),
                 current: recorder.current?.point,
                 edit: { if !pinning && !map.drawing { panel = .mark($0) } },
                 moved: { if recorder.following { recorder.stopFollowing() } })
    }

    private func reload() {
        Task { await library.reload(settings: map.settings) }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button { panel = .layers } label: {
                Label(map.settings.background.title, systemImage: "square.3.layers.3d")
                    .font(.headline).lineLimit(1).minimumScaleFactor(0.75)
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("map.layers")
            Spacer(minLength: 0)
            icon("経路の地点", "point.topleft.down.to.point.bottomright.curvepath") { panel = .endpoints }
            if map.settings.background.canSearchApple {
                icon("地点を検索", "magnifyingglass") { panel = .search }
            }
            icon(recorder.following ? "現在地の追従を解除" : "現在地を追従",
                 recorder.following ? "location.fill" : "location") { recorder.request(.follow) }
        }
        .disabled(map.drawing || pinning)
        .padding(.horizontal, 14)
        .padding(.vertical, 3)
        .background(.bar)
    }

    private func icon(_ text: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.title3.weight(.medium)).frame(width: 44, height: 44)
        }
        .accessibilityLabel(text)
    }

    @ViewBuilder private var notices: some View {
        if console.active {notice(console.demo ? "架空コースの練習中" : "端末内で案内中", action:"経路を開く"){panel = .endpoints}}
        if map.bookmarkWriteFailed {
            warning("地図の表示範囲を保存できません。走行記録の保存とは別です。")
        }
        if map.navigation.state == .requiresNewRoute {
            notice("前の案内は終了しました。新しい地図で地点を選んでください。", action: "地点を確認") {
                map.clearNavigationPreparation()
                panel = .endpoints
            }
        }
        if let message = library.message {
            notice(message, action: "閉じる") { library.message = nil }
        }
        if recorder.needsSettings {
            notice(recorder.issue ?? "位置情報が使えません。設定で許可を確認してください。", action: "設定") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        } else if let issue = recorder.issue {
            warning(issue)
        } else if recorder.reducedAccuracy && (recorder.following || recorder.recording) {
            warning("正確な位置情報がオフです。精度の低い点は集計から除外します。")
        }
        if map.tiles.failed && (map.settings.background == .standard || map.settings.background == .pale) {
            VStack(alignment: .leading, spacing: 0) {
                Text("一部の地理院タイルを表示できません。").font(.footnote)
                HStack {
                    Button("再読み込み") { map.retryTiles() }.frame(minHeight: 44)
                    Spacer()
                    Button("白地図へ") {
                        map.chooseBackground(.blank)
                        if map.navigation.pending != nil { panel = .layers }
                    }.frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 14).background(.bar)
        } else if map.offline {
            warning("オフラインです。背景地図や地点検索を利用できない場合があります。")
        }
        if let place = map.selection.preview, map.settings.background.canSearchApple {
            VStack(alignment: .leading, spacing: 0) {
                Text("検索地点：\(place.name)").font(.subheadline).lineLimit(2)
                HStack {
                    Button("閉じる") { map.select(nil) }.frame(minHeight: 44)
                    Spacer()
                    Button(map.selection.destination == nil ? "目的地にする" : "目的地を変更") {
                        map.confirmDestination()
                    }.buttonStyle(.borderedProminent)
                }
            }
            .padding(.horizontal, 14).background(.bar)
        } else if let destination = map.selection.destination, map.settings.background.canSearchApple {
            notice("目的地：\(destination.name)（経路案内は未対応）", action: "解除") {
                map.clearDestination()
            }
        } else if library.selectedTrip != nil && map.settings.tracks {
            notice("選択した記録を表示中", action: "選択解除") { library.selectedTrip = nil }
        }
    }

    private func warning(_ text: String) -> some View {
        Text(text).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
            .padding(10).background(Color.orange.opacity(0.16))
    }

    private func notice(_ text: String, action: String, perform: @escaping () -> Void) -> some View {
        HStack {
            Text(text).font(.footnote).lineLimit(3)
            Spacer()
            Button(action, action: perform).font(.subheadline.bold()).fixedSize()
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 14).background(Color(uiColor: .secondarySystemBackground))
    }

    private var controls: some View {
        VStack(spacing: 6) {
            if let trip = recorder.trip {
                TripStatus(trip: trip, failed: recorder.storageFailed)
            }
            if map.drawing || pinning {
                Text(pinning ? "地図を動かして中央の印を合わせます" : (map.drawingTool == .outline ? "囲みたい範囲を指でなぞります" : "指で線を描きます。描き直すと前の線を消します"))
                    .font(.footnote)
                HStack {
                    Button("キャンセル", action: cancelEditing)
                    Spacer()
                    Button(pinning ? "ここにピンを置く" : "\(map.drawingTool.title)を保存") {
                        if pinning {
                            panel = .mark(Mark(points: [map.viewport.center], title: ""))
                        } else if let mark = Mark.drawing(tool: map.drawingTool, points: map.draft, title: map.drawingTool.title) {
                            panel = .mark(mark)
                        }
                    }
                    .disabled(map.drawing && !map.drawingTool.accepts(map.draft))
                    .buttonStyle(.borderedProminent)
                }
            } else {
                HStack(spacing: 10) {
                    Menu {
                        Button("ピンを追加", systemImage: "mappin.and.ellipse") {
                            recorder.stopFollowing()
                            pinning = true
                        }
                        ForEach(Mark.Tool.allCases, id: \.self) { tool in
                            Button("\(tool.title)を描く", systemImage: tool.icon) {
                                recorder.stopFollowing()
                                map.drawingTool = tool
                                map.draft = []
                                map.drawing = true
                            }
                        }
                    } label: {
                        Image(systemName: "pencil.tip.crop.circle").font(.title2).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("地図に書き込む")
                    .disabled(recorder.recording)
                    recordingButtons
                        .disabled(recorder.busy || recorder.storageFailed)
                    icon("走行履歴・メモ・バックアップ", "clock.arrow.circlepath") { panel = .library }
                }
                if recorder.trip == nil {
                    Text("記録中は画面ロック後も位置情報を保存します")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.bar)
    }

    @ViewBuilder private var recordingButtons: some View {
        if recorder.trip == nil {
            Button { recorder.request(.record) } label: {
                Label("記録開始", systemImage: "record.circle")
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.borderedProminent)
        } else {
            Button {
                if recorder.recording { recorder.pause() } else { recorder.request(.resume) }
            } label: {
                Text(recorder.recording ? "一時停止" : "再開")
                    .font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.borderedProminent)
            Button("終了", role: .destructive) { confirmFinish = true }
                .buttonStyle(.bordered).controlSize(.large)
        }
    }

    private func cancelEditing() {
        map.drawing = false
        map.draft = []
        pinning = false
    }
}

private struct TripStatus: View {
    let trip: Trip
    let failed: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let end = failed ? trip.updatedAt : context.date
            let seconds = max(0, Int(end.timeIntervalSince(trip.startedAt)))
            let delay = end.timeIntervalSince(trip.lastUsable?.time ?? trip.startedAt)
            HStack {
                Text(failed ? "保存中断" : (trip.state == .paused ? "休止中" : "記録中"))
                    .foregroundStyle(failed ? Color.red : Color.indigo)
                Spacer()
                Text(String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60))
                Spacer()
                Text(String(format: "%.2f km", trip.distanceMeters / 1000))
            }
            .font(.headline.monospacedDigit())
            if !failed && trip.state == .recording {
                if delay > 30 {
                    Text("有効な測位が30秒以上ありません").font(.footnote).foregroundStyle(.orange)
                } else if trip.usableCount == 0 {
                    Text("最初の測位を待っています").font(.footnote)
                }
            }
        }
    }
}
