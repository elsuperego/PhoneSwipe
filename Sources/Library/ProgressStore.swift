import Foundation

struct PersistedProgress: Codable {
    var reviewedIds: [String]
    var selectedIds: [String]?
    var totalBytesFreed: Int64
    var totalItemsDeleted: Int
    var dailyGoal: Int?
    var lastActiveDay: String?
    var reviewedToday: Int?
    var deletedToday: Int?
    var protectFavorites: Bool?
    var swipePositions: [String: Int]?
    var activeDays: [String]?

    static let empty = PersistedProgress(
        reviewedIds: [],
        selectedIds: [],
        totalBytesFreed: 0,
        totalItemsDeleted: 0,
        dailyGoal: 100,
        lastActiveDay: MediaFormatters.dayKey(Date()),
        reviewedToday: 0,
        deletedToday: 0,
        protectFavorites: true,
        swipePositions: [:],
        activeDays: []
    )
}

struct PersistedMetaEntry: Codable {
    let name: String
    let size: Int64
}

final class ProgressStore {
    private let fileURL: URL
    private let metadataURL: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("phoneswipe_progress.json")
        self.metadataURL = dir.appendingPathComponent("phoneswipe_meta_cache.json")
    }

    func load() -> PersistedProgress {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(PersistedProgress.self, from: data) else {
            return .empty
        }
        return decoded
    }

    func save(_ progress: PersistedProgress) {
        let url = fileURL
        DispatchQueue.global(qos: .utility).async {
            guard let data = try? JSONEncoder().encode(progress) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    func loadMetadataCache() -> [String: AssetMeta] {
        guard let data = try? Data(contentsOf: metadataURL),
              let decoded = try? JSONDecoder().decode([String: PersistedMetaEntry].self, from: data) else {
            return [:]
        }
        var out: [String: AssetMeta] = [:]
        out.reserveCapacity(decoded.count)
        for (k, v) in decoded {
            out[k] = AssetMeta(name: v.name, size: v.size)
        }
        return out
    }

    func saveMetadataCache(_ cache: [String: AssetMeta]) {
        let url = metadataURL
        let snapshot = cache.mapValues { PersistedMetaEntry(name: $0.name, size: $0.size) }
        DispatchQueue.global(qos: .utility).async {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }
}
