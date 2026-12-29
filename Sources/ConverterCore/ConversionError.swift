import Foundation

public enum ConversionError: LocalizedError {
    case unreadable
    case noAccess
    case noSound
    case noText
    case locked
    case badPages(String, Int)
    case writeFailed
    case cancelled
    case missingTool(ExternalTool)

    public var errorDescription: String? {
        switch self {
        case .unreadable: return "This file could not be read. It may be damaged."
        case .noAccess:
            return "macOS does not allow reading this file. Allow Sanguine in System Settings, Privacy & Security, Files & Folders."
        case .noSound: return "This video has no sound to save."
        case .noText: return "This PDF has no text to save. It may be a scan."
        case .locked: return "This PDF is protected by a password."
        case .badPages(let part, let count):
            return "\u{201C}\(part)\u{201D} does not match the pages. This PDF has \(count == 1 ? "1 page" : "\(count) pages")."
        case .writeFailed: return "The converted file could not be written."
        case .cancelled: return "Cancelled."
        case .missingTool(let tool):
            return "\(tool.name) is not installed. In Terminal, run: \(tool.installCommand)"
        }
    }
}
