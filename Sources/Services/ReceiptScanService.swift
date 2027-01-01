import Foundation
import Photos
import UIKit
import Vision

struct ReceiptCandidate: Identifiable {
    let asset: PHAsset
    let matchedTag: String

    var id: String { asset.localIdentifier }
}

enum ReceiptScanService {
    private static let rules: [(tag: String, keywords: [String])] = [
        ("OTP", ["otp", "kode verifikasi", "verification code", "jangan berikan kode"]),
        ("QRIS", ["qris", "nmid"]),
        ("Transfer", ["transfer berhasil", "transaksi berhasil", "pembayaran berhasil", "gopay", "ovo", "dana", "shopeepay", "bca", "mandiri", "bni", "bri"]),
        ("Struk", ["total pembayaran", "subtotal", "grand total", "no. pesanan", "order id", "no. resi", "invoice", "rp."])
    ]

    static func scan(
        assets: [PHAsset],
        onProgress: @escaping @MainActor (Int, Int) -> Void
    ) async -> [ReceiptCandidate] {
        let total = assets.count
        guard total > 0 else { return [] }

        return await Task.detached(priority: .userInitiated) {
            let manager = PHImageManager.default()
            let reqOptions = PHImageRequestOptions()
            reqOptions.isSynchronous = true
            reqOptions.deliveryMode = .highQualityFormat
            reqOptions.resizeMode = .fast
            reqOptions.isNetworkAccessAllowed = false

            let targetSize = CGSize(width: 720, height: 1280)
            var results: [ReceiptCandidate] = []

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
                    let request = VNRecognizeTextRequest()
                    request.recognitionLevel = .fast
                    request.usesLanguageCorrection = false
                    let handler = VNImageRequestHandler(cgImage: cgImg, options: [:])
                    try? handler.perform([request])

                    if let observations = request.results, !observations.isEmpty {
                        let fullText = observations
                            .compactMap { $0.topCandidates(1).first?.string }
                            .joined(separator: " ")
                            .lowercased()

                        if let match = matchTag(in: fullText) {
                            results.append(ReceiptCandidate(asset: asset, matchedTag: match))
                        }
                    }
                }

                if (idx + 1) % 15 == 0 || idx == total - 1 {
                    let current = idx + 1
                    await onProgress(current, total)
                }
            }

            return results
        }.value
    }

    private static func matchTag(in lowercasedText: String) -> String? {
        for rule in rules {
            for kw in rule.keywords {
                if lowercasedText.contains(kw) {
                    return rule.tag
                }
            }
        }
        return nil
    }
}
