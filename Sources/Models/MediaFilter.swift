import Foundation
import Photos

enum MediaFilter: String, CaseIterable, Identifiable {
    case all = "Semua"
    case photos = "Foto"
    case videos = "Video"
    case screenshots = "Screenshot"
    case screenRecordings = "Rec"
    case shortVideos = "< 3 dtk"
    case nonCamera = "Savean"
    case livePhotos = "Live"
    case favorites = "Favorit"

    var id: String { rawValue }
}

enum SortOption: String, CaseIterable, Identifiable {
    case newest = "Terbaru"
    case oldest = "Terlama"
    case largestSize = "Ukuran Terbesar"
    case smallestSize = "Ukuran Terkecil"
    case nameAsc = "Nama A–Z"
    case nameDesc = "Nama Z–A"

    var id: String { rawValue }

    var requiresMetadataIndex: Bool {
        switch self {
        case .newest, .oldest:
            return false
        case .largestSize, .smallestSize, .nameAsc, .nameDesc:
            return true
        }
    }

    var systemImage: String {
        switch self {
        case .newest: return "arrow.down.circle"
        case .oldest: return "arrow.up.circle"
        case .largestSize: return "externaldrive.badge.plus"
        case .smallestSize: return "externaldrive.badge.minus"
        case .nameAsc: return "textformat.abc"
        case .nameDesc: return "textformat.abc.dottedunderline"
        }
    }
}

enum SizeFilter: String, CaseIterable, Identifiable {
    case any = "Semua"
    case over20MB = "≥ 20 MB"
    case over50MB = "≥ 50 MB"
    case over100MB = "≥ 100 MB"

    var id: String { rawValue }

    var minBytes: Int64 {
        switch self {
        case .any: return 0
        case .over20MB: return 20 * 1024 * 1024
        case .over50MB: return 50 * 1024 * 1024
        case .over100MB: return 100 * 1024 * 1024
        }
    }
}

enum AppMode: String, CaseIterable, Identifiable {
    case grid = "Grid"
    case swipe = "Swipe"

    var id: String { rawValue }
}

enum MainTab: String, CaseIterable, Identifiable {
    case clean = "Bersih"
    case swipe = "Swipe"
    case grid = "Grid"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .clean: return "list.bullet.rectangle"
        case .swipe: return "rectangle.stack"
        case .grid: return "square.grid.3x3"
        }
    }
}

struct MonthBucket: Identifiable, Hashable {
    let key: String       // e.g. "2026-12"
    let label: String     // e.g. "Des 2026"
    let startDate: Date
    let endDate: Date
    let count: Int

    var id: String { key }
}

struct AlbumBucket: Identifiable, Hashable {
    let id: String        // localIdentifier
    let title: String
    let count: Int
    let isSmart: Bool
}

enum ScanScope: String, CaseIterable, Identifiable {
    case latest500 = "500 Terbaru"
    case latest1500 = "1.500 Terbaru"
    case all = "Semua"

    var id: String { rawValue }

    var limit: Int? {
        switch self {
        case .latest500: return 500
        case .latest1500: return 1500
        case .all: return nil
        }
    }
}

enum SimilarityPreset: String, CaseIterable, Identifiable {
    case strict = "Ketat"
    case medium = "Sedang"
    case loose = "Longgar"

    var id: String { rawValue }

    /// Maximum Vision Revision-1 feature-print distance for clustering (lower = stricter match).
    var maxDistance: Float {
        switch self {
        case .strict: return 0.22
        case .medium: return 0.36
        case .loose: return 0.48
        }
    }
}

enum MediaFormatters {
    private static let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter
    }()

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "id_ID")
        formatter.dateFormat = "d MMM yyyy"
        return formatter
    }()

    static func bytes(_ value: Int64) -> String {
        guard value > 0 else { return "—" }
        return byteFormatter.string(fromByteCount: value)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        let mins = total / 60
        let secs = total % 60
        let hours = mins / 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, mins % 60, secs)
        }
        return String(format: "%d:%02d", mins, secs)
    }

    static func date(_ value: Date?) -> String {
        guard let value else { return "—" }
        return dateFormatter.string(from: value)
    }

    static func dayKey(_ value: Date?) -> String {
        guard let value else { return "unknown" }
        let cal = Calendar.current
        let c = cal.dateComponents([.year, .month, .day], from: value)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func metadata(for asset: PHAsset) -> (name: String, size: Int64) {
        let resources = PHAssetResource.assetResources(for: asset)
        let name = resources.first?.originalFilename ?? ""
        let size = resources.reduce(Int64(0)) { partial, resource in
            let value = (resource.value(forKey: "fileSize") as? Int64)
                ?? (resource.value(forKey: "fileSize") as? NSNumber)?.int64Value
                ?? 0
            return partial + value
        }
        return (name, size)
    }

    /// Heuristic: camera shots on iOS typically start with "IMG_xxxx".
    /// Saved images, WhatsApp forwards, memes, and web downloads usually use UUIDs or app prefixes.
    static func isLikelyNonCamera(filename: String) -> Bool {
        let upper = filename.uppercased()
        if upper.isEmpty { return false }
        if upper.hasPrefix("IMG_") || upper.hasPrefix("DSC") || upper.hasPrefix("PXL_") {
            return false
        }
        return true
    }

    static func fileSize(for asset: PHAsset) -> Int64 {
        metadata(for: asset).size
    }
}

struct DeviceStorageInfo {
    let totalBytes: Int64
    let availableBytes: Int64

    var usedBytes: Int64 {
        max(0, totalBytes - availableBytes)
    }

    var usedRatio: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(usedBytes) / Double(totalBytes)))
    }

    static func current() -> DeviceStorageInfo? {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        let keys: Set<URLResourceKey> = [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey
        ]
        guard let values = try? url.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity else {
            return nil
        }
        let available: Int64
        if let important = values.volumeAvailableCapacityForImportantUsage {
            available = important
        } else if let basic = values.volumeAvailableCapacity {
            available = Int64(basic)
        } else {
            return nil
        }
        return DeviceStorageInfo(totalBytes: Int64(total), availableBytes: available)
    }
}
