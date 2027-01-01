import Foundation
import Photos
import UIKit
import Vision

struct SimilarGroup: Identifiable {
    let id: String
    let assets: [PHAsset]
    let bestAssetId: String
    let matchScores: [String: Int] // localIdentifier -> percentage (0-100)

    var duplicateIds: [String] {
        assets.map(\.localIdentifier).filter { $0 != bestAssetId }
    }
}

enum SimilarScanService {
    private static func aspectRatio(of asset: PHAsset) -> Double {
        guard asset.pixelHeight > 0 else { return 1.0 }
        return Double(asset.pixelWidth) / Double(asset.pixelHeight)
    }

    private static func aspectsCompatible(_ a: PHAsset, _ b: PHAsset) -> Bool {
        let ra = aspectRatio(of: a)
        let rb = aspectRatio(of: b)
        let maxR = max(ra, rb)
        guard maxR > 0 else { return true }
        return abs(ra - rb) / maxR <= 0.14
    }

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
            reqOptions.deliveryMode = .highQualityFormat
            reqOptions.resizeMode = .exact
            reqOptions.isNetworkAccessAllowed = false

            let targetSize = CGSize(width: 384, height: 384)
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
                    request.revision = VNGenerateImageFeaturePrintRequestRevision1
                    let handler = VNImageRequestHandler(cgImage: cgImg, options: [:])
                    try? handler.perform([request])
                    if let obs = request.results?.first as? VNFeaturePrintObservation {
                        prints.append((asset: asset, print: obs))
                    }
                }

                if (idx + 1) % 20 == 0 || idx == total - 1 {
                    let current = idx + 1
                    await onProgress(current, total)
                }
            }

            if Task.isCancelled { return [] }

            // Greedy clustering with aspect-ratio gate + Revision-1 distance scale
            var clusters: [(repAsset: PHAsset, rep: VNFeaturePrintObservation, items: [(asset: PHAsset, dist: Float)])] = []
            for entry in prints {
                if Task.isCancelled { return [] }
                var bestMatch: (index: Int, dist: Float)?
                for (cIdx, cluster) in clusters.enumerated() {
                    guard aspectsCompatible(cluster.repAsset, entry.asset) else { continue }
                    var dist: Float = .greatestFiniteMagnitude
                    try? cluster.rep.computeDistance(&dist, to: entry.print)
                    if dist <= maxDistance {
                        if bestMatch == nil || dist < bestMatch!.dist {
                            bestMatch = (cIdx, dist)
                        }
                    }
                }
                if let match = bestMatch {
                    clusters[match.index].items.append((entry.asset, match.dist))
                } else {
                    clusters.append((repAsset: entry.asset, rep: entry.print, items: [(entry.asset, 0.0)]))
                }
            }

            let groups: [SimilarGroup] = clusters
                .filter { $0.items.count >= 2 }
                .enumerated()
                .map { idx, cluster in
                    let sortedItems = cluster.items.sorted { a, b in
                        let areaA = a.asset.pixelWidth * a.asset.pixelHeight
                        let areaB = b.asset.pixelWidth * b.asset.pixelHeight
                        if areaA != areaB { return areaA > areaB }
                        return (a.asset.creationDate ?? .distantPast) > (b.asset.creationDate ?? .distantPast)
                    }
                    let bestId = sortedItems.first?.asset.localIdentifier ?? ""
                    var scores: [String: Int] = [:]
                    for item in sortedItems {
                        let pct = max(50, min(100, Int((1.0 - Double(item.dist) / 1.0) * 100.0)))
                        scores[item.asset.localIdentifier] = pct
                    }
                    return SimilarGroup(
                        id: "group-\(idx)-\(bestId)",
                        assets: sortedItems.map(\.asset),
                        bestAssetId: bestId,
                        matchScores: scores
                    )
                }
                .sorted { $0.assets.count > $1.assets.count }

            return groups
        }.value
    }
}
