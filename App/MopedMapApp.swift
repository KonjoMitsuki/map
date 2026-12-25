import SwiftUI
import MopedCore

@main
struct MopedMapApp: App {
    var body: some Scene {
        WindowGroup { StartupView() }
    }
}

private struct StartupView: View {
    @State private var journal: Journal?
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        Group {
            if let journal {
                MapScreen(journal: journal)
            } else if failed {
                ContentUnavailableView {
                    Label("記録を開けません", systemImage: "externaldrive.badge.exclamationmark")
                } description: {
                    Text("iPhoneのロックを解除し、空き容量を確認してください。")
                } actions: {
                    Button("再試行") { attempt += 1 }
                }
            } else {
                ProgressView("地図を準備中")
            }
        }
        .task(id: attempt) {
            guard journal == nil else { return }
            failed = false
            do {
                journal = try await Task.detached { try openJournal() }.value
            } catch {
                failed = true
            }
        }
    }
}

private func openJournal() throws -> Journal {
    let files = FileManager.default
    var folder = try files.url(for: .applicationSupportDirectory, in: .userDomainMask,
                               appropriateFor: nil, create: true).appendingPathComponent("MopedMap")
    // ロック中も保存できる保護クラス。本人が書き出すまで端末のバックアップから除外する。
    let protection: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
    try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: protection)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try folder.setResourceValues(values)
    let url = folder.appendingPathComponent("journal.sqlite")
    let journal = try Journal(url: url)
    try files.setAttributes(protection, ofItemAtPath: url.path)
    return journal
}
