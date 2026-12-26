import Foundation

/// M03・M06: 手で選んだ中心と縮尺だけを1件保存。測位履歴や検索結果は保存しない。
public struct ViewportBookmark {
    private let url: URL
    public init(url: URL) { self.url = url }

    public func read() -> Viewport? {
        guard let data = try? Data(contentsOf: url),
              let value = try? JSONDecoder().decode(Viewport.self, from: data),
              Self.isValid(value) else { return nil }
        return value
    }

    public func write(_ value: Viewport) throws {
        guard Self.isValid(value) else { throw TripError.invalidData }
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }

    private static func isValid(_ value: Viewport) -> Bool {
        value.center.isValid && value.widthDegrees.isFinite &&
            value.widthDegrees > 0 && value.widthDegrees <= 360
    }
}
