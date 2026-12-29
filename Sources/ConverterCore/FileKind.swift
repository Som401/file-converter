import Foundation
import UniformTypeIdentifiers

public enum FileKind: Sendable {
    case image, video, audio, pdf, document, slides, sheet

    /// Listed by extension because macOS has no built-in type for several of these.
    public static let videoExtensions = [
        "mp4", "m4v", "mov", "mkv", "webm", "avi", "wmv", "flv", "mpg", "mpeg", "3gp", "mts", "m2ts",
    ]
    public static let audioExtensions = [
        "mp3", "m4a", "aac", "wav", "flac", "ogg", "oga", "opus", "aiff", "aif", "wma", "caf",
    ]

    public static let documentExtensions = ["doc", "docx", "odt", "rtf", "txt"]
    public static let slidesExtensions = ["ppt", "pptx", "odp"]
    public static let sheetExtensions = ["xls", "xlsx", "ods", "csv"]

    public init?(_ url: URL) {
        let ext = url.pathExtension.lowercased()
        if Self.videoExtensions.contains(ext) {
            self = .video
        } else if Self.audioExtensions.contains(ext) {
            self = .audio
        } else if ext == "pdf" {
            self = .pdf
        } else if Self.documentExtensions.contains(ext) {
            self = .document
        } else if Self.slidesExtensions.contains(ext) {
            self = .slides
        } else if Self.sheetExtensions.contains(ext) {
            self = .sheet
        } else if ImageConverter.canRead(url) {
            self = .image
        } else {
            return nil
        }
    }

    /// In the order of the wheel's slices.
    public var formats: [OutputFormat] {
        switch self {
        case .image: return [.jpg, .png, .webp, .heic, .tiff, .avif, .bmp, .pdf]
        case .video: return [.mp4, .mov, .webm, .mkv, .gif, .mp3]
        case .audio: return [.mp3, .m4a, .wav, .flac, .ogg, .opus, .aiff]
        case .pdf: return [.jpg, .png, .txt]
        case .document: return [.pdf, .docx, .odt, .rtf, .txt, .html]
        case .slides: return [.pdf, .pptx, .odp]
        case .sheet: return [.pdf, .xlsx, .ods, .csv]
        }
    }

    /// The extra tool that writes this format from this kind of file, when macOS cannot.
    func tool(for format: OutputFormat) -> ExternalTool? {
        switch self {
        case .pdf: return nil
        case .document, .slides, .sheet: return .libreOffice
        case .video, .audio: return .ffmpeg
        case .image:
            switch format {
            case .webp: return .cwebp
            case .avif: return ImageConverter.canWrite(format.type) ? nil : .avifenc
            default: return nil
            }
        }
    }

    /// Everything the app can open, for the file picker.
    public static var readableTypes: [UTType] {
        [.image, .movie, .audio, .pdf]
            + (videoExtensions + audioExtensions + documentExtensions + slidesExtensions + sheetExtensions).compactMap { UTType(filenameExtension: $0) }
    }
}
