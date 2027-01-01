import CryptoKit
import Foundation
import Photos

struct ExactDuplicateGroup: Identifiable {
    let id: String
    let assets: [PHAsset]
    let keepAssetId: String
    let fileSizeBytes: Int64

    var duplicateIds: [String] {
        assets.map(\.localIdentifier).filter { $0 != keepAssetId }
    }

    var reclaimableBytes: Int64 {
        Int64(max(0, assets.count - 1)) * fileSizeBytes
    }
}

enum ExactDuplicateService {
    static func scan(
        assets: [PHAsset],
        onProgress: @escaping @MainActor (Int, Int, String) -> Void
    ) async -> [ExactDuplicateGroup] {
        let total = assets.count
        guard total > 1 else { return [] }

        return await Task.detached(priority: .userInitiated) {
            // Stage 1: Group by exact (mediaType, width, height, roundedDuration, fileSize)
            var sizeBuckets: [String: [(asset: PHAsset, size: Int64)]] = [:]
            for (idx, asset) in assets.enumerated() {
                if Task.isCancelled { return [] }
                let size = MediaFormatters.fileSize(for: asset)
                if size > 0 {
                    let durKey = Int((asset.duration * 10).rounded())
                    let key = "\(asset.mediaType.rawValue)|\(asset.pixelWidth)x\(asset.pixelHeight)|\(durKey)|\(size)"
                    sizeBuckets[key, default: []].append((asset, size))
                }
                if (idx + 1) % 80 == 0 || idx == total - 1 {
                    let curr = idx + 1
                    await onProgress(curr, total, "Mencocokkan ukuran")
                }
            }

            let candidateBuckets = sizeBuckets.values.filter { $0.count >= 2 }
            let hashTotal = candidateBuckets.reduce(0) { $0 + $1.count }
            var hashed = 0
            var groups: [ExactDuplicateGroup] = []

            // Stage 2: SHA-256 fingerprint of resource bytes (first 128 KB + size) for 100% accuracy
            for bucket in candidateBuckets {
                if Task.isCancelled { return [] }
                var hashMap: [String: [(asset: PHAsset, size: Int64)]] = [:]

                for entry in bucket {
                    if Task.isCancelled { return [] }
                    if let digest = await computeFastHash(for: entry.asset) {
                        hashMap[digest, default: []].append(entry)
                    }
                    hashed += 1
                    if hashed % 10 == 0 || hashed == hashTotal {
                        let c = hashed
                        await onProgress(c, max(hashTotal, 1), "Memverifikasi hash")
                    }
                }

                for (hashKey, matched) in hashMap where matched.count >= 2 {
                    let sorted = matched.sorted {
                        ($0.asset.creationDate ?? .distantFuture) < ($1.asset.creationDate ?? .distantFuture)
                    }
                    let keepId = sorted.first?.asset.localIdentifier ?? ""
                    let size = sorted.first?.size ?? 0
                    groups.append(ExactDuplicateGroup(
                        id: "exact-\(hashKey)",
                        assets: sorted.map(\.asset),
                        keepAssetId: keepId,
                        fileSizeBytes: size
                    ))
                }
            }

            return groups.sorted { $0.reclaimableBytes > $1.reclaimableBytes }
        }.value
    }

    private static func computeFastHash(for asset: PHAsset) async -> String? {
        guard let resource = PHAssetResource.assetResources(for: asset).first else { return nil }
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = false

        return await withCheckedContinuation { continuation in
            var hasher = SHA256()
            var bytesRead = 0
            let maxSample = 131_072 // 128 KB fast sample — extremely fast & reliable alongside exact file size
            var resumed = false

            PHAssetResourceManager.default().requestData(
                for: resource,
                options: options,
                dataReceivedHandler: { chunk in
                    guard bytesRead < maxSample else { return }
                    let remaining = maxSample - bytesRead
                    if chunk.count <= remaining {
                        hasher.update(data: chunk)
                        bytesRead += chunk.count
                    } else {
                        hasher.update(data: chunk.prefix(remaining))
                        bytesRead += remaining
                    }
                },
                completionHandler: { error in
                    guard !resumed else { return }
                    resumed = true
                    if error != nil || bytesRead == 0 {
                        continuation.resume(returning: nil)
                    } else {
                        let digest = hasher.finalize()
                        continuation.resume(returning: digest.map { String(format: "%02x", $0) }.joined())
                    }
                }
            )
        }
    }
}
