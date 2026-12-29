import Foundation
import UniformTypeIdentifiers

public enum OutputFormat: String, CaseIterable, Identifiable, Sendable {
    case jpg, png, webp, heic, tiff, avif, bmp, pdf
    case mp4, mov, webm, mkv, gif
    case mp3, m4a, wav, flac, ogg, opus, aiff
    case docx, odt, rtf, txt, html, pptx, odp, xlsx, ods, csv

    public var id: String { rawValue }
    public var fileExtension: String { rawValue }
    public var displayName: String { rawValue.uppercased() }

    public var type: UTType { UTType(filenameExtension: rawValue) ?? .data }

    func matches(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return ext == rawValue || ["jpeg": "jpg", "tif": "tiff", "aif": "aiff", "oga": "ogg", "m4v": "mp4"][ext] == rawValue
    }
}
