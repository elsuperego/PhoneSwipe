import Photos
import SwiftUI
import UIKit

struct AssetMeta {
    let name: String
    let size: Int64
}

@MainActor
final class PhotoStore: NSObject, ObservableObject, PHPhotoLibraryChangeObserver {
    @Published var authorizationStatus: PHAuthorizationStatus = .notDetermined
    @Published var activeFilter: MediaFilter = .all
    @Published var sortOption: SortOption = .newest
    @Published var selectedMonth: MonthBucket?
    @Published var availableMonths: [MonthBucket] = []
    @Published var hideReviewed: Bool = false
    @Published var itemCount: Int = 0
    @Published var selectedIds: Set<String> = []
    @Published var selectedTotalBytes: Int64 = 0
    @Published var isDeleting: Bool = false
    @Published var errorMessage: String?

    // Persistent progress & stats
    @Published var reviewedIds: Set<String> = []
    @Published var totalBytesFreed: Int64 = 0
    @Published var totalItemsDeleted: Int = 0

    // Indexing state for metadata-based sorts (size / filename)
    @Published var isIndexing: Bool = false
    @Published var indexedCount: Int = 0
    @Published var indexingTotal: Int = 0

    // Swipe triage state
    @Published var swipeIndex: Int = 0

    let imageManager = PHCachingImageManager()
    private(set) var fetchResult: PHFetchResult<PHAsset> = PHFetchResult()
    private var displayIndices: [Int]?
    private var metadataCache: [String: AssetMeta] = [:]
    private var indexTask: Task<Void, Never>?
    private let progressStore = ProgressStore()
    private var observerRegistered = false

    // History for Back / Undo in Swipe mode: (index, assetId, previousSelectedState, previousReviewedState)
    private var swipeHistory: [(index: Int, assetId: String, wasSelected: Bool, wasReviewed: Bool)] = []

    override init() {
        super.init()
        let saved = progressStore.load()
        reviewedIds = Set(saved.reviewedIds)
        totalBytesFreed = saved.totalBytesFreed
        totalItemsDeleted = saved.totalItemsDeleted
    }

    deinit {
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
    }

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

    private func ensureObserverRegistered() {
        guard !observerRegistered, isAuthorized else { return }
        PHPhotoLibrary.shared().register(self)
        observerRegistered = true
    }

    // Automatically sync whenever photos/videos are deleted inside OR outside PhoneSwipe
    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor [weak self] in
            guard let self, self.isAuthorized else { return }
            let previousResult = self.fetchResult
            guard let changes = changeInstance.changeDetails(for: previousResult) else {
                return
            }

            let removed = changes.removedObjects
            if !removed.isEmpty {
                var progressChanged = false
                for asset in removed {
                    let id = asset.localIdentifier
                    if self.selectedIds.remove(id) != nil {
                        if let cached = self.metadataCache[id] {
                            self.selectedTotalBytes = max(0, self.selectedTotalBytes - cached.size)
                        }
                    }
                    if self.reviewedIds.remove(id) != nil {
                        progressChanged = true
                    }
                    self.metadataCache.removeValue(forKey: id)
                }
                if progressChanged {
                    self.persistProgress()
                }
            }

