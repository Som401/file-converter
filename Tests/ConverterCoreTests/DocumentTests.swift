import AppKit
import PDFKit
import XCTest
@testable import ConverterCore

final class DocumentTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    /// A PDF whose pages say "A1", "A2" and so on.
    private func makePDF(_ name: String, letter: String, pages: Int) throws -> URL {
        let url = folder.appendingPathComponent(name)
        var box = CGRect(x: 0, y: 0, width: 300, height: 200)
        let context = try XCTUnwrap(CGContext(url as CFURL, mediaBox: &box, nil))
        for number in 1...pages {
            context.beginPDFPage(nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(
                string: "\(letter)\(number)", attributes: [.font: NSFont.systemFont(ofSize: 40)]))
            context.textPosition = CGPoint(x: 40, y: 80)
            CTLineDraw(line, context)
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }

    private func pages(_ url: URL) throws -> [String] {
        let document = try XCTUnwrap(PDFDocument(url: url))
        return (0..<document.pageCount).map {
            document.page(at: $0)?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
    }

    private func names(_ url: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.path).sorted()
    }

    func testMergeKeepsTheOrder() throws {
        let a = try makePDF("a.pdf", letter: "A", pages: 2), b = try makePDF("b.pdf", letter: "B", pages: 1)
        let merged = try Converter.merge([b, a])
        XCTAssertEqual(merged.lastPathComponent, "b merged.pdf")
        XCTAssertEqual(try pages(merged), ["B1", "A1", "A2"])
        XCTAssertEqual(try pages(a), ["A1", "A2"])
    }

    func testSplitIntoPagesAndRanges() throws {
        let input = try makePDF("a.pdf", letter: "A", pages: 10)
        let all = try Converter.split(input)
        XCTAssertEqual(try names(all).count, 10)
        XCTAssertEqual(try pages(all.appendingPathComponent("a page 03.pdf")), ["A3"])

        let some = try Converter.split(input, pages: "1-3, 5, 9-")
        XCTAssertEqual(some.lastPathComponent, "a split 2")
        XCTAssertEqual(try names(some), ["a page 05.pdf", "a pages 01-03.pdf", "a pages 09-10.pdf"])
        XCTAssertEqual(try pages(some.appendingPathComponent("a pages 01-03.pdf")), ["A1", "A2", "A3"])
    }

    func testBadPageRangesAreRefused() throws {
        for text in ["0", "4", "3-2", "x", "1-2-3", "-2"] {
            XCTAssertThrowsError(try PageRanges.parse(text, pageCount: 3), text)
        }
        XCTAssertEqual(try PageRanges.parse(" 2 ; 1-3,", pageCount: 3), [2...2, 1...3])
    }

    func testPDFToImagesAndText() throws {
        let long = try makePDF("long.pdf", letter: "A", pages: 2), short = try makePDF("short.pdf", letter: "B", pages: 1)
        let images = try Converter.convert(long, to: .png)
        XCTAssertEqual(try names(images), ["long page 1.png", "long page 2.png"])
        let image = try XCTUnwrap(NSImage(contentsOf: images.appendingPathComponent("long page 1.png")))
        XCTAssertEqual(image.representations.first?.pixelsWide, 833)
        XCTAssertEqual(try Converter.convert(short, to: .jpg).lastPathComponent, "short.jpg")
        XCTAssertTrue(try String(contentsOf: Converter.convert(long, to: .txt), encoding: .utf8).contains("A2"))
    }

    func testLockedPDF() throws {
        let locked = folder.appendingPathComponent("locked.pdf")
        let document = try XCTUnwrap(PDFDocument(url: makePDF("a.pdf", letter: "A", pages: 1)))
        XCTAssertTrue(document.write(to: locked, withOptions: [.userPasswordOption: "x", .ownerPasswordOption: "y"]))
        XCTAssertThrowsError(try Converter.split(locked)) {
            guard case ConversionError.locked = $0 else { return XCTFail("\($0)") }
        }
    }

    func testEveryOfficeConversion() throws {
        let word = folder.appendingPathComponent("letter.docx")
        let text = NSAttributedString(string: "Bonjour wheel")
        try text.data(from: NSRange(location: 0, length: text.length),
                      documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML]).write(to: word)
        let table = folder.appendingPathComponent("table.csv")
        try "Name,Total\nOrange,42\n".write(to: table, atomically: true, encoding: .utf8)

        for format in [OutputFormat.pdf, .odt, .rtf, .txt, .html] {
            let output = try Converter.convert(word, to: format)
            if format == .pdf { XCTAssertEqual(try pages(output), ["Bonjour wheel"]) }
            if format == .txt { XCTAssertTrue(try String(contentsOf: output, encoding: .utf8).contains("Bonjour wheel")) }
            if format == .odt { XCTAssertNoThrow(try Converter.convert(output, to: .docx)) }
        }
        XCTAssertTrue(try pages(Converter.convert(table, to: .pdf))[0].contains("Orange"))
        let sheet = try Converter.convert(table, to: .xlsx)
        XCTAssertNoThrow(try Converter.convert(sheet, to: .ods))
        XCTAssertEqual(try String(contentsOf: Converter.convert(sheet, to: .csv), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines), "Name,Total\nOrange,42")
    }

    func testReadsAccentsAndSemicolons() throws {
        for (name, encoding) in [("new", String.Encoding.utf8), ("old", .windowsCP1252)] {
            let table = folder.appendingPathComponent("\(name).csv")
            try "Prénom;Total\nZoé;42\n".write(to: table, atomically: true, encoding: encoding)
            let sheet = try Converter.convert(table, to: .xlsx)
            let csv = try String(contentsOf: Converter.convert(sheet, to: .csv), encoding: .utf8)
            XCTAssertEqual(csv.trimmingCharacters(in: .whitespacesAndNewlines), "Prénom,Total\nZoé,42", name)

            let note = folder.appendingPathComponent("\(name).txt")
            try "Déjà vu".write(to: note, atomically: true, encoding: encoding)
            XCTAssertEqual(try pages(Converter.convert(note, to: .pdf)), ["Déjà vu"], name)
        }
    }

    func testMergeIsOfferedOnlyForSeveralPDFs() {
        let a = URL(fileURLWithPath: "/tmp/a.pdf"), b = URL(fileURLWithPath: "/tmp/b.PDF")
        XCTAssertEqual(FileAction.options(for: [a]), [.convert(.jpg), .convert(.png), .convert(.txt), .split])
        XCTAssertEqual(FileAction.options(for: [a, b]).first, .merge)
        XCTAssertFalse(FileAction.options(for: [a, URL(fileURLWithPath: "/tmp/c.docx")]).contains(.merge))
    }
}
