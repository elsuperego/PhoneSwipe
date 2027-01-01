import Photos
import SwiftUI
import UIKit

struct AssetMeta {
    let name: String
    let size: Int64
}

@MainActor
final class PhotoStore: ObservableObject {
    @Published var authorizationStatus: PHAuthorizationStatus = .notDetermined
    @Published var activeFilter: MediaFilter = .all
    @Published var sortOption: SortOption = .newest
    @Published var itemCount: Int = 0
    @Published var selectedIds: Set<String> = []
    @Published var selectedTotalBytes: Int64 = 0
    @Published var isDeleting: Bool = false
    @Published var errorMessage: String?

    // Indexing state for metadata-based sorts (size / filename)
    @Published var isIndexing: Bool = false
    @Published var indexedCount: Int = 0
    @Published var indexingTotal: Int = 0

    // Swipe triage state
    @Published var swipeIndex: Int = 0

    let imageManager = PHCachingImageManager()
    private(set) var fetchResult: PHFetchResult<PHAsset> = PHFetchResult()
    private var sortedIndices: [Int]?
    private var metadataCache: [String: AssetMeta] = [:]
    private var indexTask: Task<Void, Never>?

    // History for Back / Undo in Swipe mode: (index, assetId, previousSelectedState)
    private var swipeHistory: [(index: Int, assetId: String, wasSelected: Bool)] = []

    var canUndoSwipe: Bool {
        !swipeHistory.isEmpty || swipeIndex > 0
    }

    var isAuthorized: Bool {
        authorizationStatus == .authorized || authorizationStatus == .limited
    }

    var indexingProgress: Double {
        guard indexingTotal > 0 else { return 0 }
        return min(1.0, Double(indexedCount) / Double(indexingTotal))
    }