            if !removed.isEmpty || !changes.insertedObjects.isEmpty || changes.hasIncrementalChanges {
                self.refreshAvailableMonths()
                self.reload()
            }
        }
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
                        self.ensureObserverRegistered()
                        self.reload()
                    }
                }
            }
        } else if isAuthorized {
            ensureObserverRegistered()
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

    func setMonth(_ month: MonthBucket?) {
        guard selectedMonth?.key != month?.key else { return }
        selectedMonth = month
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
            applyMetadataSortAndFilter()
        } else {
            indexTask?.cancel()
            isIndexing = false
            reload()
        }
    }

    func setHideReviewed(_ hide: Bool) {
        guard hideReviewed != hide else { return }
        hideReviewed = hide
        swipeIndex = 0
        swipeHistory.removeAll()
        if sortOption.requiresMetadataIndex {
            applyMetadataSortAndFilter()
        } else {
            rebuildDisplayIndicesForSimpleSort()
        }
    }

    func resetReviewedProgress() {
        reviewedIds.removeAll()
        persistProgress()
        if hideReviewed {
            swipeIndex = 0
            swipeHistory.removeAll()
            if sortOption.requiresMetadataIndex {
                applyMetadataSortAndFilter()
            } else {
                rebuildDisplayIndicesForSimpleSort()
            }
        }
    }

    func reload() {
        guard isAuthorized else { return }
        indexTask?.cancel()
        isIndexing = false
        displayIndices = nil

        let options = PHFetchOptions()
        let ascending = (sortOption == .oldest)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: ascending)]

        var predicates: [NSPredicate] = []

        switch activeFilter {
        case .all:
            break
        case .photos:
            predicates.append(NSPredicate(
                format: "mediaType == %d",
                PHAssetMediaType.image.rawValue
            ))
        case .videos:
            predicates.append(NSPredicate(
                format: "mediaType == %d",
                PHAssetMediaType.video.rawValue
            ))
        case .screenshots:
            predicates.append(NSPredicate(
                format: "mediaType == %d AND (mediaSubtypes & %d) != 0",
                PHAssetMediaType.image.rawValue,
                PHAssetMediaSubtype.photoScreenshot.rawValue
            ))
        case .screenRecordings:
            predicates.append(NSPredicate(
                format: "mediaType == %d AND (mediaSubtypes & %d) != 0",
                PHAssetMediaType.video.rawValue,
                PHAssetMediaSubtype.videoScreenRecording.rawValue
            ))
        case .shortVideos:
            predicates.append(NSPredicate(
                format: "mediaType == %d AND duration > 0 AND duration <= 3.0",
                PHAssetMediaType.video.rawValue
            ))
        }

        if let month = selectedMonth {
            predicates.append(NSPredicate(
                format: "creationDate >= %@ AND creationDate < %@",
                month.startDate as NSDate,
                month.endDate as NSDate
            ))
        }

        if !predicates.isEmpty {
            options.predicate = predicates.count == 1
                ? predicates[0]
                : NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        }

        let result = PHAsset.fetchAssets(with: options)
        fetchResult = result
        imageManager.stopCachingImagesForAllAssets()

        if availableMonths.isEmpty {
            refreshAvailableMonths()
        }

        if sortOption.requiresMetadataIndex {
            applyMetadataSortAndFilter()
        } else {
            rebuildDisplayIndicesForSimpleSort()
        }
    }

    func refreshAvailableMonths() {
        guard isAuthorized else { return }
        Task.detached(priority: .utility) { [weak self] in
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            let all = PHAsset.fetchAssets(with: options)

            let cal = Calendar.current
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "id_ID")
            formatter.dateFormat = "MMM yyyy"

            var buckets: [String: (label: String, start: Date, end: Date, count: Int)] = [:]
            all.enumerateObjects { asset, _, _ in
                guard let date = asset.creationDate else { return }
                let comps = cal.dateComponents([.year, .month], from: date)
                guard let year = comps.year, let month = comps.month,
                      let start = cal.date(from: comps),
                      let end = cal.date(byAdding: .month, value: 1, to: start) else { return }
                let key = String(format: "%04d-%02d", year, month)
                if var existing = buckets[key] {
                    existing.count += 1
                    buckets[key] = existing
                } else {
                    buckets[key] = (formatter.string(from: start), start, end, 1)
                }
            }

            let sorted = buckets
                .sorted { $0.key > $1.key }
                .map { MonthBucket(key: $0.key, label: $0.value.label, startDate: $0.value.start, endDate: $0.value.end, count: $0.value.count) }

            await MainActor.run {
                self?.availableMonths = sorted
            }
        }
    }

    func photoAssetsForScan(scope: ScanScope, restrictToActiveMonth: Bool) -> [PHAsset] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        var predicates: [NSPredicate] = [
            NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        ]
        if restrictToActiveMonth, let month = selectedMonth {
            predicates.append(NSPredicate(
                format: "creationDate >= %@ AND creationDate < %@",
                month.startDate as NSDate,
                month.endDate as NSDate
            ))
        }
        options.predicate = predicates.count == 1
            ? predicates[0]
            : NSCompoundPredicate(andPredicateWithSubpredicates: predicates)

        let result = PHAsset.fetchAssets(with: options)
        let cap = scope.limit ?? result.count
        let take = min(result.count, cap)
        var list: [PHAsset] = []
        list.reserveCapacity(take)
        for i in 0..<take {
            list.append(result.object(at: i))
        }
        return list
    }

    func selectAllVisible() {
        let count = itemCount
        guard count > 0 else { return }
        for i in 0..<count {
            if let asset = asset(at: i) {
                let id = asset.localIdentifier
                if selectedIds.insert(id).inserted, let cached = metadataCache[id] {
                    selectedTotalBytes += cached.size
                }
            }
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func markIds(_ ids: [String], selected: Bool) {
        for id in ids {
            if selected {
                if selectedIds.insert(id).inserted, let cached = metadataCache[id] {
                    selectedTotalBytes += cached.size
                }
            } else {
                if selectedIds.remove(id) != nil, let cached = metadataCache[id] {
                    selectedTotalBytes = max(0, selectedTotalBytes - cached.size)
                }
            }
        }
    }

    private func rebuildDisplayIndicesForSimpleSort() {
        let count = fetchResult.count
        if !hideReviewed {
            displayIndices = nil
            itemCount = count
        } else {
            var filtered: [Int] = []
            filtered.reserveCapacity(count)
            for i in 0..<count {
                let id = fetchResult.object(at: i).localIdentifier
                if !reviewedIds.contains(id) {
                    filtered.append(i)
                }
            }
            displayIndices = filtered
            itemCount = filtered.count
        }
        if swipeIndex >= itemCount {
            swipeIndex = max(0, itemCount - 1)
        }
    }

    private func applyMetadataSortAndFilter() {
        indexTask?.cancel()
        let result = fetchResult
        let count = result.count
        guard count > 0 else {
            displayIndices = nil
            itemCount = 0
            isIndexing = false
            return
        }

        let option = sortOption
        let shouldHideReviewed = hideReviewed
        let reviewedSnapshot = reviewedIds
        let existingCache = metadataCache
        isIndexing = true
        indexedCount = 0
        indexingTotal = count

        indexTask = Task.detached(priority: .userInitiated) { [weak self] in
            var entries: [(index: Int, name: String, size: Int64)] = []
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
                if !shouldHideReviewed || !reviewedSnapshot.contains(id) {
                    entries.append((index: i, name: meta.name, size: meta.size))
                }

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
                self.displayIndices = ordered
                self.itemCount = ordered.count
                self.isIndexing = false
                if self.swipeIndex >= self.itemCount {
                    self.swipeIndex = max(0, self.itemCount - 1)
                }
                self.imageManager.stopCachingImagesForAllAssets()
            }
        }
    }

    func asset(at position: Int) -> PHAsset? {
        guard position >= 0 && position < itemCount else { return nil }
        if let displayIndices, position < displayIndices.count {
            let rawIndex = displayIndices[position]
            guard rawIndex >= 0 && rawIndex < fetchResult.count else { return nil }
            return fetchResult.object(at: rawIndex)
        }
        guard position < fetchResult.count else { return nil }
        return fetchResult.object(at: position)
    }

    func selectedAssets() -> [PHAsset] {
        guard !selectedIds.isEmpty else { return [] }
        let fetched = PHAsset.fetchAssets(withLocalIdentifiers: Array(selectedIds), options: nil)
        var list: [PHAsset] = []
        list.reserveCapacity(fetched.count)
        fetched.enumerateObjects { asset, _, _ in
            list.append(asset)
        }
        return list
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

    private func persistProgress() {
        let snapshot = PersistedProgress(
            reviewedIds: Array(reviewedIds),
            totalBytesFreed: totalBytesFreed,
            totalItemsDeleted: totalItemsDeleted
        )
        progressStore.save(snapshot)
    }

    // MARK: - Swipe actions

    func recordSwipeDecision(markForDelete: Bool) {
        guard let currentAsset = asset(at: swipeIndex) else { return }
        let id = currentAsset.localIdentifier
        let wasSelected = isSelected(currentAsset)
        let wasReviewed = reviewedIds.contains(id)

        swipeHistory.append((
            index: swipeIndex,
            assetId: id,
            wasSelected: wasSelected,
            wasReviewed: wasReviewed
        ))

        if markForDelete {
            markSelected(currentAsset, selected: true)
            reviewedIds.remove(id)
        } else {
            markSelected(currentAsset, selected: false)
            reviewedIds.insert(id)
        }
        persistProgress()

        if !hideReviewed {
            if swipeIndex < itemCount {
                swipeIndex += 1
            }
        } else if !markForDelete {
            // Item kept while hiding reviewed -> remove it from current display list
            if var indices = displayIndices, swipeIndex < indices.count {
                indices.remove(at: swipeIndex)
                displayIndices = indices
                itemCount = indices.count
            } else {
                rebuildDisplayIndicesForSimpleSort()
            }
        } else if swipeIndex < itemCount {
            swipeIndex += 1
        }
    }

    func undoLastSwipe() {
        guard let last = swipeHistory.popLast() else {
            if swipeIndex > 0 {
                swipeIndex -= 1
            }
            return
        }

        if last.wasReviewed {
            reviewedIds.insert(last.assetId)
        } else {
            reviewedIds.remove(last.assetId)
        }
        persistProgress()

        if hideReviewed {
            if sortOption.requiresMetadataIndex {
                applyMetadataSortAndFilter()
            } else {
                rebuildDisplayIndicesForSimpleSort()
            }
        }

        swipeIndex = min(last.index, max(0, itemCount - 1))
        if let prevAsset = asset(at: swipeIndex), prevAsset.localIdentifier == last.assetId {
            markSelected(prevAsset, selected: last.wasSelected)
        } else {
            let fetched = PHAsset.fetchAssets(withLocalIdentifiers: [last.assetId], options: nil)
            if let asset = fetched.firstObject {
                markSelected(asset, selected: last.wasSelected)
            }
        }
    }

    func deleteSelected() {
        let ids = Array(selectedIds)
        guard !ids.isEmpty, !isDeleting else { return }

        isDeleting = true
        let assetsToDelete = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        var assetArray: [PHAsset] = []
        var freedBytesEstimate: Int64 = selectedTotalBytes

        assetsToDelete.enumerateObjects { asset, _, _ in
            assetArray.append(asset)
        }

        let deletedCount = assetArray.count
        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.deleteAssets(assetArray as NSArray)
        }) { [weak self] success, error in
            Task { @MainActor in
                guard let self else { return }
                self.isDeleting = false
                if success {
                    let generator = UINotificationFeedbackGenerator()
                    generator.notificationOccurred(.success)

                    if freedBytesEstimate <= 0 {
                        freedBytesEstimate = assetArray.reduce(Int64(0)) { acc, a in
                            acc + (self.metadataCache[a.localIdentifier]?.size ?? 0)
                        }
                    }

                    self.totalBytesFreed += freedBytesEstimate
                    self.totalItemsDeleted += deletedCount
                    for id in ids {
                        self.reviewedIds.remove(id)
                        self.metadataCache.removeValue(forKey: id)
                    }
                    self.clearSelection()
                    self.swipeHistory.removeAll()
                    self.persistProgress()
                    self.reload()
                } else if let error {
                    let generator = UINotificationFeedbackGenerator()
                    generator.notificationOccurred(.error)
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
