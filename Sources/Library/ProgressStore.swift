import Foundation

struct PersistedProgress: Codable {
    var reviewedIds: [String]
    var totalBytesFreed: Int64
    var totalItemsDeleted: Int
    var dailyGoal: Int?
    var lastActiveDay: String?
    var reviewedToday: Int?
    var deletedToday: Int?
    var protectFavorites: Bool?

    static let empty = PersistedProgress(
        reviewedIds: [],
        totalBytesFreed: 0,
        totalItemsDeleted: 0,
        dailyGoal: 100,
        lastActiveDay: MediaFormatters.dayKey(Date()),
        reviewedToday: 0,
        deletedToday: 0,
        protectFavorites: true
    )
}

final class ProgressStore {
    private let fileURL: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("phoneswipe_progress.json")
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
}
