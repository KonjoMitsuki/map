import MopedCore
import SwiftUI
import UniformTypeIdentifiers

struct LibrarySheet: View {
    @ObservedObject var library: Library
    @ObservedObject var map: MapCoordinator
    @ObservedObject var recorder: LocationRecorder
    let focus: (GeoPoint) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var editing: Mark?
    @State private var deleting: Trip?
    @State private var deleteConfirmation = false
    @State private var deleteFailed = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        BackupView(library: library, map: map)
                    } label: {
                        Label("バックアップと復元", systemImage: "externaldrive")
                    }
                    .disabled(recorder.trip != nil || recorder.busy)
                } footer: {
                    if recorder.trip != nil { Text("記録を終了してからバックアップできます。") }
                }
                Section("走行履歴") {
                    if library.trips.isEmpty {
                        Text("終了した記録はここに表示されます。").foregroundStyle(.secondary)
                    }
                    ForEach(library.trips) { trip in
                        NavigationLink {
                            TripDetail(id: trip.id, library: library, map: map) { point in
                                map.settings.tracks = true
                                library.selectedTrip = trip.id
                                focus(point)
                                dismiss()
                            }
                        } label: {
                            TripSummary(trip: trip)
                        }
                        .accessibilityLabel("\(trip.startedAt.formatted(date: .abbreviated, time: .shortened))、\(trip.effectiveTravelMode.title)、\(String(format: "%.2f km", trip.distanceMeters / 1000))" + (trip.state == .interrupted ? "、中断" : "") + (trip.gapCount > 0 ? "、欠測あり" : ""))
                        .accessibilityIdentifier("history.trip")
                        .swipeActions {
                            Button("削除", role: .destructive) {
                                deleting = trip
                                deleteConfirmation = true
                            }
                        }
                    }
                }
                Section("地点メモと手書き") {
                    if library.marks.isEmpty { Text("まだ書き込みはありません。").foregroundStyle(.secondary) }
                    ForEach(library.marks) { mark in
                        HStack {
                            Button { editing = mark } label: {
                                Label(mark.title, systemImage: mark.kind.icon).foregroundStyle(mark.ink.color)
                            }
                            .buttonStyle(.borderless)
                            Spacer()
                            Button("地図で見る") {
                                map.revealLayer(for: mark)
                                focus(mark.points[0])
                                dismiss()
                            }
                            .font(.subheadline).buttonStyle(.borderless)
                        }
                    }
                }
            }
            .navigationTitle("記録とメモ")
            .toolbar { Button("閉じる") { dismiss() } }
            .sheet(item: $editing) { mark in MarkEditor(mark: mark, library: library, map: map, saved: {}) }
            .confirmationDialog("この走行履歴と測位点を削除しますか？",
                                isPresented: $deleteConfirmation, titleVisibility: .visible) {
                Button("削除", role: .destructive) {
                    guard let deleting else { return }
                    Task {
                        do {
                            try await library.journal.deleteTrip(deleting.id)
                            if library.selectedTrip == deleting.id { library.selectedTrip = nil }
                            await library.reload(settings: map.settings)
                        } catch { deleteFailed = true }
                    }
                }
            }
            .alert("履歴を削除できません", isPresented: $deleteFailed) { Button("閉じる") {} }
        }
    }
}

private struct TripSummary: View {
    let trip: Trip
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(trip.startedAt.formatted(date: .abbreviated, time: .shortened)).font(.headline)
            HStack {
                Text(String(format: "%.2f km", trip.distanceMeters / 1000))
                if let mode = trip.travelMode { Text(mode.title) }
                if trip.state == .interrupted { Text("中断").foregroundStyle(.red) }
                if trip.gapCount > 0 { Text("欠測あり").foregroundStyle(.orange) }
            }
            .font(.subheadline)
        }
    }
}

private struct TripDetail: View {
    let id: UUID
    @ObservedObject var library: Library
    @ObservedObject var map: MapCoordinator
    let show: (GeoPoint) -> Void
    @State private var savingMode = false
    @State private var modeError = false

