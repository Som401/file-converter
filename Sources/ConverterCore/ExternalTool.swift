import Foundation

/// A command-line tool installed with Homebrew. Apps started from Finder do not
/// inherit the shell's PATH, so the Homebrew folders are searched directly.
public struct ExternalTool: Sendable {
    public let name: String
    public let installCommand: String

    public static let cwebp = ExternalTool(name: "cwebp", installCommand: "brew install webp")
    public static let avifenc = ExternalTool(name: "avifenc", installCommand: "brew install libavif")
    public static let ffmpeg = ExternalTool(name: "ffmpeg", installCommand: "brew install ffmpeg")
    public static let libreOffice = ExternalTool(
        name: "LibreOffice", installCommand: "brew install --cask libreoffice",
        paths: ["/Applications/LibreOffice.app/Contents/MacOS/soffice",
                NSHomeDirectory() + "/Applications/LibreOffice.app/Contents/MacOS/soffice"])
    static let ffprobe = ExternalTool(name: "ffprobe", installCommand: "brew install ffmpeg")

    private let paths: [String]

    init(name: String, installCommand: String, paths: [String]? = nil) {
        self.name = name
        self.installCommand = installCommand
        self.paths = paths ?? ["/opt/homebrew/bin/\(name)", "/usr/local/bin/\(name)"]
    }

    public var url: URL? {
        paths.first { FileManager.default.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    /// Runs the tool and waits for it to finish.
    /// - Parameter onOutput: receives what the tool prints, as it arrives.
    func run(
        _ arguments: [String], control: ConversionControl = ConversionControl(),
        onOutput: (Data) -> Void = { _ in }
    ) throws {
        guard let url else { throw ConversionError.missingTool(self) }
        let process = Process()
        let output = Pipe()
        process.executableURL = url
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try control.start(process)
        defer { control.finish() }
        while case let data = output.fileHandleForReading.availableData, !data.isEmpty { onOutput(data) }
        process.waitUntilExit()
        if control.isCancelled { throw ConversionError.cancelled }
        guard process.terminationStatus == 0 else { throw ConversionError.writeFailed }
    }
}
