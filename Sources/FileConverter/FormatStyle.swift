import ConverterCore
import SwiftUI

extension OutputFormat {
    var symbol: String {
        switch self {
        case .jpg: return "photo.fill"
        case .png: return "square.on.circle.fill"
        case .heic: return "iphone"
        case .tiff: return "camera.aperture"
        case .webp: return "globe"
        case .pdf: return "doc.richtext.fill"
        }
    }

    var tint: Color {
        switch self {
        case .jpg: return .orange
        case .png: return .blue
        case .heic: return .purple
        case .tiff: return .teal
        case .webp: return .green
        case .pdf: return .red
        }
    }
}
