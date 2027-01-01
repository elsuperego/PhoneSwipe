import Foundation
import Photos
import UIKit
import Vision

struct SimilarGroup: Identifiable {
    let id: String
    let assets: [PHAsset]
    let bestAssetId: String

    var duplicateIds: [String] {
        assets.map(\.localIdentifier).filter { $0 != bestAssetId }
    }
}

enum SimilarScanService {
    static func scan(
        assets: [PHAsset],
        maxDistance: Float,
        onProgress: @escaping @MainActor (Int, Int) -> Void
    ) async -> [SimilarGroup] {
        let total = assets.count
        guard total > 1 else { return [] }

        return await Task.detached(priority: .userInitiated) {
            let manager = PHImageManager.default()
            let reqOptions = PHImageRequestOptions()
            reqOptions.isSynchronous = true
            reqOptions.deliveryMode = .fastFormat
            reqOptions.resizeMode = .fast
            reqOptions.isNetworkAccessAllowed = false

            let targetSize = CGSize(width: 256, height: 256)
            var prints: [(asset: PHAsset, print: VNFeaturePrintObservation)] = []
            prints.reserveCapacity(total)

            for (idx, asset) in assets.enumerated() {
                if Task.isCancelled { return [] }

                var cgImg: CGImage?
                manager.requestImage(
                    for: asset,
                    targetSize: targetSize,
                    contentMode: .aspectFit,
                    options: reqOptions
                ) { image, _ in
                    cgImg = image?.cgImage
                }

                if let cgImg {
                    let request = VNGenerateImageFeaturePrintRequest()
                    let handler = VNImageRequestHandler(cgImage: cgImg, options: [:])
                    try? handler.perform([request])
                    if let obs = request.results?.first as? VNFeaturePrintObservation {
                        prints.append((asset: asset, print: obs))
                    }
                }

                if (idx + 1) % 25 == 0 || idx == total - 1 {
                    let current = idx + 1
                    await onProgress(current, total)
                }
            }

            if Task.isCancelled { return [] }

            // Greedy clustering by feature-print distance
            var clusters: [(rep: VNFeaturePrintObservation, items: [PHAsset])] = []
            for entry in prints {
                if Task.isCancelled { return [] }
                var matchedIndex: Int?
                for (cIdx, cluster) in clusters.enumerated() {
                    var dist: Float = .greatestFiniteMagnitude
                    try? cluster.rep.computeDistance(&dist, to: entry.print)
                    if dist <= maxDistance {
                        matchedIndex = cIdx
                        break
                    }
                }
                if let matchedIndex {
                    clusters[matchedIndex].items.append(entry.asset)
                } else {
                    clusters.append((rep: entry.print, items: [entry.asset]))
                }
            }

            let groups: [SimilarGroup] = clusters
                .filter { $0.items.count >= 2 }
                .enumerated()
                .map { idx, cluster in
                    let sorted = cluster.items.sorted { a, b in
                        let areaA = a.pixelWidth * a.pixelHeight
                        let areaB = b.pixelWidth * b.pixelHeight
                        if areaA != areaB { return areaA > areaB }
                        return (a.creationDate ?? .distantPast) > (b.creationDate ?? .distantPast)
                    }
                    let bestId = sorted.first?.localIdentifier ?? ""
                    return SimilarGroup(
                        id: "group-\(idx)-\(bestId)",
                        assets: sorted,
                        bestAssetId: bestId
                    )
                }
                .sorted { $0.assets.count > $1.assets.count }

            return groups
        }.value
    }
}