    var body: some View {
        Form {
            if let trip = library.trips.first(where: { $0.id == id }) {
                Section {
                    Picker("移動手段", selection: Binding(get: { trip.effectiveTravelMode }, set: save)) {
                        ForEach(TravelMode.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .accessibilityLabel("移動手段")
                    .accessibilityValue(trip.effectiveTravelMode.title)
                    .accessibilityIdentifier("trip.travelMode")
                    .disabled(savingMode)
                }
                Section {
                    LabeledContent("開始", value: trip.startedAt.formatted(date: .abbreviated, time: .shortened))
                    LabeledContent("距離", value: String(format: "%.2f km", trip.distanceMeters/1000))
                    LabeledContent("経過時間", value: duration(trip.elapsed))
                    LabeledContent("移動時間", value: duration(trip.movingSeconds))
                    LabeledContent("移動時の平均", value: trip.averageKmh.map { String(format: "%.1f km/h", $0) } ?? "算出不可")
                    LabeledContent("有効点 / 除外点", value: "\(trip.usableCount) / \(trip.rejectedCount)")
                    LabeledContent("欠測区間", value: "\(trip.gapCount)")
                    LabeledContent("背景で受信した有効点", value: "\(trip.backgroundCount)")
                    if let last = trip.lastUsable {
                        LabeledContent("最終測位", value: last.time.formatted(date: .abbreviated, time: .standard))
                        Button("この経路を地図で見る") { show(last.point) }
                    } else { Text("有効な測位点はありません。").foregroundStyle(.secondary) }
                }
            }
        }
        .navigationTitle("走行の詳細")
        .alert("移動手段を保存できません", isPresented: $modeError) { Button("閉じる") {} }
    }

    private func save(_ mode: TravelMode) {
        guard !savingMode else { return }
        savingMode = true
        Task {
            defer { savingMode = false }
            do {
                try await library.journal.setTravelMode(mode, for: id)
                await library.reload(settings: map.settings)
            } catch { modeError = true }
        }
    }

    private func duration(_ seconds: TimeInterval) -> String {
        let value = Int(seconds)
        return String(format: "%d:%02d:%02d", value / 3600, value / 60 % 60, value % 60)
    }
}

private struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let content = configuration.file.regularFileContents else { throw TripError.invalidData }
        data = content
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct BackupView: View {
    @ObservedObject var library: Library
    @ObservedObject var map: MapCoordinator
    @State private var exporting = false
    @State private var importing = false
    @State private var busy = false
    @State private var document: BackupDocument?
    @State private var suggestedName = "MopedMap-backup"
    @State private var exportedName: String?
    @State private var pending: Data?
    @State private var confirm = false
    @State private var result: String?

    var body: some View {
        Form {
            Section {
                Button("JSONを書き出す") { prepareExport() }
                    .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                                  defaultFilename: suggestedName) { outcome in
                        document = nil
                        switch outcome {
                        case .success(let url): exportedName = url.lastPathComponent; result = "書き出しました。"
                        case .failure(let error): result = (error as? CocoaError)?.code == .userCancelled ? nil : "書き出せませんでした。"
                        }
                    }
                Button("JSONから復元する") { importing = true }
                    .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { outcome in
                        switch outcome {
                        case .success(let url): read(url)
                        case .failure(let error): result = (error as? CocoaError)?.code == .userCancelled ? nil : "ファイルを開けません。"
                        }
                    }
            } footer: {
                Text("走行履歴、地点メモ、手書きが対象です。位置情報を含む暗号化されていないファイルです。保存先を確認してください。上限は32 MiBです。")
            }
            .disabled(busy)
            if busy { ProgressView() }
            if let result {
                Text(result)
                    .accessibilityValue(result == "書き出しました。" ? (exportedName ?? "") : "")
            }
        }
        .navigationTitle("バックアップと復元")
        .confirmationDialog("まだ端末にない記録を追加しますか？", isPresented: $confirm, titleVisibility: .visible) {
            Button("復元する") { restore() }
            Button("キャンセル", role: .cancel) { pending = nil }
        } message: {
            Text("同じ記録は読み飛ばします。同じIDで内容が異なる場合、復元全体を取り消します。")
        }
    }

    private func prepareExport() {
        // Allow several backups without targeting the same file on every export.
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.dateFormat = "yyyyMMdd-HHmmss"
        suggestedName = "MopedMap-backup-" + clock.string(from: .now) + "-" + UUID().uuidString.prefix(8)
        exportedName = nil
        result = nil
        busy = true
        Task {
            defer { busy = false }
            do {
                document = BackupDocument(data: try await library.journal.exportBackup())
                exporting = true
            } catch {
                result = "書き出せません。記録の終了とデータの容量を確認してください。"
            }
        }
    }

    private func read(_ url: URL) {
        busy = true
        Task {
            defer { busy = false }
            do {
                pending = try await Task.detached {
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    return try BackupFileInput.read(url)
                }.value
                confirm = true
            } catch {
                result = "読み込めません。ファイルと容量を確認してください。"
            }
        }
    }

    private func restore() {
        guard let data = pending else { return }
        pending = nil
        busy = true
        Task {
            defer { busy = false }
            do {
                let added = try await library.journal.restore(data)
                await library.reload(settings: map.settings)
                result = "\(added)件を追加しました。"
            } catch TripError.conflict {
                result = "同じIDで内容の異なるデータがあります。復元を取り消しました。"
            } catch {
                result = "復元できません。ファイルの形式と空き容量を確認してください。"
            }
        }
    }
}
