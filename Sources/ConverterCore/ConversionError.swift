import Foundation

public enum ConversionError: LocalizedError {
    case unreadable
    case noSound
    case writeFailed
    case cancelled
    case missingTool(ExternalTool)

    public var errorDescription: String? {
        switch self {
        case .unreadable: return "This file could not be read. It may be damaged."
        case .noSound: return "This video has no sound to save."
        case .writeFailed: return "The converted file could not be written."
        case .cancelled: return "Cancelled."
        case .missingTool(let tool):
            return "\(tool.name) is not installed. In Terminal, run: \(tool.installCommand)"
        }
    }
}
