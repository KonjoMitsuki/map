import Foundation

public enum BackgroundMap: String, CaseIterable, Codable, Sendable {
    case apple, standard, pale, blank

    public var canSearchApple: Bool { self == .apple }
}

/// 外部の施設検索結果はこの型に変換しない。点ならピン、2点以上なら手書きの線。
public struct Mark: Identifiable, Codable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case note, caution, prohibited }
    public enum Ink: String, Codable, CaseIterable, Sendable { case blue, orange, red, purple }

    public enum Tool: String, Codable, CaseIterable, Sendable {
        case pen, outline, highlighter

        public var defaultWidth: Double { self == .highlighter ? 10 : 4 }
        public var opacity: Double { self == .highlighter ? 0.5 : 1 }
        public func displayPoints(_ points: [GeoPoint]) -> [GeoPoint] {
            guard self == .outline, points.count >= 3, let first = points.first, first != points.last else { return points }
            return points + [first]
        }

        public func accepts(_ points: [GeoPoint]) -> Bool {
            guard let a = points.first, let b = points.first(where: { $0 != a }),
                  points.allSatisfy(\.isValid) else { return false }
            guard self == .outline else { return true }
            // 1本の直線や重なった点を囲みとして保存しない。
            return points.contains { p in
                abs((b.longitude - a.longitude) * (p.latitude - a.latitude) -
                    (b.latitude - a.latitude) * (p.longitude - a.longitude)) > 1e-14
            }
        }
    }

    // v1の既存メモ・バックアップにはtoolがなく、従来どおりの点・線として扱う。
    public var tool: Tool?
    public enum Reason: String, Codable, CaseIterable, Sendable {
        case unspecified, trafficRestriction, danger, steep
    }
    public enum Direction: String, Codable, CaseIterable, Sendable { case both, drawn, reverse }
    public struct Restriction: Codable, Equatable, Sendable {
        public var reason: Reason = .unspecified
        public var direction: Direction = .both
        public var condition: String = ""
        public init() {}
    }
    // 保存は本人の観察だけ。公的規制の確認・ルート計算の結果ではない。
    public var restriction: Restriction?
    public var avoidanceRequested: Bool { kind == .prohibited }
    public var supportsDirection: Bool { !isPin && tool != .outline && points.first != points.last }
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

    public static func drawing(tool: Tool, points: [GeoPoint], title: String) -> Mark? {
        guard tool.accepts(points) else { return nil }
        var result = Mark(points: tool.displayPoints(points), title: title)
        result.tool = tool
        result.width = tool.defaultWidth
        result.ink = tool == .highlighter ? .orange : .blue
        return result
    }

    public var isPin: Bool { points.count == 1 }
    public var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (restriction == nil || (kind != .note && (supportsDirection || restriction?.direction == .both)))
            && (tool?.accepts(points) ?? true) && (tool != .outline || points.first == points.last)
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
