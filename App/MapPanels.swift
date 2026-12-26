import MopedCore
import SwiftUI

struct LayerSheet: View {
    @ObservedObject var map: MapCoordinator
    @ObservedObject var library: Library
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if let target = map.navigation.pending {
                    Section("案内中の地図切替") {
                        Text("現在の案内は「" + target.title + "」に引き継げません。")
                        Button("今の地図で案内を続ける") { map.resolveBackground(.stay) }
                        Button("案内を終了して切り替える") { map.resolveBackground(.endGuidance) }
                        Button("切り替えて新しい経路を準備") { map.resolveBackground(.prepareNewRoute) }
                    }
                }
                Section {
                    ForEach(BackgroundMap.allCases, id: \.self) { source in
                        Button {
                            map.chooseBackground(source)
                        } label: {
                            HStack {
                                Text(source.title).foregroundStyle(.primary)
                                Spacer()
                                if map.settings.background == source {
                                    Image(systemName: "checkmark").accessibilityLabel("選択中")
                                }
                            }
                        }
                        .accessibilityIdentifier("background." + source.rawValue)
                    }
                } header: {
                    Text("背景地図")
                } footer: {
                    if map.selection.destination != nil {
                        Text("背景を変えるとAppleの検索結果と目的地を解除します。")
                    }
                    Text("施設・住所の検索はAppleマップのみです。地理院地図は表示範囲のタイルを国土地理院から取得します。Googleマップは請求設定と利用条件の確認前です。")
                }
                Section("表示するレイヤー") {
                    Toggle("走行ログ", isOn: $map.settings.tracks)
                    Toggle("ピンとメモ", isOn: $map.settings.pins)
                    Toggle("手書き", isOn: $map.settings.strokes)
                    Toggle("通行禁止・注意", isOn: $map.settings.restrictions)
                    Picker("走行ログの期間", selection: $map.settings.periodDays) {
                        Text("すべて").tag(0)
                        Text("過去7日").tag(7)
                        Text("過去30日").tag(30)
                    }
                    .onChange(of: map.settings.periodDays) { library.selectedTrip = nil }
                    Picker("走行ログの移動手段", selection: $map.settings.travelFilter) {
                        Text("すべて").tag(nil as TravelMode?)
                        ForEach(TravelMode.allCases, id: \.self) { mode in
                            Text(mode.title).tag(Optional(mode))
                        }
                    }
                    .accessibilityLabel("走行ログの移動手段")
                    .accessibilityValue(map.settings.travelFilter?.title ?? "すべて")
                    .accessibilityIdentifier("layers.travelMode")
                    .onChange(of: map.settings.travelFilter) { library.selectedTrip = nil }
                    Button("走った道だけを白地図で見る") {
                        map.chooseBackground(.blank)
                        map.settings.tracks = true
                        map.settings.pins = false
                        map.settings.strokes = false
                        map.settings.restrictions = false
                        dismiss()
                    }
                }
                Section("地図と案内について") {
                    Link("出典：国土地理院・地理院タイル一覧",
                         destination: URL(string: "https://maps.gsi.go.jp/development/ichiran.html")!)
                    Text("原付の経路案内、通行可否の判定、二段階右折の案内には未対応です。現地の標識と交通規制を優先してください。")
                        .font(.footnote)
                }
            }
            .navigationTitle("地図とレイヤー")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完了") { dismiss() } }
        }
    }
}

