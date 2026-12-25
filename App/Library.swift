import Foundation
import MopedCore
import SwiftUI

@MainActor
final class Library: ObservableObject {
    let journal: Journal
    @Published private(set) var trips: [Trip] = []
    @Published private(set) var marks: [Mark] = []
    @Published private(set) var lines: [TrackLine] = []
    @Published var selectedTrip: UUID?
    @Published var message: String?
    private var revision = UUID()

    init(journal: Journal) {
        self.journal = journal
        if journal.recoveredCount > 0 {
            message = "前回の記録は途中で中断しました。最後に保存した地点まで履歴に残っています。"
        }
    }

    func reload(settings: MapSettings) async {
        let token = UUID()
        revision = token
        do {
            let all = try await journal.trips().filter { !$0.isOpen }
            let savedMarks = try await journal.marks()
            let since = Date().addingTimeInterval(-Double(settings.periodDays) * 86400)
            let ids = all.filter { trip in
                if let selectedTrip { return selectedTrip == trip.id }
                return settings.periodDays == 0 || trip.startedAt >= since
            }.map(\.id)
            let paths = settings.tracks ? try await journal.lines(for: ids) : []
            guard token == revision else { return }
            trips = all
            marks = savedMarks
            lines = paths
        } catch {
            message = "保存したデータを読み込めません。"
        }
    }

    func save(_ mark: Mark) async throws {
        try await journal.save(mark)
        marks = try await journal.marks()
    }

    func deleteMark(_ id: UUID) async throws {
        try await journal.deleteMark(id)
        marks = try await journal.marks()
    }
}
