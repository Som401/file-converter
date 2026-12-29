import Foundation

/// A command-line tool installed with Homebrew. Apps started from Finder do not
/// inherit the shell's PATH, so the Homebrew folders are searched directly.
public struct ExternalTool: Sendable {
    public let name: String
    public let installCommand: String

    public static let cwebp = ExternalTool(name: "cwebp", installCommand: "brew install webp")
    public static let avifenc = ExternalTool(name: "avifenc", installCommand: "brew install libavif")

    public var url: URL? {
        ["/opt/homebrew/bin", "/usr/local/bin"]
            .map { URL(fileURLWithPath: $0).appendingPathComponent(name) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    func run(_ arguments: [String]) throws {
        guard let url else { throw ConversionError.missingTool(self) }
        let process = Process()
        process.executableURL = url
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw ConversionError.writeFailed }
    }
}