struct SearchSheet: View {
    @ObservedObject var map: MapCoordinator
    let choose: (ApplePlace) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("施設名・住所", text: $map.query)
                            .focused($focused)
                            .submitLabel(.search)
                            .onSubmit(submit)
                            .onChange(of: map.query) { map.cancelSearch() }
                        Button("検索", action: submit)
                            .disabled(map.query.isEmpty || map.searching)
                    }
                } footer: {
                    Text("検索語と地図の表示範囲をAppleに送信します。候補はこの地図でのみ表示し、履歴に保存しません。")
                }
                if map.searching { ProgressView("検索中") }
                if let error = map.searchIssue { Text(error) }
                ForEach(map.places) { place in
                    Button {
                        choose(place)
                        dismiss()
                    } label: {
                        Label(place.name, systemImage: "mappin")
                    }
                }
            }
            .navigationTitle("Appleマップで検索")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("閉じる") { dismiss() } }
            .onAppear { focused = true }
            .onDisappear { map.cancelSearch() }
        }
    }

    private func submit() {
        focused = false
        map.searchPlaces()
    }
}

struct MarkEditor: View {
    @State var mark: Mark
    @ObservedObject var library: Library
    @ObservedObject var map: MapCoordinator
    let saved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var deleting = false
    @State private var failed = false
    @State private var busy = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("タイトル", text: $mark.title)
                    TextField("メモ", text: $mark.memo, axis: .vertical).lineLimit(3...8)
                    TextField("タグ（カンマ区切り）", text: $mark.tags)
                }
                Section {
                    Picker("扱い", selection: $mark.kind) {
                        ForEach(Mark.Kind.allCases, id: \.self) { kind in
                            Label(kind.name, systemImage: kind.icon).tag(kind)
                        }
                    }
                    .onChange(of: mark.kind) {
                        if mark.kind == .note { mark.restriction = nil }
                        if mark.kind == .prohibited { mark.ink = .red }
                        if mark.kind == .caution { mark.ink = .orange }
                    }
                    if mark.kind != .note {
                        Picker("理由", selection: restriction(\.reason)) {
                            ForEach(Mark.Reason.allCases, id: \.self) { Text($0.name).tag($0) }
                        }
                        if mark.supportsDirection {
                            Picker("対象方向", selection: restriction(\.direction)) {
                                ForEach(Mark.Direction.allCases, id: \.self) { Text($0.name).tag($0) }
                            }
                        }
                        TextField("条件（時間帯・曜日など）", text: restriction(\.condition))
                    }
                    Picker("色", selection: $mark.ink) {
                        ForEach(Mark.Ink.allCases, id: \.self) { ink in
                            Text(ink.name).tag(ink)
                        }
                    }
                    if !mark.isPin {
                        LabeledContent("線の太さ") {
                            Slider(value: $mark.width, in: 2...12, step: 1)
                        }
                    }
                } footer: {
                    if mark.kind != .note {
                        Text("注意は表示のみ。回避対象は自分が避けたい場所の記録です。自動迂回には未対応です。")
                    }
                }
                if library.marks.contains(where: { $0.id == mark.id }) {
                    Button("削除", role: .destructive) { deleting = true }
                }
                if failed { Text("保存内容を変更できません。").foregroundStyle(.red) }
            }
            .navigationTitle(mark.isPin ? "地点メモ" : (mark.tool?.title ?? "手書きの線"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { commit(delete: false) }.disabled(!mark.isValid)
                }
            }
            .disabled(busy)
            .confirmationDialog("地図から削除しますか？", isPresented: $deleting, titleVisibility: .visible) {
                Button("削除", role: .destructive) { commit(delete: true) }
            }
        }
    }

    private func restriction<T>(_ key: WritableKeyPath<Mark.Restriction, T>) -> Binding<T> {
        Binding(get: { (mark.restriction ?? .init())[keyPath: key] }, set: { value in
            var detail = mark.restriction ?? .init()
            detail[keyPath: key] = value
            mark.restriction = detail
        })
    }

    private func commit(delete: Bool) {
        busy = true
        Task {
            defer { busy = false }
            do {
                if delete {
                    try await library.deleteMark(mark.id)
                } else {
                    try await library.save(mark)
                    map.revealLayer(for: mark)
                }
                saved()
                dismiss()
            } catch {
                failed = true
            }
        }
    }
}
