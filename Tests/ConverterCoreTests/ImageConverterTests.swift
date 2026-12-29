import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import ConverterCore

final class ImageConverterTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    /// A 60x40 image: red, or fully transparent.
    private func makeImage(_ name: String, type: UTType, clear: Bool = false, orientation: Int = 1) throws -> URL {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 60, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        if !clear {
            context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 60, height: 40))
        }
        let url = folder.appendingPathComponent(name)
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(
            url as CFURL, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()),
                                   [kCGImagePropertyOrientation: orientation] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return url
    }

    private func open(_ url: URL) throws -> (type: String, image: CGImage) {
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        return (try XCTUnwrap(CGImageSourceGetType(source)) as String,
                try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil)))
    }

    private func firstPixel(_ image: CGImage) -> [UInt8] {
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return pixel
    }

    func testEveryInputConvertsToEveryFormat() throws {
        let inputs: [(String, UTType)] = [
            ("a.jpg", .jpeg), ("b.png", .png), ("c.heic", .heic),
            ("d.tiff", .tiff), ("e.gif", .gif), ("f.bmp", .bmp),
        ]
        for (name, type) in inputs {
            let input = try makeImage(name, type: type)
            let original = try Data(contentsOf: input)
            for format in FileKind.image.formats {
                let output = try Converter.convert(input, to: format)
                if format == .pdf {
                    let document = try XCTUnwrap(CGPDFDocument(output as CFURL), "\(name) to pdf")
                    XCTAssertEqual(document.numberOfPages, 1)
                } else {
                    let result = try open(output)
                    XCTAssertEqual(result.type, format.type.identifier, "\(name) to \(format)")
                    XCTAssertEqual([result.image.width, result.image.height], [60, 40], "\(name) to \(format)")
                    let pixel = firstPixel(result.image)
                    XCTAssertGreaterThan(pixel[0], 200, "\(name) to \(format)")
                    XCTAssertLessThan(pixel[1], 60, "\(name) to \(format)")
                }
            }
            XCTAssertEqual(try Data(contentsOf: input), original, "\(name) was modified")
        }
    }

    func testReadsWebP() throws {
        let webp = try Converter.convert(makeImage("a.png", type: .png), to: .webp)
        XCTAssertTrue(ImageConverter.canRead(webp))
        XCTAssertEqual(try open(Converter.convert(webp, to: .jpg)).image.width, 60)
    }

    func testSidewaysPhotoComesOutUpright() throws {
        let input = try makeImage("phone.jpg", type: .jpeg, orientation: 6)
        for format in FileKind.image.formats where format != .pdf {
            let image = try open(Converter.convert(input, to: format)).image
            XCTAssertEqual([image.width, image.height], [40, 60], "\(format)")
        }
    }

    func testTransparencyBecomesWhiteInJPG() throws {
        let input = try makeImage("logo.png", type: .png, clear: true)
        let pixel = try firstPixel(open(Converter.convert(input, to: .jpg)).image)
        XCTAssertGreaterThan(pixel[0], 250)
        XCTAssertGreaterThan(pixel[2], 250)
    }

    func testNeverOverwrites() throws {
        let input = try makeImage("photo.png", type: .png)
        let names = try (1...3).map { _ in try Converter.convert(input, to: .jpg).lastPathComponent }
        XCTAssertEqual(names, ["photo.jpg", "photo 2.jpg", "photo 3.jpg"])
        XCTAssertEqual(try Converter.convert(input, to: .png).lastPathComponent, "photo 2.png")
    }

    func testRejectsFilesThatAreNotImages() throws {
        let fake = folder.appendingPathComponent("fake.png")
        try Data("not an image".utf8).write(to: fake)
        XCTAssertThrowsError(try Converter.convert(fake, to: .jpg))
        XCTAssertFalse(ImageConverter.canRead(URL(fileURLWithPath: "/tmp/notes.xyz")))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("fake.jpg").path))
    }

    func testOptionsLeaveOutTheFormatTheFileAlreadyHas() {
        let jpg = URL(fileURLWithPath: "/tmp/a.jpeg"), png = URL(fileURLWithPath: "/tmp/b.png")
        XCTAssertFalse(FileAction.options(for: [jpg]).contains(.convert(.jpg)))
        XCTAssertTrue(FileAction.options(for: [jpg, png]).contains(.convert(.jpg)))
        XCTAssertTrue(FileAction.options(for: [URL(fileURLWithPath: "/tmp/c.xyz")]).isEmpty)
    }

    func testFileWithoutPermission() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).png")
        try Data("x".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        XCTAssertThrowsError(try Converter.convert(file, to: .jpg)) {
            guard case ConversionError.noAccess = $0 else { return XCTFail("\($0)") }
        }
    }
}
