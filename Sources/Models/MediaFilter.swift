import Foundation
import Photos

enum MediaFilter: String, CaseIterable, Identifiable {
    case all = "Semua"
    case photos = "Foto"
    case videos = "Video"
    case screenshots = "Screenshot"
    case screenRecordings = "Rec"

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

enum AppMode: String, CaseIterable, Identifiable {
    case grid = "Grid"
    case swipe = "Swipe"

    var id: String { rawValue }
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

    static func fileSize(for asset: PHAsset) -> Int64 {
        metadata(for: asset).size
    }
}
