import XCTest
@testable import ConverterCore

final class MediaConverterTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    /// Makes a short clip with a moving picture, a tone, or both.
    private func make(_ name: String, picture: Bool, sound: Bool, seconds: Int = 1, size: String = "161x121",
                      _ settings: [String] = []) throws -> URL {
        let url = folder.appendingPathComponent(name)
        var arguments = ["-v", "error"]
        if picture { arguments += ["-f", "lavfi", "-i", "testsrc=s=\(size):r=20:d=\(seconds)"] }
        if sound { arguments += ["-f", "lavfi", "-i", "sine=d=\(seconds)"] }
        try ExternalTool.ffmpeg.run(arguments + settings + ["-metadata", "title=Hello", url.path])
        return url
    }

    private func check(_ input: URL, _ format: OutputFormat, codecs: [String], file: StaticString = #filePath, line: UInt = #line) throws {
        let label = "\(input.lastPathComponent) to \(format)"
        let result = try MediaConverter.probe(Converter.convert(input, to: format))
        XCTAssertEqual(result.duration, 1, accuracy: 0.25, label, file: file, line: line)
        let found = [result.video?.codec_name, result.audio?.codec_name].compactMap { $0 }
        XCTAssertEqual(found, codecs, label, file: file, line: line)
    }

    func testEveryVideoConversion() throws {
        let expected: [OutputFormat: [String]] = [
            .mp4: ["h264", "aac"], .mov: ["h264", "aac"], .mkv: ["h264", "aac"],
            .webm: ["vp9", "opus"], .gif: ["gif"], .mp3: ["mp3"],
        ]
        let inputs = try [
            make("a.mp4", picture: true, sound: true, size: "160x120", ["-pix_fmt", "yuv420p"]),
            make("b.webm", picture: true, sound: true, ["-c:v", "libvpx-vp9", "-c:a", "libopus"]),
            make("c.avi", picture: true, sound: true, ["-c:v", "mpeg4", "-c:a", "libmp3lame"]),
            make("d.wmv", picture: true, sound: true),
            make("e.mkv", picture: true, sound: true, ["-c:v", "ffv1", "-c:a", "flac"]),
        ]
        for input in inputs {
            for format in FileKind.video.formats { try check(input, format, codecs: expected[format]!) }
        }
    }

    func testEveryAudioConversion() throws {
        let expected: [OutputFormat: String] = [
            .mp3: "mp3", .m4a: "aac", .wav: "pcm_s16le", .flac: "flac",
            .ogg: "vorbis", .opus: "opus", .aiff: "pcm_s16be",
        ]
        for name in ["a.wav", "b.mp3", "c.flac", "d.m4a", "e.opus", "f.aiff", "g.wma"] {
            let input = try make(name, picture: false, sound: true)
            for format in FileKind.audio.formats { try check(input, format, codecs: [expected[format]!]) }
        }
    }

    func testVideoWithoutSound() throws {
        let input = try make("silent.mp4", picture: true, sound: false, size: "160x120", ["-pix_fmt", "yuv420p"])
        try check(input, .webm, codecs: ["vp9"])
        XCTAssertThrowsError(try Converter.convert(input, to: .mp3)) {
            guard case ConversionError.noSound = $0 else { return XCTFail("\($0)") }
        }
    }

    func testReportsProgressAndCancels() throws {
        let input = try make("long.avi", picture: true, sound: false, seconds: 60, size: "1280x720", ["-c:v", "mpeg4"])
        let started = expectation(description: "progress")
        started.assertForOverFulfill = false
        let control = ConversionControl { if $0 > 0 { started.fulfill() } }
        let ended = expectation(description: "cancelled")
        DispatchQueue.global().async {
            do { _ = try Converter.convert(input, to: .webm, control: control) } catch ConversionError.cancelled { ended.fulfill() } catch {}
        }
        wait(for: [started], timeout: 30)
        control.cancel()
        wait(for: [ended], timeout: 5)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["long.avi"])
    }

    func testRejectsDamagedFiles() throws {
        let fake = folder.appendingPathComponent("fake.mp4")
        try Data("not a video".utf8).write(to: fake)
        XCTAssertThrowsError(try Converter.convert(fake, to: .mov)) {
            guard case ConversionError.unreadable = $0 else { return XCTFail("\($0)") }
        }
    }

    func testOptionsForMixedFiles() {
        func options(_ names: String...) -> [OutputFormat] {
            FileAction.options(for: names.map { URL(fileURLWithPath: "/tmp/\($0)") }).map {
                guard case .convert(let format) = $0 else { fatalError("\($0)") }
                return format
            }
        }
        XCTAssertEqual(options("a.mp4"), [.mov, .webm, .mkv, .gif, .mp3])
        XCTAssertEqual(options("a.MP3"), [.m4a, .wav, .flac, .ogg, .opus, .aiff])
        XCTAssertEqual(options("a.mp4", "b.wav"), [.mp3])
        XCTAssertEqual(options("a.mp4", "b.jpg"), [])
    }
}
