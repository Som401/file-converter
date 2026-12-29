import Foundation
import UniformTypeIdentifiers

public enum FileKind: Sendable {
    case image, video, audio

    /// Listed by extension because macOS has no built-in type for several of these.
    public static let videoExtensions = [
        "mp4", "m4v", "mov", "mkv", "webm", "avi", "wmv", "flv", "mpg", "mpeg", "3gp", "mts", "m2ts",
    ]
    public static let audioExtensions = [
        "mp3", "m4a", "aac", "wav", "flac", "ogg", "oga", "opus", "aiff", "aif", "wma", "caf",
    ]

    public init?(_ url: URL) {
        let ext = url.pathExtension.lowercased()
        if Self.videoExtensions.contains(ext) {
            self = .video
        } else if Self.audioExtensions.contains(ext) {
            self = .audio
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
        }
    }

    /// Everything the app can open, for the file picker.
    public static var readableTypes: [UTType] {
        [.image, .movie, .audio] + (videoExtensions + audioExtensions).compactMap { UTType(filenameExtension: $0) }
    }
}
