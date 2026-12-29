import Foundation

/// Converts any supported file with the right engine.
public enum Converter {
    /// Converts one file and returns the new one. The original is never changed.
    /// - Parameters:
    ///   - quality: 0 to 1, for formats that trade size for quality.
    ///   - folder: where to save; next to the original when nil.
    public static func convert(
        _ input: URL, to format: OutputFormat, quality: Double = 0.85, folder: URL? = nil,
        control: ConversionControl = ConversionControl()
    ) throws -> URL {
        // Work in a temporary folder, so that a failed or cancelled conversion leaves nothing behind.
        let workFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent("FileConverter-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workFolder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workFolder) }
        let output = workFolder.appendingPathComponent("output.\(format.fileExtension)")

        switch FileKind(input) {
        case .image: try ImageConverter.write(input, to: format, quality: quality, output: output)
        case .video, .audio: try MediaConverter.write(input, to: format, quality: quality, output: output, control: control)
        case nil: throw ConversionError.unreadable
        }
        if control.isCancelled { throw ConversionError.cancelled }

        return try OutputNaming.place(
            output,
            as: input.deletingPathExtension().lastPathComponent,
            extension: format.fileExtension,
            in: folder ?? input.deletingLastPathComponent())
    }
}
