import AVFoundation
import Foundation
import Photos

enum CompressPreset: String, CaseIterable, Identifiable {
    case p1080 = "1080p"
    case p720 = "720p"

    var id: String { rawValue }

    var exportPreset: String {
        switch self {
        case .p1080: return AVAssetExportPreset1920x1080
        case .p720: return AVAssetExportPreset1280x720
        }
    }

    var hint: String {
        switch self {
        case .p1080: return "Tajam · hemat ~50–65%"
        case .p720: return "Super ringan · hemat ~70–80%"
        }
    }
}

struct CompressResult {
    let originalBytes: Int64
    let newBytes: Int64
    var savedBytes: Int64 { max(0, originalBytes - newBytes) }
}

enum VideoCompressError: LocalizedError {
    case assetUnavailable
    case exportFailed(String)
    case notSmaller
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .assetUnavailable:
            return "Video belum tersedia secara lokal (cek koneksi iCloud)."
        case .exportFailed(let msg):
            return "Kompresi gagal: \(msg)"
        case .notSmaller:
            return "Ukuran hasil tidak lebih kecil dari aslinya — video sudah cukup efisien."
        case .saveFailed(let msg):
            return "Gagal menyimpan salinan baru: \(msg)"
        }
    }
}

enum VideoCompressService {
    static func compress(
        asset: PHAsset,
        preset: CompressPreset,
        deleteOriginal: Bool,
        onProgress: @escaping @MainActor (Double) -> Void
    ) async throws -> CompressResult {
        let originalBytes = MediaFormatters.fileSize(for: asset)

        let avAsset = try await requestAVAsset(for: asset)
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("phoneswipe_\(UUID().uuidString).mp4")
        try? FileManager.default.removeItem(at: outputURL)

        let chosenPreset = AVAssetExportSession.exportPresets(compatibleWith: avAsset).contains(preset.exportPreset)
            ? preset.exportPreset
            : AVAssetExportPresetMediumQuality

        guard let session = AVAssetExportSession(asset: avAsset, presetName: chosenPreset) else {
            throw VideoCompressError.exportFailed("Preset tidak didukung")
        }

        session.outputURL = outputURL
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true

        let progressTask = Task {
            while !Task.isCancelled && session.status == .exporting || session.status == .waiting {
                let p = Double(session.progress)
                await onProgress(p)
                try? await Task.sleep(nanoseconds: 150_000_000)
            }
        }

        await session.export()
        progressTask.cancel()
        await onProgress(1.0)

        guard session.status == .completed else {
            try? FileManager.default.removeItem(at: outputURL)
            throw VideoCompressError.exportFailed(session.error?.localizedDescription ?? "dibatalkan")
        }

        let attrs = try? FileManager.default.attributesOfItem(atPath: outputURL.path)
        let newBytes = (attrs?[.size] as? Int64) ?? (attrs?[.size] as? NSNumber)?.int64Value ?? 0

        guard newBytes > 0 && (originalBytes == 0 || newBytes < originalBytes) else {
            try? FileManager.default.removeItem(at: outputURL)
            throw VideoCompressError.notSmaller
        }

        let creationDate = asset.creationDate
        let isFav = asset.isFavorite
        let location = asset.location

        try await saveAndOptionallyDelete(
            fileURL: outputURL,
            creationDate: creationDate,
            isFavorite: isFav,
            location: location,
            originalAsset: deleteOriginal ? asset : nil
        )

        try? FileManager.default.removeItem(at: outputURL)
        return CompressResult(originalBytes: originalBytes, newBytes: newBytes)
    }

    private static func requestAVAsset(for asset: PHAsset) async throws -> AVAsset {
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat

        return try await withCheckedThrowingContinuation { continuation in
            var resumed = false
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { avAsset, _, info in
                guard !resumed else { return }
                resumed = true
                if let avAsset {
                    continuation.resume(returning: avAsset)
                } else {
                    continuation.resume(throwing: VideoCompressError.assetUnavailable)
                }
            }
        }
    }

    private static func saveAndOptionallyDelete(
        fileURL: URL,
        creationDate: Date?,
        isFavorite: Bool,
        location: CLLocation?,
        originalAsset: PHAsset?
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                guard let req = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: fileURL) else {
                    return
                }
                req.creationDate = creationDate
                req.isFavorite = isFavorite
                req.location = location
                if let originalAsset {
                    PHAssetChangeRequest.deleteAssets([originalAsset] as NSArray)
                }
            }) { success, error in
                if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: VideoCompressError.saveFailed(error?.localizedDescription ?? "unknown"))
                }
            }
        }
    }
}
