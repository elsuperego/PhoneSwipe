import CoreGraphics
import Foundation
import Photos
import UIKit

struct BlurCandidate: Identifiable {
    let asset: PHAsset
    let sharpness: Double   // Lower = blurrier

    var id: String { asset.localIdentifier }
}

enum BlurScanService {
    static func scan(
        assets: [PHAsset],
        threshold: Double,
        onProgress: @escaping @MainActor (Int, Int) -> Void
    ) async -> [BlurCandidate] {
        let total = assets.count
        guard total > 0 else { return [] }

        return await Task.detached(priority: .userInitiated) {
            let manager = PHImageManager.default()
            let reqOptions = PHImageRequestOptions()
            reqOptions.isSynchronous = true
            reqOptions.deliveryMode = .fastFormat
            reqOptions.resizeMode = .fast
            reqOptions.isNetworkAccessAllowed = false

            let targetSize = CGSize(width: 160, height: 160)
            var candidates: [BlurCandidate] = []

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

                if let cgImg, let score = laplacianVariance(for: cgImg), score < threshold {
                    candidates.append(BlurCandidate(asset: asset, sharpness: score))
                }

                if (idx + 1) % 30 == 0 || idx == total - 1 {
                    let current = idx + 1
                    await onProgress(current, total)
                }
            }

            if Task.isCancelled { return [] }
            return candidates.sorted { $0.sharpness < $1.sharpness }
        }.value
    }

    private static func laplacianVariance(for image: CGImage) -> Double? {
        let width = 128
        let height = 128
        var pixels = [UInt8](repeating: 0, count: width * height)

        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            return nil
        }

        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        var sum: Double = 0
        var sumSq: Double = 0
        var count: Double = 0

        for y in 1..<(height - 1) {
            let row = y * width
            let rowUp = (y - 1) * width
            let rowDown = (y + 1) * width
            for x in 1..<(width - 1) {
                let c = Double(pixels[row + x])
                let l = Double(pixels[row + x - 1])
                let r = Double(pixels[row + x + 1])
                let u = Double(pixels[rowUp + x])
                let d = Double(pixels[rowDown + x])
                let lap = (4.0 * c) - l - r - u - d
                sum += lap
                sumSq += lap * lap
                count += 1
            }
        }

        guard count > 0 else { return nil }
        let mean = sum / count
        return (sumSq / count) - (mean * mean)
    }
}
