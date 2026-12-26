import MopedCore
import SwiftUI

/// 地点を組み合わせても道路網のない状態で候補・音声・予想時間を生成しない。
struct RouteEndpointSheet: View {
    @ObservedObject var console: CourseConsole
    @ObservedObject var map: MapCoordinator
    @ObservedObject var recorder: LocationRecorder
    @ObservedObject var library: Library
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section { NavigationLink("端末内ナビ") { NavigationConsole(console:console,map:map,recorder:recorder,library:library) } }
                Section("出発地") {
                    Text(map.endpoints.origin?.name ?? "未選択")
                    TimelineView(.periodic(from: .now, by: 5)) { context in
                        if let stop = RouteEndpoints.current(recorder.current, at: context.date) {
                            Button("現在地を出発地にする") { map.endpoints.origin = stop }
                        } else if recorder.needsSettings {
                            Text("位置情報の使用が許可されていません。地図の中心かピンを選べます。")
                        } else if recorder.following {
                            Text("現在地を測位中…")
                        } else {
                            Button("現在地の追従を開始") { recorder.request(.follow) }
                        }
                    }
                    Button("地図の中心を出発地にする") {
                        map.endpoints.origin = .init(name:"地図の中心", point:map.viewport.center, source:.mapCenter(map.settings.background))
                    }
                    pins(origin: true)
                }
                Section("目的地") {
                    Text(map.endpoints.destination?.name ?? "未選択")
                    Button("地図の中心を目的地にする") {
                        map.clearDestination()
                        map.endpoints.destination = .init(name:"地図の中心", point:map.viewport.center, source:.mapCenter(map.settings.background))
                    }
                    pins(origin: false)
                }
                Section("経路候補") {
                    switch map.endpoints.state {
                    case .needsOrigin: Text("出発地を選んでください。")
                    case .needsDestination: Text("目的地を選んでください。")
                    case .sameLocation: Text("出発地と目的地が同じです。")
                    case .noMopedProvider: Text("第一種原付用の道路・規制データがないため、経路・所要時間は表示できません。")
                    }
                }
                if map.endpoints.origin != nil || map.endpoints.destination != nil {
                    Button("両方の地点を解除") { map.clearDestination(); map.endpoints = .init() }
                }
            }
            .navigationTitle("経路の地点")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("閉じる") { dismiss() } } }
        }
    }
    @ViewBuilder private func pins(origin: Bool) -> some View {
        let pins = library.marks.filter { $0.isPin && $0.kind == .note }
        if !pins.isEmpty {
            Menu("保存したピンから選ぶ") {
                ForEach(pins) { pin in
                    Button(pin.title.isEmpty ? "名称未設定のピン" : pin.title) {
                        guard let point = pin.points.first,
                              let stop = RouteEndpoints.Stop(name:pin.title.isEmpty ? "名称未設定のピン" : pin.title,point:point,source:.user) else { return }
                        if origin { map.endpoints.origin = stop } else { map.clearDestination(); map.endpoints.destination = stop }
                    }
                }
            }
        }
    }
}
