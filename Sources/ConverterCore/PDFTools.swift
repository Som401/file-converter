import CoreGraphics
import Foundation
import ImageIO
import PDFKit

enum PDFTools {
    static func open(_ url: URL) throws -> PDFDocument {
        guard let document = PDFDocument(url: url), document.pageCount > 0 || document.isLocked else {
            throw ConversionError.unreadable
        }
        guard !document.isLocked else { throw ConversionError.locked }
        return document
    }

    static func merge(_ inputs: [URL], output: URL, control: ConversionControl) throws {
        let merged = PDFDocument()
        for (index, input) in inputs.enumerated() {
            if control.isCancelled { throw ConversionError.cancelled }
            let document = try open(input)
            for number in 0..<document.pageCount {
                guard let page = document.page(at: number)?.copy() as? PDFPage else { throw ConversionError.unreadable }
                merged.insert(page, at: merged.pageCount)
            }
            control.report(Double(index + 1) / Double(inputs.count))
        }
        guard merged.write(to: output) else { throw ConversionError.writeFailed }
    }

    /// Writes one PDF per range into a folder.
    static func split(
        _ input: URL, ranges: [ClosedRange<Int>], name: String, folder: URL, control: ConversionControl
    ) throws {
        let document = try open(input)
        for (index, range) in ranges.enumerated() {
            if control.isCancelled { throw ConversionError.cancelled }
            let part = PDFDocument()
            for number in range {
                guard let page = document.page(at: number - 1)?.copy() as? PDFPage else { throw ConversionError.unreadable }
                part.insert(page, at: part.pageCount)
            }
            let width = String(document.pageCount).count
            let label = range.count == 1
                ? "page \(padded(range.lowerBound, width))"
                : "pages \(padded(range.lowerBound, width))-\(padded(range.upperBound, width))"
            guard part.write(to: folder.appendingPathComponent("\(name) \(label).pdf")) else {
                throw ConversionError.writeFailed
            }
            control.report(Double(index + 1) / Double(ranges.count))
        }
    }

    static func writeText(_ input: URL, output: URL) throws {
        let text = try open(input).string ?? ""
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ConversionError.noText }
        try text.write(to: output, atomically: true, encoding: .utf8)
    }

    /// Draws one page at 200 dots per inch.
    static func writeImage(_ page: PDFPage, format: OutputFormat, quality: Double, output: URL) throws {
        let bounds = page.bounds(for: .cropBox)
        let isSideways = page.rotation % 180 != 0
        let size = isSideways ? CGSize(width: bounds.height, height: bounds.width) : bounds.size
        // Posters and plans can have huge pages; this keeps their images usable.
        let scale = min(200.0 / 72, 10_000 / max(size.width, size.height))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: max(1, Int(size.width * scale)), height: max(1, Int(size.height * scale)),
            bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw ConversionError.writeFailed }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        context.scaleBy(x: scale, y: scale)
        page.draw(with: .cropBox, to: context)
        guard let image = context.makeImage(), let destination = CGImageDestinationCreateWithURL(
            output as CFURL, format.type.identifier as CFString, 1, nil) else { throw ConversionError.writeFailed }
        CGImageDestinationAddImage(destination, image, [
            kCGImageDestinationLossyCompressionQuality: quality,
            kCGImagePropertyDPIWidth: 72 * scale, kCGImagePropertyDPIHeight: 72 * scale,
        ] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ConversionError.writeFailed }
    }

    static func padded(_ number: Int, _ width: Int) -> String {
        let text = String(number)
        return String(repeating: "0", count: max(0, width - text.count)) + text
    }
}

public enum PageRanges {
    /// Reads "1-3, 5, 8-". Empty text means every page on its own.
    public static func parse(_ text: String, pageCount: Int) throws -> [ClosedRange<Int>] {
        let parts = text.split(whereSeparator: { ",;".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if parts.isEmpty { return (0..<pageCount).map { $0 + 1...$0 + 1 } }
        return try parts.map { part in
            let ends = part.split(separator: "-", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard ends.count <= 2, let first = Int(ends[0]) else { throw ConversionError.badPages(part, pageCount) }
            let last = ends.count == 1 ? first : ends[1].isEmpty ? pageCount : Int(ends[1]) ?? 0
            guard first >= 1, last >= first, last <= pageCount else { throw ConversionError.badPages(part, pageCount) }
            return first...last
        }
    }
}
