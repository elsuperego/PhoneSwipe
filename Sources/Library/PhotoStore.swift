import Photos
import SwiftUI
import UIKit

@MainActor
final class PhotoStore: ObservableObject {
    @Published var authorizationStatus: PHAuthorizationStatus = .notDetermined
    @Published var activeFilter: MediaFilter = .all
    @Published var itemCount: Int = 0
    @Published var selectedIds: Set<String> = []
    @Published var selectedTotalBytes: Int64 = 0
    @Published var isDeleting: Bool = false
    @Published var errorMessage: String?

    let imageManager = PHCachingImageManager()
    private(set) var fetchResult: PHFetchResult<PHAsset> = PHFetchResult()
    private var sizeCache: [String: Int64] = [:]

    var isAuthorized: Bool {
        authorizationStatus == .authorized || authorizationStatus == .limited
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
        reload()
    }

    func reload() {
        guard isAuthorized else { return }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]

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
        imageManager.stopCachingImagesForAllAssets()
    }

    func asset(at index: Int) -> PHAsset? {
        guard index >= 0 && index < fetchResult.count else { return nil }
        return fetchResult.object(at: index)
    }

    func isSelected(_ asset: PHAsset) -> Bool {
        selectedIds.contains(asset.localIdentifier)
    }

    func toggleSelection(for asset: PHAsset) {
        let id = asset.localIdentifier
        if selectedIds.contains(id) {
            selectedIds.remove(id)
            if let cached = sizeCache[id] {
                selectedTotalBytes = max(0, selectedTotalBytes - cached)
            }
        } else {
            selectedIds.insert(id)
            if let cached = sizeCache[id] {
                selectedTotalBytes += cached
            } else {
                Task.detached(priority: .utility) { [weak self] in
                    let bytes = MediaFormatters.fileSize(for: asset)
                    await MainActor.run {
                        guard let self else { return }
                        self.sizeCache[id] = bytes
                        if self.selectedIds.contains(id) {
                            self.selectedTotalBytes += bytes
                        }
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
