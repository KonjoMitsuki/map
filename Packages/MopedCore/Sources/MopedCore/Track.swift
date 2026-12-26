import Foundation

public struct GeoPoint: Codable, Equatable, Sendable {
    public let latitude: Double
    public let longitude: Double

    public init(_ latitude: Double, _ longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    public var isValid: Bool {
        (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }

    public func meters(to other: Self) -> Double {
        let radians = Double.pi / 180
        let dy = sin((other.latitude - latitude) * radians / 2)
        let dx = sin((other.longitude - longitude) * radians / 2)
        let a = dy * dy + cos(latitude * radians) * cos(other.latitude * radians) * dx * dx
        return 2 * 6_371_008.8 * asin(sqrt(min(1, max(0, a))))
    }
}

public struct Fix: Codable, Equatable, Sendable {
    static let maximumAccuracyMeters = 50.0
    public let time: Date
    public let point: GeoPoint
    public let accuracy: Double
    public let altitude: Double?
    public let speed: Double?

    public init(time: Date, point: GeoPoint, accuracy: Double,
                altitude: Double? = nil, speed: Double? = nil) {
        self.time = time
        self.point = point
        self.accuracy = accuracy
        self.altitude = altitude
        self.speed = speed
    }

    public var isValid: Bool {
        point.isValid && time.timeIntervalSince1970.isFinite
            && accuracy.isFinite && accuracy >= 0
            && (altitude?.isFinite ?? true) && (speed?.isFinite ?? true) && (speed ?? 0) >= 0
    }
}

public struct Sample: Codable, Equatable, Sendable {
    public enum Quality: String, Codable, Sendable { case usable, inaccurate, jump }
    public let fix: Fix
    public let segment: Int
    public let quality: Quality
    /// 測位時ではなく、アプリが通知を受け取った時の状態。
    public let receivedInBackground: Bool
}

/// E04：移動手段は利用者が選ぶ。測位値からは推定しない。
public enum TravelMode: String, Codable, CaseIterable, Sendable {
    case unclassified, moped, bicycle, walking, other
}

public enum TripState: String, Codable, Sendable {
    case recording, paused, finished, interrupted
}

public enum TripError: Error, Equatable {
    case alreadyActive, invalidTransition, invalidTime, invalidData, incompatibleBackup, conflict
}

public struct Trip: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let startedAt: Date
    public private(set) var state: TripState = .recording
    public private(set) var updatedAt: Date
    public private(set) var lastUsable: Fix?
    public private(set) var distanceMeters: Double = 0
    public private(set) var movingSeconds: TimeInterval = 0
    public private(set) var usableCount = 0
    public private(set) var rejectedCount = 0
    public private(set) var backgroundCount = 0
    public private(set) var gapCount = 0
    public private(set) var segment = 0
    /// 属性のない既存SQLite・JSONは未分類として読める。
    public internal(set) var travelMode: TravelMode?
    public var effectiveTravelMode: TravelMode { travelMode ?? .unclassified }
    private var lastReceived: Date?
    private var resumedAt: Date
    private var newSegment = true

    public var isOpen: Bool { state == .recording || state == .paused }
    public var elapsed: TimeInterval { updatedAt.timeIntervalSince(startedAt) }
    public var averageKmh: Double? { movingSeconds > 0 ? distanceMeters / movingSeconds * 3.6 : nil }

    /// 単独の履歴を選んだ時のみ累積表示用の期間・種別を解除する。
    public func matchesLayer(since: Date?, mode: TravelMode?, selected: UUID? = nil) -> Bool {
        guard !isOpen else { return false }
        if let selected { return id == selected }
        return (since.map { startedAt >= $0 } ?? true) && (mode == nil || mode == effectiveTravelMode)
    }

    init(start: Date) {
        id = UUID()
        startedAt = start
        updatedAt = start
        resumedAt = start
    }

    mutating func change(to next: TripState, at date: Date) throws {
        guard date >= updatedAt else { throw TripError.invalidTime }
        switch (state, next) {
        case (.paused, .recording):
            resumedAt = date
            newSegment = true
        case (.recording, .paused), (.recording, .finished), (.paused, .finished),
             (.recording, .interrupted), (.paused, .interrupted):
            break
        default:
            throw TripError.invalidTransition
        }
        state = next
        updatedAt = date
    }

    // E01・E05: 遅着した休止中の点を除き、精度不良と飛びは生ログだけに残す。
    mutating func accept(_ fix: Fix, receivedAt now: Date, background: Bool) -> Sample? {
        guard state == .recording, fix.isValid, fix.time >= resumedAt, fix.time <= now,
              lastReceived.map({ fix.time > $0 }) ?? true else { return nil }
        lastReceived = fix.time
        updatedAt = fix.time
        var quality: Sample.Quality = fix.accuracy <= Fix.maximumAccuracyMeters ? .usable : .inaccurate
        if quality == .usable, !newSegment, let previous = lastUsable {
            let seconds = fix.time.timeIntervalSince(previous.time)
            let meters = previous.point.meters(to: fix.point)
            if seconds > 30 {
                gapCount += 1
                newSegment = true
            } else if meters / seconds > 55 {
                quality = .jump
            } else if meters >= max(2, min(fix.accuracy, previous.accuracy) / 2),
                      meters / seconds >= 0.8 {
                distanceMeters += meters
                movingSeconds += seconds
            }
        }
        if quality == .usable {
            if newSegment { segment += 1 }
            newSegment = false
            usableCount += 1
            if background { backgroundCount += 1 }
            lastUsable = fix
        } else {
            rejectedCount += 1
        }
        return Sample(fix: fix, segment: segment, quality: quality, receivedInBackground: background)
    }
}
