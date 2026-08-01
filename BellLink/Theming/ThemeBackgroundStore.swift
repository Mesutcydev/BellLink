import Foundation
import ImageIO
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#endif

/// Actor-isolated background image pipeline. Files live under
/// Application Support/Themes/Backgrounds/ — never base64 in UserDefaults.
actor ThemeBackgroundStore {
    static let shared = ThemeBackgroundStore()

    private let fileManager = FileManager.default
    private let maxLongEdge: CGFloat = 2400
    private let jpegQuality: CGFloat = 0.82

    private var directoryURL: URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("Themes/Backgrounds", isDirectory: true)
    }

    func prepareDirectory() throws {
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    }

    func url(for fileName: String) -> URL {
        directoryURL.appendingPathComponent(fileName)
    }

    /// Downsamples to ~2200–2600 long edge and writes HEIC when available, else JPEG.
    func importImageData(_ data: Data, preferredName: String? = nil) async throws -> String {
        try prepareDirectory()
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw ThemeBackgroundError.invalidImage
        }
        let downsampled = try downsample(source: source, maxLongEdge: maxLongEdge)
        let stem = preferredName?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? UUID().uuidString

        // Prefer HEIC; fall back to JPEG when encode is unavailable (common on Simulator).
        if let heicName = try? writeEncoded(image: downsampled, stem: stem, type: .heic, ext: "heic") {
            return heicName
        }
        return try writeEncoded(image: downsampled, stem: stem, type: .jpeg, ext: "jpg")
    }

    func loadUIImage(fileName: String) throws -> UIImage {
        let path = url(for: fileName)
        guard fileManager.fileExists(atPath: path.path) else {
            throw ThemeBackgroundError.missingFile
        }
        guard let image = UIImage(contentsOfFile: path.path) else {
            throw ThemeBackgroundError.invalidImage
        }
        return image
    }

    func delete(fileName: String?) throws {
        guard let fileName, !fileName.isEmpty else { return }
        let path = url(for: fileName)
        if fileManager.fileExists(atPath: path.path) {
            try fileManager.removeItem(at: path)
        }
    }

    func fileExists(_ fileName: String?) -> Bool {
        guard let fileName, !fileName.isEmpty else { return false }
        return fileManager.fileExists(atPath: url(for: fileName).path)
    }

    // MARK: - Private

    private func writeEncoded(image: CGImage, stem: String, type: UTType, ext: String) throws -> String {
        let fileName = "\(stem).\(ext)"
        let destURL = url(for: fileName)
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            data, type.identifier as CFString, 1, nil
        ) else {
            throw ThemeBackgroundError.writeFailed
        }
        let quality: CGFloat = (type == .jpeg) ? jpegQuality : 0.78
        let props: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality
        ]
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            throw ThemeBackgroundError.writeFailed
        }
        try (data as Data).write(to: destURL, options: .atomic)
        return fileName
    }

    private func downsample(source: CGImageSource, maxLongEdge: CGFloat) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceShouldCache: false,
        ]
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, options as CFDictionary) as? [CFString: Any],
              let pixelWidth = props[kCGImagePropertyPixelWidth] as? CGFloat,
              let pixelHeight = props[kCGImagePropertyPixelHeight] as? CGFloat
        else {
            throw ThemeBackgroundError.invalidImage
        }
        let longEdge = max(pixelWidth, pixelHeight)
        let maxDim = longEdge > maxLongEdge ? maxLongEdge : longEdge
        let downsampleOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDim,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, downsampleOptions as CFDictionary) else {
            throw ThemeBackgroundError.invalidImage
        }
        return image
    }
}

enum ThemeBackgroundError: LocalizedError {
    case invalidImage
    case missingFile
    case writeFailed

    var errorDescription: String? {
        switch self {
        case .invalidImage: return "Could not read that image."
        case .missingFile: return "Background image is missing."
        case .writeFailed: return "Could not save the background image."
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
