#if Command && canImport(AVFoundation)
    import AVFoundation
    import File_System
    import Command
    import Film_Command
    import Foundation
    import Motion
    import Motion_AVFoundation
    import Motion_Reel
    import Path
    import Picture
    import Signal
    import Testing

    extension `Command Tests` {
        @Test(.timeLimit(.minutes(1))) func `a movie through a warm cache shows the frames a run without one shows`() async throws {
            let directory = Self.directory()
            let cache = directory + "/cache"
            let plain = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory + "/plain"), uncached: true))
            let again = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory + "/again"), uncached: true))
            let cold = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory + "/cold"), cache: try Self.path(cache)))
            let warm = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory + "/warm"), cache: try Self.path(cache)))
            #expect(try Self.contents(again) != Self.contents(plain))
            #expect(try await Self.decoded(again[0]) == Self.decoded(plain[0]))
            #expect(try await Self.decoded(cold[0]) == Self.decoded(plain[0]))
            #expect(try await Self.decoded(warm[0]) == Self.decoded(plain[0]))
        }

        @Test(.timeLimit(.minutes(1))) func `a movie keeps its frames in the cache, and a window is a movie of those frames alone`() async throws {
            let directory = Self.directory()
            let cache = directory + "/cache"
            _ = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory + "/cold"), cache: try Self.path(cache)))
            #expect(try !FileManager.default.subpathsOfDirectory(atPath: cache).isEmpty)
            let window = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory + "/window"), parts: ["opening"], at: [1, 2], uncached: true))
            #expect(try await Self.decoded(window[0]).count == 2)
            let whole = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory + "/whole"), parts: ["opening"], uncached: true))
            #expect(try await Self.decoded(whole[0]).count == 4)
        }

        @Test(.timeLimit(.minutes(1))) func `compare through a warm cache writes the sheets compare writes without one`() async throws {
            let directory = Self.directory()
            let cache = try Self.path(directory + "/cache")
            _ = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory), uncached: true))
            let tenth = try Rational(numerator: 1, denominator: 10)
            func compare(_ name: Swift.String, cache: Path? = nil) async throws -> [Swift.String] {
                let request = Request(
                    .compare,
                    output: try Self.path(directory + "/" + name),
                    reference: try Self.path(directory + "/reel.mp4"),
                    step: tenth,
                    pairs: 2,
                    width: 10,
                    cache: cache
                )
                return try await Film.Command.run(Self.film, request)
            }
            let plain = try await compare("plain")
            let cold = try await compare("cold", cache: cache)
            let warm = try await compare("warm", cache: cache)
            #expect(!plain.isEmpty)
            #expect(try Self.contents(cold) == Self.contents(plain))
            #expect(try Self.contents(warm) == Self.contents(plain))
        }

        static func decoded(_ file: Swift.String) async throws -> [Raster<Pixel.BGRA>] {
            let box = Frames()
            _ = try await Motion.Encoding.read(URL(filePath: file).file) { _, raster in box.append(raster) }
            return box.frames
        }

        final class Frames {
            var frames: [Raster<Pixel.BGRA>] = []
            func append(_ raster: Raster<Pixel.BGRA>) { frames.append(raster) }
        }

        @Test(.timeLimit(.minutes(1))) func `a movie of one frame in every three is as long as the movie of every frame`() async throws {
            let directory = Self.directory()
            #expect(try Request.parse(["movie", "out", "--every", "3"]).every == 3)
            #expect(try Request.parse(["movie", "out"]).every == 1)
            #expect(throws: Command.Error.self) { try Request.parse(["movie", "out", "--every", "0"]) }
            let whole = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory + "/whole"), uncached: true))
            let held = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory + "/held"), uncached: true, every: 3))
            let full = try await Motion.Encoding.Inspection(of: URL(filePath: whole[0]).file)
            let draft = try await Motion.Encoding.Inspection(of: URL(filePath: held[0]).file)
            #expect(draft.duration == full.duration)
            #expect(draft.width == full.width && draft.height == full.height)
        }

        @Test(.timeLimit(.minutes(1))) func `movie writes every chosen frame as a movie at the reel's size and rate, replacing one there`() async throws {
            let directory = Self.directory()
            let request = Request(.movie, output: try Self.path(directory), parts: ["opening", "ending"], uncached: true)
            #expect(try await Film.Command.run(Self.film, request) == [directory + "/opening+ending.mp4"])
            #expect(try await Film.Command.run(Self.film, request) == [directory + "/opening+ending.mp4"])
            let movie = try await Motion.Encoding.Inspection(of: URL(filePath: directory + "/opening+ending.mp4").file)
            #expect(movie.frames == 7)
            #expect(movie.width == 32)
            #expect(movie.height == 32)
        }

        static func sound(in directory: Swift.String) throws -> Swift.String {
            let file = directory + "/sound.m4a"
            let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48_000))
            buffer.frameLength = 48_000
            let settings: [Swift.String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2]
            let written = try AVAudioFile(forWriting: URL(filePath: file), settings: settings)
            try written.write(from: buffer)
            written.close()
            return file
        }

        @Test func `a sound and its level and fades are read for movie, and refused for any other action`() throws {
            let request = try Request.parse(["movie", "out", "--sound", "s.m4a", "--offset", "2", "--gain", "0.32", "--fade-in", "1", "--fade-out", "3"])
            #expect(request == Request(.movie, output: "out", sound: "s.m4a", offset: 2, gain: 0.32, rise: 1, fall: 3))
            #expect(try Request.parse(["movie", "out"]).sound == nil)
            #expect(throws: Command.Error.self) { try Request.parse(["sheet", "out", "--sound", "s.m4a"]) }
            #expect(throws: Command.Error.self) { try Request.parse(["movie", "out", "--sound", "s.m4a", "--gain", "-1"]) }
            #expect(Request.help.contains("--sound"))
        }

        @Test(.timeLimit(.minutes(1))) func `movie with a sound writes the movie with the sound under it in the same run, replacing one there`() async throws {
            let directory = Self.directory()
            try File.Directory(File.Path(validating: directory)).create.recursive()
            let request = Request(.movie, output: try Self.path(directory), uncached: true, sound: try Self.path(try Self.sound(in: directory)), gain: 0.32, fall: .half)
            #expect(try await Film.Command.run(Self.film, request) == [directory + "/reel.mp4"])
            #expect(try await Film.Command.run(Self.film, request) == [directory + "/reel.mp4"])
            let movie = try await Motion.Encoding.Inspection(of: URL(filePath: directory + "/reel.mp4").file)
            #expect(movie.frames == 7 && movie.width == 32 && movie.height == 32 && movie.sounds == 1)
            #expect(try FileManager.default.contentsOfDirectory(atPath: directory).sorted() == ["reel.mp4", "sound.m4a"])
        }

        @Test(.timeLimit(.minutes(1))) func `compare sets a movie beside the reel drawn directly, every step, pairs to a sheet`() async throws {
            let directory = Self.directory()
            _ = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory), uncached: true))
            let tenth = try Rational(numerator: 1, denominator: 10)
            let request = Request(.compare, output: try Self.path(directory + "/compare"), reference: try Self.path(directory + "/reel.mp4"), step: tenth, pairs: 1, width: 10, uncached: true)
            let written = try await Film.Command.run(Self.film, request)
            #expect(written == (0..<3).map { directory + "/compare/pairs-0000\($0).png" })
            #expect(throws: Command.Error.self) { try Request.parse(["compare", "out"]) }
            #expect(try Request.parse(["compare", "out", "--reference", "a.mp4", "--step", "0.25"]).step == Rational(numerator: 1, denominator: 4))
        }

        @Test(.timeLimit(.minutes(1))) func `a draft movie is the reel at a scale`() async throws {
            let directory = Self.directory()
            let movie = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory), uncached: true, scale: 0.5))
            let inspection = try await Motion.Encoding.Inspection(of: URL(filePath: movie[0]).file)
            #expect(inspection.width == 16 && inspection.height == 16)
        }
    }
#endif
