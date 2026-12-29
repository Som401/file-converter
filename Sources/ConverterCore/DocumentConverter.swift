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
            "--convert-to", filter(for: format), "--outdir", results.path, input.path,
        ], control: control)

        // It reports success even when it wrote nothing.
        guard let result = try? FileManager.default.contentsOfDirectory(at: results, includingPropertiesForKeys: nil)
            .first(where: { $0.pathExtension == format.fileExtension }) else { throw ConversionError.unreadable }
        try FileManager.default.moveItem(at: result, to: output)
    }

    private static func filter(for format: OutputFormat) -> String {
        switch format {
        case .txt: return "txt:Text (encoded):UTF8"
        case .docx: return "docx:MS Word 2007 XML"
        case .csv: return "csv:Text - txt - csv (StarCalc):44,34,76,1"
        default: return format.fileExtension
        }
    }
}
