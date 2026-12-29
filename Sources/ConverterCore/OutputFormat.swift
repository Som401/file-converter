import Foundation
import UniformTypeIdentifiers

public enum OutputFormat: String, CaseIterable, Identifiable, Sendable {
    case jpg, png, webp, heic, tiff, avif, bmp, pdf

    public var id: String { rawValue }
    public var fileExtension: String { rawValue }
    public var displayName: String { rawValue.uppercased() }

    public var type: UTType {
        switch self {
        case .jpg: return .jpeg
        case .png: return .png
        case .heic: return .heic
        case .tiff: return .tiff
        case .webp: return .webP
        case .avif: return UTType("public.avif") ?? .image
        case .bmp: return .bmp
        case .pdf: return .pdf
        }
    }

    /// Formats whose size depends on the quality setting.
    public var usesQuality: Bool {
        [.jpg, .heic, .webp, .avif].contains(self)
    }

    /// Whether this Mac can write the format right now.
    public var isAvailable: Bool {
        tool.map { $0.url != nil } ?? true
    }

    /// The extra tool that writes this format, when macOS cannot do it itself.
    public var tool: ExternalTool? {
        switch self {
        case .webp: return .cwebp
        case .avif: return ImageConverter.canWrite(type) ? nil : .avifenc
        default: return nil
        }
    }

    /// Formats that make sense for every one of the given files.
    public static func options(for files: [URL]) -> [OutputFormat] {
        guard !files.isEmpty, files.allSatisfy(ImageConverter.canRead) else { return [] }
        return allCases.filter { format in
            !files.allSatisfy { UTType(filenameExtension: $0.pathExtension) == format.type }
        }
    }
}
