import Foundation

/// Converts any supported file with the right engine. Originals are never changed,
/// and a new file never replaces an existing one.
public enum Converter {
    /// Converts one file and returns the new one, or a folder of images for a PDF
    /// with several pages.
    /// - Parameters:
    ///   - quality: 0 to 1, for formats that trade size for quality.
    ///   - folder: where to save; next to the original when nil.
    public static func convert(
        _ input: URL, to format: OutputFormat, quality: Double = 0.85, folder: URL? = nil,
        control: ConversionControl = ConversionControl()
    ) throws -> URL {
        guard let kind = FileKind(input), kind.formats.contains(format) else { throw ConversionError.unreadable }
        try checkAccess(input)
        let name = input.deletingPathExtension().lastPathComponent
        let folder = folder ?? input.deletingLastPathComponent()

        if kind == .pdf, format != .txt {
            let document = try PDFTools.open(input)
            if document.pageCount > 1 {
                return try produce("\(name) pages", nil, in: folder, control) { output in
                    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: false)
                    let width = String(document.pageCount).count
                    for index in 0..<document.pageCount {
                        if control.isCancelled { throw ConversionError.cancelled }
                        guard let page = document.page(at: index) else { throw ConversionError.unreadable }
                        let file = "\(name) page \(PDFTools.padded(index + 1, width)).\(format.fileExtension)"
                        try autoreleasepool {
                            try PDFTools.writeImage(
                                page, format: format, quality: quality, output: output.appendingPathComponent(file))
                        }
                        control.report(Double(index + 1) / Double(document.pageCount))
                    }
                }
            }
        }

        return try produce(name, format.fileExtension, in: folder, control) { output in
            switch kind {
            case .image:
                try ImageConverter.write(input, to: format, quality: quality, output: output)
            case .video, .audio:
                try MediaConverter.write(input, to: format, quality: quality, output: output, control: control)
            case .document, .slides, .sheet:
                try DocumentConverter.write(input, to: format, output: output, control: control)
            case .pdf where format == .txt:
                try PDFTools.writeText(input, output: output)
            case .pdf:
                guard let page = try PDFTools.open(input).page(at: 0) else { throw ConversionError.unreadable }
                try PDFTools.writeImage(page, format: format, quality: quality, output: output)
            }
        }
    }

    /// Joins PDFs in the given order into one, saved next to the first.
    public static func merge(_ inputs: [URL], control: ConversionControl = ConversionControl()) throws -> URL {
        guard let first = inputs.first else { throw ConversionError.unreadable }
        try inputs.forEach(checkAccess)
        let name = first.deletingPathExtension().lastPathComponent + " merged"
        return try produce(name, "pdf", in: first.deletingLastPathComponent(), control) {
            try PDFTools.merge(inputs, output: $0, control: control)
        }
    }

    /// Splits a PDF and returns the folder with its parts.
    /// - Parameter pages: such as "1-3, 5", one PDF for each part; every page on its own when empty.
    public static func split(
        _ input: URL, pages: String = "", control: ConversionControl = ConversionControl()
    ) throws -> URL {
        try checkAccess(input)
        let ranges = try PageRanges.parse(pages, pageCount: PDFTools.open(input).pageCount)
        let name = input.deletingPathExtension().lastPathComponent
        return try produce("\(name) split", nil, in: input.deletingLastPathComponent(), control) { output in
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: false)
            try PDFTools.split(input, ranges: ranges, name: name, folder: output, control: control)
        }
    }

    /// Tells a file that macOS protects apart from a damaged one.
    private static func checkAccess(_ input: URL) throws {
        do {
            try FileHandle(forReadingFrom: input).close()
        } catch CocoaError.fileReadNoPermission {
            throw ConversionError.noAccess
        } catch {}
    }

    /// Runs the work in a temporary folder, so that a failed or cancelled
    /// conversion leaves nothing behind, then moves the result into place.
    private static func produce(
        _ name: String, _ ext: String?, in folder: URL, _ control: ConversionControl, work: (URL) throws -> Void
    ) throws -> URL {
        let workFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent("FileConverter-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workFolder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workFolder) }
        let output = workFolder.appendingPathComponent(ext.map { "output.\($0)" } ?? "output")
        try work(output)
        if control.isCancelled { throw ConversionError.cancelled }
        return try OutputNaming.place(output, as: name, extension: ext, in: folder)
    }
}
