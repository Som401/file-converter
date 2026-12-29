import Foundation

public enum ConversionError: LocalizedError {
    case unreadable
    case writeFailed
    case missingTool(ExternalTool)

    public var errorDescription: String? {
        switch self {
        case .unreadable:
            return "This file could not be read as an image."
        case .writeFailed:
            return "The converted file could not be written."
        case .missingTool(let tool):
            return "\(tool.name) is not installed. In Terminal, run: \(tool.installCommand)"
        }
    }
}
