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
    @Published var sizeFilter: SizeFilter = .any
    @Published var selectedMonth: MonthBucket?
    @Published var selectedAlbum: AlbumBucket?
    @Published var availableMonths: [MonthBucket] = []
    @Published var availableAlbums: [AlbumBucket] = []
    @Published var hideReviewed: Bool = false
    @Published var onThisDayOnly: Bool = false
    @Published var protectFavorites: Bool = true
    @Published var itemCount: Int = 0
    @Published var selectedIds: Set<String> = []
    @Published var selectedTotalBytes: Int64 = 0
    @Published var isDeleting: Bool = false
    @Published var errorMessage: String?

    // Persistent progress & daily goal stats
    @Published var reviewedIds: Set<String> = []
    @Published var totalBytesFreed: Int64 = 0
    @Published var totalItemsDeleted: Int = 0
    @Published var dailyGoal: Int = 100
    @Published var reviewedToday: Int = 0
    @Published var deletedToday: Int = 0
    @Published var activeDays: Set<String> = []
    private var lastActiveDay: String = MediaFormatters.dayKey(Date())

    // Optional mini-session (nil = completely free / unlimited swipe)
    @Published var sessionTarget: Int? = nil
    @Published var sessionReviewedCount: Int = 0
    @Published var sessionDeletedCount: Int = 0
    @Published var showSessionComplete: Bool = false

    // Batch reminder banner in Swipe mode
    @Published var showBatchReminder: Bool = false

    // Indexing state for metadata-based sorts/filters (size / filename / savean)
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

    // Persistent swipe positions per filter/sort/month/album key
    private var swipePositions: [String: Int] = [:]
    private var metadataDirtyCount: Int = 0

    // History for Back / Undo in Swipe mode (stores rawIndex in fetchResult for O(1) instant Undo!)
    private var swipeHistory: [(index: Int, rawIndex: Int, assetId: String, wasSelected: Bool, wasReviewed: Bool)] = []

    override init() {
        super.init()
        let saved = progressStore.load()
        reviewedIds = Set(saved.reviewedIds)
        selectedIds = Set(saved.selectedIds ?? [])
        totalBytesFreed = saved.totalBytesFreed
        totalItemsDeleted = saved.totalItemsDeleted
        dailyGoal = saved.dailyGoal ?? 100
        protectFavorites = saved.protectFavorites ?? true
        swipePositions = saved.swipePositions ?? [:]
        activeDays = Set(saved.activeDays ?? [])

        let today = MediaFormatters.dayKey(Date())
        if saved.lastActiveDay == today {
            reviewedToday = saved.reviewedToday ?? 0
            deletedToday = saved.deletedToday ?? 0
        } else {
            reviewedToday = 0
            deletedToday = 0
        }
        lastActiveDay = today

        // Load persisted metadata cache asynchronously & reconcile restored selectedIds
        let ps = progressStore
        Task.detached(priority: .utility) { [weak self] in
            let loaded = ps.loadMetadataCache()
            await MainActor.run {
                guard let self else { return }
                for (k, v) in loaded where self.metadataCache[k] == nil {
                    self.metadataCache[k] = v
                }
                if !self.selectedIds.isEmpty {
                    let cachedBytes = self.selectedIds.reduce(Int64(0)) { acc, id in
                        acc + (self.metadataCache[id]?.size ?? 0)
                    }
                    self.selectedTotalBytes = cachedBytes
                }
            }
        }
    }

    var currentSwipeKey: String {
        let album = selectedAlbum?.id ?? "all"
        let month = selectedMonth?.key ?? "all"
        return "\(activeFilter.rawValue)|\(sortOption.rawValue)|\(sizeFilter.rawValue)|\(album)|\(month)|\(hideReviewed)|\(onThisDayOnly)"
    }

    var currentStreakDays: Int {
        let cal = Calendar.current
        var streak = 0
        var date = Date()
        while activeDays.contains(MediaFormatters.dayKey(date)) {
            streak += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: date) else { break }
            date = prev
        }
        return streak
    }

    var last7DaysActivity: [(label: String, isActive: Bool)] {
        let cal = Calendar.current
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "id_ID")
        fmt.dateFormat = "EEEEE" // single-letter day name (S, S, R, K, J, S, M)
        return (0..<7).reversed().compactMap { offset in
            guard let date = cal.date(byAdding: .day, value: -offset, to: Date()) else { return nil }
            let key = MediaFormatters.dayKey(date)
            return (fmt.string(from: date), activeDays.contains(key))
        }
    }

    func startSession(target: Int) {
        sessionTarget = target
        sessionReviewedCount = 0
        sessionDeletedCount = 0
        showSessionComplete = false
    }

    func endSession() {
        sessionTarget = nil
        sessionReviewedCount = 0
        sessionDeletedCount = 0
        showSessionComplete = false
    }

    func setOnThisDay(_ enabled: Bool) {
        guard onThisDayOnly != enabled else { return }
        saveCurrentSwipePosition()
        onThisDayOnly = enabled
        swipeHistory.removeAll()
        reload()
    }

    private func saveCurrentSwipePosition() {
        swipePositions[currentSwipeKey] = swipeIndex
    }

    private func restoreSwipePosition() {
        let saved = swipePositions[currentSwipeKey] ?? 0
        swipeIndex = min(max(0, saved), max(0, itemCount - 1))
    }

    private func markMetadataUpdated(count: Int = 1) {
        metadataDirtyCount += count
        if metadataDirtyCount >= 50 {
            metadataDirtyCount = 0
            progressStore.saveMetadataCache(metadataCache)
        }
    }

    private func flushMetadataCache() {
        guard metadataDirtyCount > 0 else { return }
        metadataDirtyCount = 0
        progressStore.saveMetadataCache(metadataCache)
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

    var requiresMetadataPass: Bool {
        sortOption.requiresMetadataIndex || sizeFilter != .any || activeFilter == .nonCamera
    }

    var hasActiveModifiers: Bool {
        selectedMonth != nil || selectedAlbum != nil || sortOption != .newest || sizeFilter != .any || hideReviewed || onThisDayOnly
    }

    var todayProgressCount: Int {
        reviewedToday + deletedToday
    }

    var dailyGoalRatio: Double {
        guard dailyGoal > 0 else { return 0 }
        return min(1.0, Double(todayProgressCount) / Double(dailyGoal))
    }

    private func ensureTodayBucket() {
        let today = MediaFormatters.dayKey(Date())
        if lastActiveDay != today {
            lastActiveDay = today
            reviewedToday = 0
            deletedToday = 0
        }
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
                self.refreshAvailableAlbums()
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
            reconcilePersistedSelection()
            reload()
        }
    }

    private func reconcilePersistedSelection() {
        guard !selectedIds.isEmpty else { return }
        let fetched = PHAsset.fetchAssets(withLocalIdentifiers: Array(selectedIds), options: nil)
        var validIds: Set<String> = []
        fetched.enumerateObjects { asset, _, _ in
            validIds.insert(asset.localIdentifier)
        }
        if validIds != selectedIds {
            selectedIds = validIds
            persistProgress()
        }
        recomputeMissingSelectedSizes(for: Array(selectedIds))
    }

    func setFilter(_ filter: MediaFilter) {
        guard activeFilter != filter else { return }
        saveCurrentSwipePosition()
        activeFilter = filter
        swipeHistory.removeAll()
        reload()
    }

    func setMonth(_ month: MonthBucket?) {
        guard selectedMonth?.key != month?.key else { return }
        saveCurrentSwipePosition()
        selectedMonth = month
        swipeHistory.removeAll()
        reload()
    }

    func setAlbum(_ album: AlbumBucket?) {
        guard selectedAlbum?.id != album?.id else { return }
        saveCurrentSwipePosition()
        selectedAlbum = album
        swipeHistory.removeAll()
        reload()
    }

    func setSort(_ option: SortOption) {
        guard sortOption != option else { return }
        saveCurrentSwipePosition()
        sortOption = option
        swipeHistory.removeAll()
        reload()
    }

    func setSizeFilter(_ filter: SizeFilter) {
        guard sizeFilter != filter else { return }
        saveCurrentSwipePosition()
        sizeFilter = filter
        swipeHistory.removeAll()
        if requiresMetadataPass {
            applyMetadataSortAndFilter(preservingAssetId: anchorAssetId)
        } else {
            rebuildDisplayIndicesForSimpleSort(preservingAssetId: anchorAssetId)
        }
    }

    func setHideReviewed(_ hide: Bool) {
        guard hideReviewed != hide else { return }
        saveCurrentSwipePosition()
        hideReviewed = hide
        swipeHistory.removeAll()
        if requiresMetadataPass {
            applyMetadataSortAndFilter(preservingAssetId: anchorAssetId)
        } else {
            rebuildDisplayIndicesForSimpleSort(preservingAssetId: anchorAssetId)
        }
    }

    func setProtectFavorites(_ protect: Bool) {
        protectFavorites = protect
        persistProgress()
    }

    func setDailyGoal(_ goal: Int) {
        dailyGoal = max(10, goal)
        persistProgress()
    }

    func resetAllModifiers() {
        selectedMonth = nil
        selectedAlbum = nil
        sortOption = .newest
        sizeFilter = .any
        hideReviewed = false
        onThisDayOnly = false
        swipeIndex = 0
        swipeHistory.removeAll()
        reload()
    }

    func resetReviewedProgress() {
        reviewedIds.removeAll()
        persistProgress()
        if hideReviewed {
            swipeIndex = 0
            swipeHistory.removeAll()
            if requiresMetadataPass {
                applyMetadataSortAndFilter()
            } else {
                rebuildDisplayIndicesForSimpleSort()
            }
        }
    }

    func reload(preservingAssetId explicitAnchorId: String? = nil) {
        guard isAuthorized else { return }
        let anchorAssetId = explicitAnchorId ?? asset(at: swipeIndex)?.localIdentifier
        indexTask?.cancel()
        isIndexing = false
        displayIndices = nil

        let options = PHFetchOptions()
        let ascending = (sortOption == .oldest)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: ascending)]

        var predicates: [NSPredicate] = []

        switch activeFilter {
        case .all, .nonCamera:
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
        case .livePhotos:
            predicates.append(NSPredicate(
                format: "mediaType == %d AND (mediaSubtypes & %d) != 0",
                PHAssetMediaType.image.rawValue,
                PHAssetMediaSubtype.photoLive.rawValue
            ))
        case .favorites:
            predicates.append(NSPredicate(format: "isFavorite == YES"))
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

        let result: PHFetchResult<PHAsset>
        if let album = selectedAlbum,
           let collection = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [album.id], options: nil).firstObject {
            result = PHAsset.fetchAssets(in: collection, options: options)
        } else {
            result = PHAsset.fetchAssets(with: options)
        }

        fetchResult = result
        imageManager.stopCachingImagesForAllAssets()

        if availableMonths.isEmpty {
            refreshAvailableMonths()
        }
        if availableAlbums.isEmpty {
            refreshAvailableAlbums()
        }

        if requiresMetadataPass {
            applyMetadataSortAndFilter(preservingAssetId: anchorAssetId)
        } else {
            rebuildDisplayIndicesForSimpleSort(preservingAssetId: anchorAssetId)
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

    func refreshAvailableAlbums() {
        guard isAuthorized else { return }
        Task.detached(priority: .utility) { [weak self] in
            var list: [AlbumBucket] = []
            let countOptions = PHFetchOptions()

            // User albums (WhatsApp, Instagram, TikTok, custom albums)
            let userAlbums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
            userAlbums.enumerateObjects { collection, _, _ in
                let count = PHAsset.fetchAssets(in: collection, options: countOptions).count
                guard count > 0, let title = collection.localizedTitle else { return }
                list.append(AlbumBucket(id: collection.localIdentifier, title: title, count: count, isSmart: false))
            }

            // Key smart albums
            let smartSubtypes: [PHAssetCollectionSubtype] = [
                .smartAlbumScreenshots,
                .smartAlbumSelfPortraits,
                .smartAlbumFavorites,
                .smartAlbumVideos,
                .smartAlbumSlomoVideos,
                .smartAlbumTimelapses,
                .smartAlbumBursts
            ]
            for subtype in smartSubtypes {
                let smart = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: subtype, options: nil)
                smart.enumerateObjects { collection, _, _ in
                    let count = PHAsset.fetchAssets(in: collection, options: countOptions).count
                    guard count > 0, let title = collection.localizedTitle else { return }
                    list.append(AlbumBucket(id: collection.localIdentifier, title: title, count: count, isSmart: true))
                }
            }

            list.sort {
                if $0.isSmart != $1.isSmart { return !$0.isSmart }
                return $0.count > $1.count
            }

            await MainActor.run {
                self?.availableAlbums = list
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

    func screenshotAssetsForScan(scope: ScanScope, restrictToActiveMonth: Bool) -> [PHAsset] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        var predicates: [NSPredicate] = [
            NSPredicate(
                format: "mediaType == %d AND (mediaSubtypes & %d) != 0",
                PHAssetMediaType.image.rawValue,
                PHAssetMediaSubtype.photoScreenshot.rawValue
            )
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

    private func rebuildDisplayIndicesForSimpleSort(preservingAssetId anchorAssetId: String? = nil) {
        let count = fetchResult.count
        if !hideReviewed && !onThisDayOnly {
            displayIndices = nil
            itemCount = count
        } else {
            let cal = Calendar.current
            let todayComps = cal.dateComponents([.year, .month, .day], from: Date())
            var filtered: [Int] = []
            filtered.reserveCapacity(count)
            for i in 0..<count {
                let asset = fetchResult.object(at: i)
                let id = asset.localIdentifier
                if hideReviewed && reviewedIds.contains(id) { continue }
                if onThisDayOnly {
                    guard let date = asset.creationDate else { continue }
                    let dc = cal.dateComponents([.year, .month, .day], from: date)
                    guard dc.month == todayComps.month && dc.day == todayComps.day && dc.year != todayComps.year else {
                        continue
                    }
                }
                filtered.append(i)
            }
            displayIndices = filtered
            itemCount = filtered.count
        }
        if let anchorAssetId, let found = findPosition(of: anchorAssetId) {
            swipeIndex = found
            saveCurrentSwipePosition()
        } else {
            restoreSwipePosition()
        }
    }

    private func findPosition(of assetId: String) -> Int? {
        if let indices = displayIndices {
            for (pos, rawIdx) in indices.enumerated() {
                if rawIdx < fetchResult.count && fetchResult.object(at: rawIdx).localIdentifier == assetId {
                    return pos
                }
            }
            return nil
        } else {
            for pos in 0..<fetchResult.count {
                if fetchResult.object(at: pos).localIdentifier == assetId {
                    return pos
                }
            }
            return nil
        }
    }

    private func applyMetadataSortAndFilter(preservingAssetId anchorAssetId: String? = nil) {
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
        let minBytes = sizeFilter.minBytes
        let onlyNonCamera = (activeFilter == .nonCamera)
        let shouldHideReviewed = hideReviewed
        let shouldFilterOnThisDay = onThisDayOnly
        let reviewedSnapshot = reviewedIds
        let existingCache = metadataCache
        let cal = Calendar.current
        let todayComps = cal.dateComponents([.year, .month, .day], from: Date())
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

                let passReviewed = !shouldHideReviewed || !reviewedSnapshot.contains(id)
                let passSize = (minBytes == 0) || (meta.size >= minBytes)
                let passNonCam = !onlyNonCamera || MediaFormatters.isLikelyNonCamera(filename: meta.name)
                var passOnThisDay = true
                if shouldFilterOnThisDay {
                    if let d = asset.creationDate {
                        let dc = cal.dateComponents([.year, .month, .day], from: d)
                        passOnThisDay = (dc.month == todayComps.month && dc.day == todayComps.day && dc.year != todayComps.year)
                    } else {
                        passOnThisDay = false
                    }
                }

                if passReviewed && passSize && passNonCam && passOnThisDay {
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
                if !fetchedCopy.isEmpty {
                    self.metadataDirtyCount += fetchedCopy.count
                    self.flushMetadataCache()
                }
                self.displayIndices = ordered
                self.itemCount = ordered.count
                self.isIndexing = false
                if let anchorAssetId, let found = self.findPosition(of: anchorAssetId) {
                    self.swipeIndex = found
                    self.saveCurrentSwipePosition()
                } else {
                    self.restoreSwipePosition()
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

    func position(of assetId: String) -> Int? {
        let count = itemCount
        for i in 0..<count {
            if let a = asset(at: i), a.localIdentifier == assetId {
                return i
            }
        }
        return nil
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
                guard let self else { return }
                self.metadataCache[id] = meta
                self.markMetadataUpdated()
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
        persistProgress()
    }

    func markSelected(_ asset: PHAsset, selected: Bool) {
        if selected != isSelected(asset) {
            toggleSelection(for: asset)
        }
    }

    func selectAllVisible() {
        selectTop(itemCount)
    }

    func selectTop(_ limit: Int) {
        let count = min(itemCount, max(0, limit))
        guard count > 0 else { return }
        var addedIds: [String] = []
        for i in 0..<count {
            if let asset = asset(at: i) {
                if protectFavorites && asset.isFavorite { continue }
                let id = asset.localIdentifier
                if selectedIds.insert(id).inserted {
                    addedIds.append(id)
                    if let cached = metadataCache[id] {
                        selectedTotalBytes += cached.size
                    }
                }
            }
        }
        persistProgress()
        recomputeMissingSelectedSizes(for: addedIds)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func recomputeMissingSelectedSizes(for ids: [String]) {
        let missing = ids.filter { metadataCache[$0] == nil }
        guard !missing.isEmpty else { return }
        Task.detached(priority: .utility) { [weak self] in
            let fetched = PHAsset.fetchAssets(withLocalIdentifiers: missing, options: nil)
            var computed: [String: AssetMeta] = [:]
            computed.reserveCapacity(fetched.count)
            fetched.enumerateObjects { asset, _, _ in
                let raw = MediaFormatters.metadata(for: asset)
                computed[asset.localIdentifier] = AssetMeta(name: raw.name, size: raw.size)
            }
            let resultCopy = computed
            await MainActor.run {
                guard let self else { return }
                var addedBytes: Int64 = 0
                for (id, meta) in resultCopy {
                    self.metadataCache[id] = meta
                    if self.selectedIds.contains(id) {
                        addedBytes += meta.size
                    }
                }
                self.selectedTotalBytes += addedBytes
                self.metadataDirtyCount += resultCopy.count
                self.flushMetadataCache()
            }
        }
    }

    func jumpToRandomSwipe() {
        guard itemCount > 1 else { return }
        var next = Int.random(in: 0..<itemCount)
        if next == swipeIndex {
            next = (next + 1) % itemCount
        }
        swipeIndex = next
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func markIds(_ ids: [String], selected: Bool, respectFavoriteProtection: Bool = true) {
        if selected && respectFavoriteProtection && protectFavorites {
            let fetched = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
            var safeIds: [String] = []
            fetched.enumerateObjects { asset, _, _ in
                if !asset.isFavorite {
                    safeIds.append(asset.localIdentifier)
                }
            }
            var addedIds: [String] = []
            for id in safeIds {
                if selectedIds.insert(id).inserted {
                    addedIds.append(id)
                    if let cached = metadataCache[id] {
                        selectedTotalBytes += cached.size
                    }
                }
            }
            recomputeMissingSelectedSizes(for: addedIds)
        } else {
            var addedIds: [String] = []
            for id in ids {
                if selected {
                    if selectedIds.insert(id).inserted {
                        addedIds.append(id)
                        if let cached = metadataCache[id] {
                            selectedTotalBytes += cached.size
                        }
                    }
                } else {
                    if selectedIds.remove(id) != nil, let cached = metadataCache[id] {
                        selectedTotalBytes = max(0, selectedTotalBytes - cached.size)
                    }
                }
            }
            if !addedIds.isEmpty {
                recomputeMissingSelectedSizes(for: addedIds)
            }
        }
        persistProgress()
    }

    func toggleFavorite(for asset: PHAsset, completion: ((Bool) -> Void)? = nil) {
        let nextValue = !asset.isFavorite
        PHPhotoLibrary.shared().performChanges({
            let request = PHAssetChangeRequest(for: asset)
            request.isFavorite = nextValue
        }) { success, _ in
            Task { @MainActor in
                if success {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                completion?(success)
            }
        }
    }

    func clearSelection() {
        selectedIds.removeAll()
        selectedTotalBytes = 0
        showBatchReminder = false
        persistProgress()
    }

    private func persistProgress() {
        saveCurrentSwipePosition()
        let snapshot = PersistedProgress(
            reviewedIds: Array(reviewedIds),
            selectedIds: Array(selectedIds),
            totalBytesFreed: totalBytesFreed,
            totalItemsDeleted: totalItemsDeleted,
            dailyGoal: dailyGoal,
            lastActiveDay: lastActiveDay,
            reviewedToday: reviewedToday,
            deletedToday: deletedToday,
            protectFavorites: protectFavorites,
            swipePositions: swipePositions,
            activeDays: Array(activeDays)
        )
        progressStore.save(snapshot)
    }

    // MARK: - Swipe actions

    func skipCurrentSwipe() {
        guard let currentAsset = asset(at: swipeIndex) else { return }
        let rawIdx: Int
        if let indices = displayIndices, swipeIndex < indices.count {
            rawIdx = indices[swipeIndex]
        } else {
            rawIdx = swipeIndex
        }
        swipeHistory.append((
            index: swipeIndex,
            rawIndex: rawIdx,
            assetId: currentAsset.localIdentifier,
            wasSelected: isSelected(currentAsset),
            wasReviewed: reviewedIds.contains(currentAsset.localIdentifier)
        ))
        if swipeIndex < itemCount {
            swipeIndex += 1
        }
    }

    func recordSwipeDecision(markForDelete: Bool) {
        guard let currentAsset = asset(at: swipeIndex) else { return }
        ensureTodayBucket()
        let id = currentAsset.localIdentifier
        let wasSelected = isSelected(currentAsset)
        let wasReviewed = reviewedIds.contains(id)
        let rawIdx: Int
        if let indices = displayIndices, swipeIndex < indices.count {
            rawIdx = indices[swipeIndex]
        } else {
            rawIdx = swipeIndex
        }

        swipeHistory.append((
            index: swipeIndex,
            rawIndex: rawIdx,
            assetId: id,
            wasSelected: wasSelected,
            wasReviewed: wasReviewed
        ))

        if markForDelete {
            markSelected(currentAsset, selected: true)
            reviewedIds.remove(id)
            if sessionTarget != nil {
                sessionDeletedCount += 1
            }
            if selectedIds.count > 0 && selectedIds.count % 25 == 0 {
                showBatchReminder = true
            }
        } else {
            markSelected(currentAsset, selected: false)
            if reviewedIds.insert(id).inserted {
                reviewedToday += 1
                activeDays.insert(lastActiveDay)
            }
        }

        if let target = sessionTarget {
            sessionReviewedCount += 1
            if sessionReviewedCount >= target {
                showSessionComplete = true
            }
        }

        persistProgress()

        if !hideReviewed {
            if swipeIndex < itemCount {
                swipeIndex += 1
            }
        } else if !markForDelete {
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

        // O(1) instant re-insertion when hideReviewed removed the item — zero 19k-item loop!
        if hideReviewed && !last.wasReviewed && !last.wasSelected {
            if var indices = displayIndices {
                if last.rawIndex < fetchResult.count && fetchResult.object(at: last.rawIndex).localIdentifier == last.assetId {
                    let insertPos = min(max(0, last.index), indices.count)
                    if insertPos >= indices.count || indices[insertPos] != last.rawIndex {
                        indices.insert(last.rawIndex, at: insertPos)
                        displayIndices = indices
                        itemCount = indices.count
                    }
                } else {
                    rebuildDisplayIndicesForSimpleSort(preservingAssetId: last.assetId)
                }
            } else {
                rebuildDisplayIndicesForSimpleSort(preservingAssetId: last.assetId)
            }
        }

        swipeIndex = min(max(0, last.index), max(0, itemCount - 1))
        if let prevAsset = asset(at: swipeIndex), prevAsset.localIdentifier == last.assetId {
            markSelected(prevAsset, selected: last.wasSelected)
        } else {
            let fetched = PHAsset.fetchAssets(withLocalIdentifiers: [last.assetId], options: nil)
            if let asset = fetched.firstObject {
                markSelected(asset, selected: last.wasSelected)
            }
        }
        persistProgress()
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
                    self.ensureTodayBucket()
                    UINotificationFeedbackGenerator().notificationOccurred(.success)

                    if freedBytesEstimate <= 0 {
                        freedBytesEstimate = assetArray.reduce(Int64(0)) { acc, a in
                            acc + (self.metadataCache[a.localIdentifier]?.size ?? 0)
                        }
                    }

                    self.totalBytesFreed += freedBytesEstimate
                    self.totalItemsDeleted += deletedCount
                    self.deletedToday += deletedCount
                    self.activeDays.insert(self.lastActiveDay)
                    for id in ids {
                        self.reviewedIds.remove(id)
                        self.metadataCache.removeValue(forKey: id)
                    }
                    self.clearSelection()
                    self.swipeHistory.removeAll()
                    self.persistProgress()
                    self.reload()
                } else if let error {
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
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
