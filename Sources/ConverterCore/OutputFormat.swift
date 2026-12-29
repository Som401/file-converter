import Foundation
import UniformTypeIdentifiers

public enum OutputFormat: String, CaseIterable, Identifiable, Sendable {
    case jpg, png, webp, heic, tiff, avif, bmp, pdf
    case mp4, mov, webm, mkv, gif
    case mp3, m4a, wav, flac, ogg, opus, aiff

    public var id: String { rawValue }
    public var fileExtension: String { rawValue }
    public var displayName: String { rawValue.uppercased() }

    public var type: UTType { UTType(filenameExtension: rawValue) ?? .data }

    /// Whether this Mac can write the format right now.
    public var isAvailable: Bool {
        tool.map { $0.url != nil } ?? true
    }

    /// The extra tool that writes this format, when macOS cannot do it itself.
    public var tool: ExternalTool? {
        switch self {
        case .jpg, .png, .heic, .tiff, .bmp, .pdf: return nil
        case .webp: return .cwebp
        case .avif: return ImageConverter.canWrite(type) ? nil : .avifenc
        default: return .ffmpeg
        }
    }

    /// Formats that make sense for every one of the given files.
    public static func options(for files: [URL]) -> [OutputFormat] {
        let kinds = files.map { FileKind($0) }
        guard let first = kinds.first, let first else { return [] }
        return first.formats.filter { format in
            kinds.allSatisfy { $0?.formats.contains(format) == true }
                && !files.allSatisfy(format.matches)
        }
    }

    private func matches(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return ext == rawValue || ["jpeg": "jpg", "tif": "tiff", "aif": "aiff", "oga": "ogg", "m4v": "mp4"][ext] == rawValue
    }
}
