import Foundation

/// Converts video and audio with FFmpeg.
enum MediaConverter {
    struct Probe: Decodable {
        struct Stream: Decodable {
            let codec_type: String?
            let codec_name: String?
            let pix_fmt: String?
            let bits_per_raw_sample: String?
            let disposition: [String: Int]?
            var isCover: Bool { disposition?["attached_pic"] == 1 }
        }
        struct Format: Decodable { let duration: String? }
        let streams: [Stream]
        let format: Format?

        var video: Stream? { streams.first { $0.codec_type == "video" && !$0.isCover } }
        var audio: Stream? { streams.first { $0.codec_type == "audio" } }
        var hasCover: Bool { streams.contains { $0.isCover && ["mjpeg", "png"].contains($0.codec_name ?? "") } }
        var duration: Double { Double(format?.duration ?? "") ?? 0 }
    }

    static func probe(_ url: URL) throws -> Probe {
        var json = Data()
        do {
            try ExternalTool.ffprobe.run(
                ["-v", "error", "-show_streams", "-show_format", "-of", "json", url.path]
            ) { json.append($0) }
            return try JSONDecoder().decode(Probe.self, from: json)
        } catch let error as ConversionError {
            if case .missingTool = error { throw error }
            throw ConversionError.unreadable
        } catch {
            throw ConversionError.unreadable
        }
    }

    static func write(
        _ input: URL, to format: OutputFormat, quality: Double, output: URL, control: ConversionControl
    ) throws {
        let source = try probe(input)
        let settings = try arguments(for: source, to: format, quality: quality)
        var pending = ""
        try ExternalTool.ffmpeg.run(
            ["-nostdin", "-v", "error", "-nostats", "-progress", "pipe:1", "-i", input.path]
                + settings + ["-map_metadata", "0", output.path],
            control: control
        ) { data in
            // Lines such as "out_time_us=1234567", a few times a second.
            pending += String(decoding: data, as: UTF8.self)
            let lines = pending.components(separatedBy: "\n")
            pending = lines.last ?? ""
            for line in lines.dropLast() where line.hasPrefix("out_time_us=") {
                if let time = Double(line.dropFirst("out_time_us=".count)), source.duration > 0 {
                    control.report(time / 1_000_000 / source.duration)
                }
            }
        }
    }

    static func arguments(for source: Probe, to format: OutputFormat, quality: Double) throws -> [String] {
        switch format {
        case .mp4, .mov, .mkv, .webm, .gif:
            guard let video = source.video else { throw ConversionError.unreadable }
            if format == .gif {
                return ["-map", "0:v:0", "-vf",
                        "fps=15,scale='min(640,iw)':-1:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse"]
            }
            return ["-map", "0:v:0", "-map", "0:a:0?"]
                + videoSettings(video, format, quality) + soundSettings(source.audio, format)
        default:
            guard source.audio != nil else { throw ConversionError.noSound }
            return try audioSettings(source, format, quality)
        }
    }

    /// Copies the picture unchanged when the new container accepts it, which is
    /// quick and loses nothing. Otherwise it is encoded again.
    private static func videoSettings(
        _ video: Probe.Stream, _ format: OutputFormat, _ quality: Double
    ) -> [String] {
        let codec = video.codec_name ?? ""
        let pixels = video.pix_fmt ?? ""
        if format == .webm {
            if ["vp8", "vp9", "av1"].contains(codec) { return ["-c:v", "copy"] }
            return ["-c:v", "libvpx-vp9", "-crf", String(Int(45 - quality * 18)), "-b:v", "0",
                    "-row-mt", "1", "-cpu-used", "4", "-pix_fmt", "yuv420p"]
        }
        if codec == "h264", ["yuv420p", "yuvj420p"].contains(pixels) { return ["-c:v", "copy"] }
        if codec == "hevc", ["yuv420p", "yuvj420p", "yuv420p10le"].contains(pixels) {
            // This tag is what lets QuickTime play HEVC.
            return format == .mkv ? ["-c:v", "copy"] : ["-c:v", "copy", "-tag:v", "hvc1"]
        }
        return ["-c:v", "libx264", "-crf", String(Int(30 - quality * 14)), "-pix_fmt", "yuv420p",
                "-vf", "scale=trunc(iw/2)*2:trunc(ih/2)*2"]
    }

    private static func soundSettings(_ audio: Probe.Stream?, _ format: OutputFormat) -> [String] {
        let codec = audio?.codec_name ?? ""
        let fast = format == .mp4 || format == .mov ? ["-movflags", "+faststart"] : []
        if format == .webm {
            return ["opus", "vorbis"].contains(codec) ? ["-c:a", "copy"] : ["-c:a", "libopus", "-b:a", "160k"]
        }
        return (codec == "aac" ? ["-c:a", "copy"] : ["-c:a", "aac", "-b:a", "192k"]) + fast
    }

    private static func audioSettings(
        _ source: Probe, _ format: OutputFormat, _ quality: Double
    ) throws -> [String] {
        let isDeep = (Int(source.audio?.bits_per_raw_sample ?? "") ?? 16) > 16
        let bitrate = "\(Int(96 + quality * 160))k"
        var settings = ["-map", "0:a:0"]
        if source.hasCover, [.mp3, .m4a, .flac].contains(format) {
            settings += ["-map", "0:v:0", "-c:v", "copy", "-disposition:v", "attached_pic"]
        }
        switch format {
        case .mp3: settings += ["-c:a", "libmp3lame", "-q:a", String(Int(((1 - quality) * 8).rounded()))]
        case .m4a: settings += ["-c:a", "aac", "-b:a", bitrate]
        case .wav: settings += ["-c:a", isDeep ? "pcm_s24le" : "pcm_s16le"]
        case .aiff: settings += ["-c:a", isDeep ? "pcm_s24be" : "pcm_s16be"]
        case .flac: settings += ["-c:a", "flac"]
        case .ogg: settings += ["-c:a", "libvorbis", "-q:a", String(Int((quality * 8).rounded()))]
        case .opus: settings += ["-c:a", "libopus", "-b:a", bitrate]
        default: throw ConversionError.writeFailed
        }
        return settings
    }
}
