import Foundation

public enum BackgroundMap: String, CaseIterable, Codable, Sendable {
    case apple, standard, pale, blank

    public var canSearchApple: Bool { self == .apple }
}

/// 外部の施設検索結果はこの型に変換しない。点ならピン、2点以上なら手書きの線。
public struct Mark: Identifiable, Codable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case note, caution, prohibited }
    public enum Ink: String, Codable, CaseIterable, Sendable { case blue, orange, red, purple }

    public let id: UUID
    public let points: [GeoPoint]
    public let createdAt: Date
    public var title: String
    public var memo = ""
    public var tags = ""
    public var kind: Kind = .note
    public var ink: Ink = .blue
    public var width: Double = 4

    public init(points: [GeoPoint], title: String) {
        id = UUID()
        createdAt = Date()
        self.points = points
        self.title = title
    }

    public var isPin: Bool { points.count == 1 }
    public var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !points.isEmpty && points.allSatisfy(\.isValid) && (1...16).contains(width)
    }
}

/// 走行ログの表示用データ。区間が変わるたびに新しい線を作る。
public struct TrackLine: Identifiable, Sendable {
    public let id = UUID()
    public let segment: Int
    public private(set) var points: [GeoPoint]

    public static func append(_ samples: [Sample], to lines: inout [Self]) {
        for sample in samples where sample.quality == .usable {
            if lines.last?.segment != sample.segment {
                lines.append(Self(segment: sample.segment, points: []))
            }
            lines[lines.count - 1].points.append(sample.fix.point)
        }
    }

    public mutating func thin(limit: Int = 1500) {
        guard limit >= 2, points.count > limit else { return }
        let step = Double(points.count - 1) / Double(limit - 1)
        points = (0..<limit).map { points[Int((Double($0) * step).rounded())] }
    }
}
