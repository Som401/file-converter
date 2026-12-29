import Foundation

/// Converts Office and OpenDocument files with LibreOffice.
enum DocumentConverter {
    /// LibreOffice allows one running copy per settings folder.
    private static let turn = NSLock()

    static func write(_ input: URL, to format: OutputFormat, output: URL, control: ConversionControl) throws {
        // A settings folder of our own keeps this apart from the LibreOffice app, which may be open.
        let settings = try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("FileConverter/LibreOffice")
        try FileManager.default.createDirectory(at: settings, withIntermediateDirectories: true)
        let results = output.deletingLastPathComponent().appendingPathComponent("libreoffice")

        turn.lock()
        defer { turn.unlock() }
        try ExternalTool.libreOffice.run([
            "-env:UserInstallation=\(settings.absoluteString)", "--headless", "--norestore",
        ] + readingSettings(for: input) + [
            "--convert-to", filter(for: format), "--outdir", results.path, input.path,
        ], control: control)

        // It reports success even when it wrote nothing.
        guard let result = try? FileManager.default.contentsOfDirectory(at: results, includingPropertiesForKeys: nil)
            .first(where: { $0.pathExtension == format.fileExtension }) else { throw ConversionError.unreadable }
        try FileManager.default.moveItem(at: result, to: output)
    }

    /// Plain text files do not say how they are written, so look: the encoding, and
    /// for CSV also what separates the columns. Many European apps use a semicolon.
    private static func readingSettings(for input: URL) -> [String] {
        let ext = input.pathExtension.lowercased()
        guard ["csv", "txt"].contains(ext), let data = try? Data(contentsOf: input, options: .mappedIfSafe) else { return [] }
        let isUTF16 = data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])
        guard !isUTF16 else { return [] }
        let isUTF8 = String(data: data, encoding: .utf8) != nil
        if ext == "txt" { return ["--infilter=Text (encoded):\(isUTF8 ? "UTF8" : "MS_1252")"] }

        let firstLine = data.prefix { $0 != 10 && $0 != 13 }
        let separator = ([44, 59, 9] as [UInt8]).max { a, b in
            firstLine.filter { $0 == a }.count < firstLine.filter { $0 == b }.count
        } ?? 44
        // 76 is UTF-8 and 1 is Windows Western European.
        return ["--infilter=Text - txt - csv (StarCalc):\(separator),34,\(isUTF8 ? 76 : 1),1"]
    }

    private static func filter(for format: OutputFormat) -> String {
        switch format {
        case .txt: return "txt:Text (encoded):UTF8"
        case .docx: return "docx:MS Word 2007 XML"
        case .csv: return "csv:Text - txt - csv (StarCalc):44,34,76,1,,0,false,true"
        default: return format.fileExtension
        }
    }
}
