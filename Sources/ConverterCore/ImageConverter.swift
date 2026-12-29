import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ImageConverter {
    public static func canRead(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return readableTypes.contains(type.identifier) && type.conforms(to: .image)
    }

    private static let readableTypes = Set(CGImageSourceCopyTypeIdentifiers() as? [String] ?? [])

    static func canWrite(_ type: UTType) -> Bool { writableTypes.contains(type.identifier) }

    private static let writableTypes = Set(CGImageDestinationCopyTypeIdentifiers() as? [String] ?? [])

    /// Converts one image and returns the new file. The original is never changed.
    /// - Parameters:
    ///   - quality: 0 to 1, used by JPG, HEIC, WebP and AVIF.
    ///   - folder: where to save; next to the original when nil.
    public static func convert(
        _ input: URL, to format: OutputFormat, quality: Double = 0.85, folder: URL? = nil
    ) throws -> URL {
        guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
              CGImageSourceGetCount(source) > 0 else { throw ConversionError.unreadable }

        let workFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent("FileConverter-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workFolder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workFolder) }
        let output = workFolder.appendingPathComponent("output.\(format.fileExtension)")

        switch format {
        case .pdf:
            try writePDF(source, to: output)
        case .webp:
            let intermediate = workFolder.appendingPathComponent("input.png")
            try writeImage(source, type: .png, quality: nil, to: intermediate)
            try ExternalTool.cwebp.run([
                "-quiet", "-metadata", "all", "-q", String(Int((quality * 100).rounded())),
                intermediate.path, "-o", output.path,
            ])
        case .avif where format.tool != nil:
            let intermediate = workFolder.appendingPathComponent("input.png")
            try writeImage(source, type: .png, quality: nil, to: intermediate)
            try ExternalTool.avifenc.run([
                "-q", String(Int((quality * 100).rounded())), "-s", "7", intermediate.path, output.path,
            ])
        case .jpg, .heic, .avif:
            try writeImage(source, type: format.type, quality: quality, to: output)
        case .png, .tiff, .bmp:
            try writeImage(source, type: format.type, quality: nil, to: output)
        }

        return try OutputNaming.place(
            output,
            as: input.deletingPathExtension().lastPathComponent,
            extension: format.fileExtension,
            in: folder ?? input.deletingLastPathComponent())
    }

    // MARK: - Reading

    private static func properties(_ source: CGImageSource, _ index: Int) -> [CFString: Any] {
        CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] ?? [:]
    }

    /// Loads a full-size image, turned upright. Cameras often store photos
    /// sideways with a rotation note that not every output format can carry.
    private static func uprightImage(_ source: CGImageSource, _ index: Int) throws -> CGImage {
        let info = properties(source, index)
        let orientation = (info[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let image: CGImage?
        if orientation == 1 {
            image = CGImageSourceCreateImageAtIndex(source, index, nil)
        } else {
            let width = (info[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
            let height = (info[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
            image = CGImageSourceCreateThumbnailAtIndex(source, index, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: max(width, height),
            ] as CFDictionary)
        }
        guard let image else { throw ConversionError.unreadable }
        return image
    }

    // MARK: - Writing

    private static func writeImage(_ source: CGImageSource, type: UTType, quality: Double?, to url: URL) throws {
        let index = CGImageSourceGetPrimaryImageIndex(source)
        var image = try uprightImage(source, index)
        if type == .jpeg || type == .bmp { image = flattenedOnWhite(image) }

        // Keep the date, camera and location details; the rotation is already applied.
        var info = properties(source, index)
        info[kCGImagePropertyOrientation] = 1
        if var tiff = info[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            info[kCGImagePropertyTIFFDictionary] = tiff
        }
        if let quality { info[kCGImageDestinationLossyCompressionQuality] = quality }

        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL, type.identifier as CFString, 1, nil) else { throw ConversionError.writeFailed }
        CGImageDestinationAddImage(destination, image, info as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ConversionError.writeFailed }
    }

    /// JPG and BMP have no transparency; without this, clear areas would turn black.
    private static func flattenedOnWhite(_ image: CGImage) -> CGImage {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return image
        default: break
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return image }
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(bounds)
        context.draw(image, in: bounds)
        return context.makeImage() ?? image
    }

    private static func writePDF(_ source: CGImageSource, to url: URL) throws {
        guard let context = CGContext(url as CFURL, mediaBox: nil, nil) else { throw ConversionError.writeFailed }
        // A scanned TIFF can hold several pages; other formats use their main image.
        let isTIFF = CGImageSourceGetType(source) as String? == UTType.tiff.identifier
        let indexes = isTIFF
            ? Array(0..<CGImageSourceGetCount(source))
            : [CGImageSourceGetPrimaryImageIndex(source)]
        for index in indexes {
            let image = try uprightImage(source, index)
            // Large photos are scaled to an A4-sized page, keeping every pixel.
            let scale = min(1, 842 / CGFloat(max(image.width, image.height)))
            var page = CGRect(
                x: 0, y: 0, width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
            context.beginPage(mediaBox: &page)
            context.draw(image, in: page)
            context.endPage()
        }
        context.closePDF()
    }
}
