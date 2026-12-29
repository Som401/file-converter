import AppKit
import ConverterCore
import SwiftUI

extension FileAction {
    var symbol: String {
        switch self {
        case .convert(let format): return format.symbol
        case .merge: return "arrow.triangle.merge"
        case .split: return "scissors"
        }
    }
}

extension OutputFormat {
    var symbol: String {
        switch self {
        case .jpg: return "photo"
        case .png: return "square.on.circle"
        case .webp: return "globe"
        case .heic: return "iphone"
        case .tiff: return "camera.aperture"
        case .avif: return "sparkles"
        case .bmp: return "square.grid.3x3"
        case .pdf: return "doc.richtext"
        case .mp4, .mov: return "film"
        case .webm: return "play.rectangle.on.rectangle"
        case .mkv: return "film.stack"
        case .gif: return "photo.stack"
        case .mp3, .m4a: return "music.note"
        case .wav, .aiff: return "waveform"
        case .flac: return "hifispeaker"
        case .ogg, .opus: return "headphones"
        case .docx, .odt, .rtf: return "doc.text"
        case .txt: return "text.alignleft"
        case .html: return "chevron.left.forwardslash.chevron.right"
        case .pptx, .odp: return "rectangle.on.rectangle"
        case .xlsx, .ods, .csv: return "tablecells"
        }
    }
}

extension Color {
    /// The app's one highlight color, also used in its logo.
    static let brand = Color(red: 0.87, green: 0.18, blue: 0.11)

    // The wheel, with light and dark chosen separately.
    static let wheelRing = dynamic(light: 0xE5E7E9, dark: 0x242629)
    static let wheelSlice = dynamic(light: 0xEEF0F1, dark: 0x36393D)
    static let wheelGlow = dynamic(light: 0xF8F9F9, dark: 0x42464B)
    static let wheelOutline = dynamic(light: 0xCDD0D3, dark: 0x54585E)
    static let wheelCenter = dynamic(light: 0xFFFFFF, dark: 0x191A1C)
    static let wheelPill = dynamic(light: 0xFFFFFF, dark: 0x303337)

    private static func dynamic(light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}
