import Foundation
import UniformTypeIdentifiers

public enum OutputFormat: String, CaseIterable, Identifiable, Sendable {
    case jpg, png, heic, tiff, webp, pdf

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
        case .pdf: return .pdf
        }
    }

    /// Formats whose size depends on the quality setting.
    public var usesQuality: Bool {
        self == .jpg || self == .heic || self == .webp
    }

    /// Whether this Mac can write the format right now.
    public var isAvailable: Bool {
        self != .webp || ExternalTool.cwebp.url != nil
    }

    /// Formats that make sense for every one of the given files.
    public static func options(for files: [URL]) -> [OutputFormat] {
        guard !files.isEmpty, files.allSatisfy(ImageConverter.canRead) else { return [] }
        return allCases.filter { format in
            !files.allSatisfy { UTType(filenameExtension: $0.pathExtension) == format.type }
        }
    }
}