    func checkAndRequestAccess() {
        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        authorizationStatus = current
        if current == .notDetermined {
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] status in
                Task { @MainActor in
                    guard let self else { return }
                    self.authorizationStatus = status
                    if self.isAuthorized {
                        self.reload()
                    }
                }
            }
        } else if isAuthorized {
            reload()
        }
    }

    func setFilter(_ filter: MediaFilter) {
        guard activeFilter != filter else { return }
        activeFilter = filter
        swipeIndex = 0
        swipeHistory.removeAll()
        reload()
    }

    func setSort(_ option: SortOption) {
        guard sortOption != option else { return }
        sortOption = option
        swipeIndex = 0
        swipeHistory.removeAll()

        if option.requiresMetadataIndex {
            applyMetadataSort(for: option)
        } else {
            indexTask?.cancel()
            isIndexing = false
            sortedIndices = nil
            reload()
        }
    }

    func reload() {
        guard isAuthorized else { return }
        indexTask?.cancel()
        isIndexing = false
        sortedIndices = nil

        let options = PHFetchOptions()
        let ascending = (sortOption == .oldest)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: ascending)]

        switch activeFilter {
        case .all:
            break
        case .photos:
            options.predicate = NSPredicate(
                format: "mediaType == %d",
                PHAssetMediaType.image.rawValue
            )
        case .videos:
            options.predicate = NSPredicate(
                format: "mediaType == %d",
                PHAssetMediaType.video.rawValue
            )
        case .screenshots:
            options.predicate = NSPredicate(
                format: "mediaType == %d AND (mediaSubtypes & %d) != 0",
                PHAssetMediaType.image.rawValue,
                PHAssetMediaSubtype.photoScreenshot.rawValue
            )
        case .screenRecordings:
            options.predicate = NSPredicate(
                format: "mediaType == %d AND (mediaSubtypes & %d) != 0",
                PHAssetMediaType.video.rawValue,
                PHAssetMediaSubtype.videoScreenRecording.rawValue
            )
        }

        let result = PHAsset.fetchAssets(with: options)
        fetchResult = result
        itemCount = result.count
        if swipeIndex >= itemCount {
            swipeIndex = max(0, itemCount - 1)
        }
        imageManager.stopCachingImagesForAllAssets()

        if sortOption.requiresMetadataIndex {
            applyMetadataSort(for: sortOption)
        }
    }

    private func applyMetadataSort(for option: SortOption) {
        indexTask?.cancel()
        let result = fetchResult
        let count = result.count
        guard count > 0 else {
            sortedIndices = nil
            isIndexing = false
            return
        }

        let existingCache = metadataCache
        isIndexing = true
        indexedCount = 0
        indexingTotal = count

        indexTask = Task.detached(priority: .userInitiated) { [weak self] in
            var entries: [(index: Int, id: String, name: String, size: Int64)] = []
            entries.reserveCapacity(count)
            var newlyFetched: [String: AssetMeta] = [:]

            for i in 0..<count {
                if Task.isCancelled { return }
                let asset = result.object(at: i)
                let id = asset.localIdentifier
                let meta: AssetMeta
                if let cached = existingCache[id] {
                    meta = cached
                } else {
                    let raw = MediaFormatters.metadata(for: asset)
                    let m = AssetMeta(name: raw.name, size: raw.size)
                    newlyFetched[id] = m
                    meta = m
                }
                entries.append((index: i, id: id, name: meta.name, size: meta.size))

                if (i + 1) % 350 == 0 || i == count - 1 {
                    let progress = i + 1
                    await MainActor.run {
                        self?.indexedCount = progress
                    }
                }
            }

            if Task.isCancelled { return }

            switch option {
            case .largestSize:
                entries.sort {
                    if $0.size != $1.size { return $0.size > $1.size }
                    return $0.index < $1.index
                }
            case .smallestSize:
                entries.sort {
                    if $0.size != $1.size { return $0.size < $1.size }
                    return $0.index < $1.index
                }
            case .nameAsc:
                entries.sort {
                    let cmp = $0.name.localizedCaseInsensitiveCompare($1.name)
                    if cmp != .orderedSame { return cmp == .orderedAscending }
                    return $0.index < $1.index
                }
            case .nameDesc:
                entries.sort {
                    let cmp = $0.name.localizedCaseInsensitiveCompare($1.name)
                    if cmp != .orderedSame { return cmp == .orderedDescending }
                    return $0.index < $1.index
                }
            case .newest, .oldest:
                break
            }

            let ordered = entries.map { $0.index }
            let fetchedCopy = newlyFetched

            await MainActor.run {
                guard let self, !Task.isCancelled else { return }
                for (k, v) in fetchedCopy {
                    self.metadataCache[k] = v
                }
                self.sortedIndices = ordered
                self.isIndexing = false
                self.swipeIndex = 0
                self.swipeHistory.removeAll()
                self.imageManager.stopCachingImagesForAllAssets()
            }
        }
    }

    func asset(at position: Int) -> PHAsset? {
        guard position >= 0 && position < itemCount else { return nil }
        if let sortedIndices, position < sortedIndices.count {
            let rawIndex = sortedIndices[position]
            guard rawIndex >= 0 && rawIndex < fetchResult.count else { return nil }
            return fetchResult.object(at: rawIndex)
        }
        guard position < fetchResult.count else { return nil }
        return fetchResult.object(at: position)
    }

    func cachedMetadata(for asset: PHAsset) -> AssetMeta? {
        metadataCache[asset.localIdentifier]
    }

    func loadMetadata(for asset: PHAsset, completion: @escaping (AssetMeta) -> Void) {
        let id = asset.localIdentifier
        if let cached = metadataCache[id] {
            completion(cached)
            return
        }
        Task.detached(priority: .utility) { [weak self] in
            let raw = MediaFormatters.metadata(for: asset)
            let meta = AssetMeta(name: raw.name, size: raw.size)
            await MainActor.run {
                self?.metadataCache[id] = meta
                completion(meta)
            }
        }
    }

    func isSelected(_ asset: PHAsset) -> Bool {
        selectedIds.contains(asset.localIdentifier)
    }

    func toggleSelection(for asset: PHAsset) {
        let id = asset.localIdentifier
        if selectedIds.contains(id) {
            selectedIds.remove(id)
            if let cached = metadataCache[id] {
                selectedTotalBytes = max(0, selectedTotalBytes - cached.size)
            }
        } else {
            selectedIds.insert(id)
            if let cached = metadataCache[id] {
                selectedTotalBytes += cached.size
            } else {
                loadMetadata(for: asset) { [weak self] meta in
                    guard let self else { return }
                    if self.selectedIds.contains(id) {
                        self.selectedTotalBytes += meta.size
                    }
                }
            }
        }
    }

    func markSelected(_ asset: PHAsset, selected: Bool) {
        if selected != isSelected(asset) {
            toggleSelection(for: asset)
        }
    }

    func clearSelection() {
        selectedIds.removeAll()
        selectedTotalBytes = 0
    }

    // MARK: - Swipe actions

    func recordSwipeDecision(markForDelete: Bool) {
        guard let currentAsset = asset(at: swipeIndex) else { return }
        let wasSelected = isSelected(currentAsset)
        swipeHistory.append((
            index: swipeIndex,
            assetId: currentAsset.localIdentifier,
            wasSelected: wasSelected
        ))
        markSelected(currentAsset, selected: markForDelete)
        if swipeIndex < itemCount {
            swipeIndex += 1
        }
    }

    func undoLastSwipe() {
        if let last = swipeHistory.popLast() {
            swipeIndex = last.index
            if let prevAsset = asset(at: last.index), prevAsset.localIdentifier == last.assetId {
                markSelected(prevAsset, selected: last.wasSelected)
            }
        } else if swipeIndex > 0 {
            swipeIndex -= 1
        }
    }

    func deleteSelected() {
        let ids = Array(selectedIds)
        guard !ids.isEmpty, !isDeleting else { return }

        isDeleting = true
        let assetsToDelete = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        var assetArray: [PHAsset] = []
        assetsToDelete.enumerateObjects { asset, _, _ in
            assetArray.append(asset)
        }

        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.deleteAssets(assetArray as NSArray)
        }) { [weak self] success, error in
            Task { @MainActor in
                guard let self else { return }
                self.isDeleting = false
                if success {
                    self.clearSelection()
                    self.swipeHistory.removeAll()
                    self.reload()
                } else if let error {
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    func requestThumbnail(
        for asset: PHAsset,
        targetSize: CGSize,
        completion: @escaping (UIImage?) -> Void
    ) -> PHImageRequestID {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        return imageManager.requestImage(
            for: asset,
            targetSize: targetSize,
            contentMode: .aspectFill,
            options: options
        ) { image, _ in
            completion(image)
        }
    }
}
