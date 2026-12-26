import Foundation

/// S02: Files のローカルコピーを読む。短い読み取りはEOFと決めつけず、上限+1バイトで打ち切る。
public enum BackupFileInput {
    public static func read(_ url: URL) throws -> Data {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        return try collect(limit: Journal.maxBackupBytes) { try file.read(upToCount: $0) }
    }

    static func collect(limit: Int, next: (Int) throws -> Data?) throws -> Data {
        guard limit >= 0 && limit < Int.max else { throw TripError.invalidData }
        var result = Data()
        while true {
            let n = min(64 * 1024, limit - result.count + 1)
            guard let chunk = try next(n), !chunk.isEmpty else { return result }
            guard chunk.count <= n, chunk.count <= limit - result.count else { throw TripError.invalidData }
            result.append(chunk)
        }
    }
}

