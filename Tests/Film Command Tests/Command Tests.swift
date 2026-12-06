#if Command && canImport(AVFoundation)
    import AVFoundation
    import Command
    import File_System
    import Path
    import Motion
    import Film_Command
    import Motion_AVFoundation
    import Foundation
    import Motion_Reel
    import Picture
    #if canImport(Metal)
        import Picture_Metal
    #endif
    import Signal
    import Testing

    @Suite(.scratch) struct `Command Tests` {
        typealias Request = Film.Command.Request
        typealias Reel = Motion.Reel<Swift.String>

        typealias Cut = Film.Cut<Swift.String>

        /// A part or layer over frames `frames` of the reel at thirty, drawing each frame with `picture`.
        static func laid(_ key: Swift.String, _ frames: Range<Int>, _ picture: @escaping @Sendable (Reel.Frame) -> Picture::Picture) -> Timeline.Layer<Cut.Drawing> {
            Timeline.Layer(Cut.Drawing(key) { picture }, over: Rate.thirty.start(of: Integer(frames.lowerBound))..<Rate.thirty.start(of: Integer(frames.upperBound)))
        }

        /// A dot laid over the first two frames of the reel.
        static let dot = laid("dot", 0..<2) { _ in [square(10)] }

        static let opening = laid("opening", 0..<4) { frame in [square(Double(Int(bitPattern: frame.position)))] }

        static let ending = laid("ending", 4..<7) { _ in .empty }

        /// A cut of these parts, with these layers and proofs, at the size of the smallest movie whose draft at half
        /// size `Motion.Encoding` still writes.
        static func cut(_ parts: [Timeline.Layer<Cut.Drawing>] = [opening, ending], layers: [Timeline.Layer<Cut.Drawing>] = [dot], proofs: Cut.Proofs = Cut.Proofs()) -> Cut {
            Cut(Motion.Format(width: 32, height: 32, rate: .thirty), over: .white, parts: Timeline.Stack(parts), layers: Timeline.Stack(layers), proofs: proofs)
        }

        static let film = cut()

        /// The film as a reel.
        static var reel: Reel { film.reel }

        /// A black square four pixels on a side, one row down and `x` across.
        static func square(_ x: Double) -> Picture.Element {
            let corners: [Picture.Plane.Point<2>] = [.init([x, 1]), .init([x + 4, 1]), .init([x + 4, 5]), .init([x, 5])]
            let sides = zip(corners, corners.dropFirst() + corners.prefix(1)).map { start, end in
                Picture.Plane.Path.Segment.line(.init(start: start, end: end))
            }
            let path = Picture.Plane.Path(subpaths: [.init(start: corners[0], segments: sides, isClosed: true)])
            return .shape(Picture.Shape(path, fill: .init(.solid(.black))))
        }

        /// A directory of its own in the case's scratch directory, not made yet.
        static func directory() -> Swift.String {
            Scratch.path()
        }

        static func path(_ text: Swift.String) throws -> Path {
            try Path(validating: text)
        }

        /// Every file a run wrote, read back in the order written.
        static func contents(_ files: [Swift.String]) throws -> [[Byte]] {
            try files.map { try File(File.Path(validating: $0)).read.bytes() }
        }

        @Test func `a cache directory and a scale are read from the command line`() throws {
            let request = try Request.parse(["frames", "out", "--cache", "/tmp/kept", "--scale", "0.5"])
            #expect(request.cache == "/tmp/kept" && request.scale == 0.5)
            #expect(try Request.parse(["frames", "out"]).cache == nil)
            #expect(try Request.parse(["frames", "out"]).uncached == false)
            #expect(try Request.parse(["frames", "out", "--no-cache"]).uncached)
            #expect(try Request.parse(["frames", "out"]).scale == 1)
            #expect(throws: Command.Error.self) { try Request.parse(["frames", "out", "--scale", "0"]) }
            #expect(throws: Command.Error.self) { try Request.parse(["frames", "out", "--scale", "half"]) }
        }

        @Test(.timeLimit(.minutes(1))) func `a run through a warm cache writes the bytes a run without one writes`() async throws {
            let directory = Self.directory()
            let cache = directory + "/cache"
            let proof = Reel.Proof(sheets: [Reel.Sheet("start", frames: [0, 1, 2], columns: 2)], stills: [3], pictures: ["square": [Self.square(3)]])
            let film = Self.cut(proofs: Cut.Proofs(parts: ["opening": proof]))
            for action in [Film.Command.Action.sheet, .frames] {
                let plain = try await Film.Command.run(film, Request(action, output: try Self.path(directory + "/plain-\(action)"), uncached: true))
                let cold = try await Film.Command.run(film, Request(action, output: try Self.path(directory + "/cold-\(action)"), cache: try Self.path(cache)))
                let warm = try await Film.Command.run(film, Request(action, output: try Self.path(directory + "/warm-\(action)"), cache: try Self.path(cache)))
                #expect(try Self.contents(cold) == Self.contents(plain))
                #expect(try Self.contents(warm) == Self.contents(plain))
            }
            let plain = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory + "/plain"), uncached: true))
            let again = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory + "/again"), uncached: true))
            let cold = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory + "/cold"), cache: try Self.path(cache)))
            let warm = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory + "/warm"), cache: try Self.path(cache)))
            // AVFoundation's writer does not write the same bytes twice for the same frames, so a movie is held
            // to its frames: two uncached runs differ in bytes as a warm run does.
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

        /// Whether the GPU draws here: a hosted runner's virtual GPU compiles none of picture's kernels.
        static var drawsOnTheGPU: Bool {
            #if canImport(Metal)
                Picture::Picture.Drawing.metal() != nil
            #else
                false
            #endif
        }

        @Test(.enabled(if: `Command Tests`.drawsOnTheGPU, "the GPU draws"), .timeLimit(.minutes(1)))
        func `a run on the GPU keeps its frames apart from the CPU's in one cache, and a warm one writes what a cold one wrote`() async throws {
            let directory = Self.directory()
            let cache = directory + "/cache"
            func entries() throws -> Int {
                try FileManager.default.subpathsOfDirectory(atPath: cache).count
            }
            let film = Self.film
            _ = try await Film.Command.run(film, Request(.frames, output: try Self.path(directory + "/cpu"), cache: try Self.path(cache)))
            let kept = try entries()
            let cold = try await Film.Command.run(film, Request(.frames, output: try Self.path(directory + "/cold"), cache: try Self.path(cache), gpu: true))
            #expect(try entries() > kept)
            let warm = try await Film.Command.run(film, Request(.frames, output: try Self.path(directory + "/warm"), cache: try Self.path(cache), gpu: true))
            #expect(!cold.isEmpty)
            #expect(try Self.contents(warm) == Self.contents(cold))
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

        /// Every frame of a movie, decoded.
        static func decoded(_ file: Swift.String) async throws -> [Raster<Pixel.BGRA>] {
            let box = Frames()
            _ = try await Motion.Encoding.read(URL(filePath: file).file) { _, raster in box.append(raster) }
            return box.frames
        }

        final class Frames {
            var frames: [Raster<Pixel.BGRA>] = []
            func append(_ raster: Raster<Pixel.BGRA>) { frames.append(raster) }
        }

        @Test func `a changed reel through a warm cache writes what it draws, never what was kept`() async throws {
            let directory = Self.directory()
            let cache = directory + "/cache"
            _ = try await Film.Command.run(Self.film, Request(.frames, output: try Self.path(directory + "/first"), cache: try Self.path(cache)))
            let changed = Self.cut([Self.laid("opening", 0..<4) { frame in [Self.square(Double(Int(bitPattern: frame.position)) + 0.5)] }])
            let plain = try await Film.Command.run(changed, Request(.frames, output: try Self.path(directory + "/plain"), uncached: true))
            let warm = try await Film.Command.run(changed, Request(.frames, output: try Self.path(directory + "/warm"), cache: try Self.path(cache)))
            #expect(try Self.contents(warm) == Self.contents(plain))
            let first = try Self.contents((0..<4).map { directory + "/first/0000\($0).png" })
            #expect(try first != Self.contents(plain))
        }

        @Test func `a draft is the reel at a scale, kept apart from its full size in one cache`() async throws {
            let directory = Self.directory()
            let cache = directory + "/cache"
            _ = try await Film.Command.run(Self.film, Request(.frames, output: try Self.path(directory + "/full"), cache: try Self.path(cache)))
            let plain = try await Film.Command.run(Self.film, Request(.frames, output: try Self.path(directory + "/plain"), uncached: true, scale: 0.5))
            let warm = try await Film.Command.run(Self.film, Request(.frames, output: try Self.path(directory + "/warm"), cache: try Self.path(cache), scale: 0.5))
            #expect(try Self.contents(warm) == Self.contents(plain))
            let movie = try await Film.Command.run(Self.film, Request(.movie, output: try Self.path(directory), uncached: true, scale: 0.5))
            let inspection = try await Motion.Encoding.Inspection(of: URL(filePath: movie[0]).file)
            #expect(inspection.width == 16 && inspection.height == 16)
        }

        @Test func `a held draft draws each part's first frame and one in every so many after it`() {
            let held = Self.reel.held(every: 3)
            #expect(held.positions == [0, 3, 4])
            #expect(held.places == [0, 0, 0, 1, 2, 2, 2])
            let ending = Self.reel.held(every: 2, of: ["ending"])
            #expect(ending.positions == [4, 6])
            #expect(ending.places == [0, 0, 1])
            let every = Self.reel.held(every: 1)
            #expect(every.positions == Self.reel.positions())
            #expect(every.places == Array(0..<7))
            #expect(Self.reel.held(every: 0).places == every.places)
        }

        @Test func `a movie of one frame in every three is as long as the movie of every frame`() async throws {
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

        @Test func `an action and a directory are all a request needs`() throws {
            #expect(try Request.parse(["frames", "out"]) == Request(.frames, output: "out"))
            #expect(try Request.parse(["movie", "/a/b"]) == Request(.movie, output: "/a/b"))
            #expect(try Request.parse(["sheet", "out"]).columns == 5)
        }

        @Test func `parts are given one by one or joined by commas, in order, and frames with commas`() throws {
            let arguments = ["sheet", "out", "--part", "ending,opening", "--part", "middle", "--at", "0,3,12", "--stills", "7", "--columns", "4"]
            let request = try Request.parse(arguments)
            #expect(request == Request(.sheet, output: "out", parts: ["ending", "opening", "middle"], at: [0, 3, 12], stills: [7], columns: 4))
        }

        @Test func `a run of frames is written with a hyphen, beside single frames`() throws {
            #expect(try Request.parse(["movie", "out", "--at", "4,10-13"]).at == [4, 10, 11, 12, 13])
            #expect(try Request.parse(["movie", "out", "--at", "7-7"]).at == [7])
            #expect(throws: Command.Error.self) { try Request.parse(["movie", "out", "--at", "13-10"]) }
            #expect(throws: Command.Error.self) { try Request.parse(["movie", "out", "--at", "1-2-3"]) }
            #expect(throws: Command.Error.self) { try Request.parse(["movie", "out", "--at", "-3"]) }
        }

        @Test func `an unknown action, a frame that is no number, no columns and a missing directory are refused`() {
            #expect(throws: Command.Error.self) { try Request.parse(["print", "out"]) }
            #expect(throws: Command.Error.self) { try Request.parse(["sheet", "out", "--at", "1,x"]) }
            #expect(throws: Command.Error.self) { try Request.parse(["sheet", "out", "--columns", "0"]) }
            #expect(throws: Command.Error.self) { try Request.parse(["sheet"]) }
            #expect(throws: Command.Error.helpRequested) { try Request.parse(["--help"]) }
            #expect(Request.help.contains("--part"))
        }

        @Test func `a part no reel has is refused before anything is written`() async throws {
            let directory = Self.directory()
            await #expect {
                try await Film.Command.run(Self.film, Request(.sheet, output: try Self.path(directory), parts: ["middle"], uncached: true))
            } throws: { error in
                guard let error = error as? Film.Command.Error, case .part(let name) = error else { return false }
                return name == "middle"
            }
            #expect(throws: File.System.Read.Full.Error.self) { try File(File.Path(validating: directory)).read.bytes() }
        }

        @Test func `sheet writes each part's proof, or one sheet of the chosen frames, as the reel prints them`() async throws {
            let directory = Self.directory()
            let proof = Reel.Proof(sheets: [Reel.Sheet("start", frames: [0, 1], columns: 2)], stills: [3])
            let written = try await Film.Command.run(Self.cut(proofs: Cut.Proofs(parts: ["opening": proof])), Request(.sheet, output: try Self.path(directory), uncached: true))
            let names = ["sheet-opening-start", "opening-00003", "sheet-ending", "ending-00000", "ending-00001", "ending-00002"]
            #expect(written == names.map { directory + "/" + $0 + ".png" })
            let prints = try await Self.reel.prints(proof, of: ["opening"])
            #expect(try File(File.Path(validating: written[0])).read.bytes() == prints.sheets["start"])
            #expect(try File(File.Path(validating: written[1])).read.bytes() == prints.stills[3])
            let request = Request(.sheet, output: try Self.path(directory), parts: ["ending", "opening"], at: [0, 4], stills: [6], uncached: true)
            let chosen = try await Film.Command.run(Self.film, request)
            #expect(chosen == [directory + "/sheet-ending+opening-at.png", directory + "/ending+opening-00006.png"])
            let asked = Reel.Proof(sheets: [Reel.Sheet("at", frames: [0, 4], columns: 5)], stills: [6])
            let at = try await Self.reel.prints(asked, of: ["ending", "opening"])
            #expect(try File(File.Path(validating: chosen[0])).read.bytes() == at.sheets["at"])
        }

        @Test func `take writes each part the reel has as a take of its held frames, and skips a name it lacks`() async throws {
            let directory = Self.directory()
            let written = try await Film.Command.run(Self.cut(layers: []), Request(.take, output: try Self.path(directory), parts: ["opening", "middle"], uncached: true, every: 2))
            #expect(written == [directory + "/opening.take"])
            let take = try Motion.Take(written: try File(File.Path(validating: written[0])).read.bytes())
            #expect(take.frames.count == 2)
            #expect(take.rate == (try Rate(15)))
            #expect([take.width, take.height] == [32, 32])
            let drawn = try await Self.reel.layered([]).hosting(["opening"]).rasters([0, 2])
            #expect(try take.frames.map { try $0.raster() } == drawn)
            let every = try await Film.Command.run(Self.film, Request(.take, output: try Self.path(directory), uncached: true))
            #expect(every == [directory + "/opening.take", directory + "/ending.take"])
            #expect(try await Film.Command.run(Self.film, Request(.take, output: try Self.path(directory), parts: ["closing", "ending"], uncached: true)) == [directory + "/ending.take"])
            #expect(throws: Never.self) { try File(File.Path(validating: directory + "/opening.take")).read.bytes() }
            let fewer = Self.cut([Self.laid("ending", 0..<3) { _ in .empty }], layers: [])
            #expect(try await Film.Command.run(fewer, Request(.take, output: try Self.path(directory), parts: ["opening", "ending"], uncached: true)) == [directory + "/ending.take"])
            #expect(throws: File.System.Read.Full.Error.self) { try File(File.Path(validating: directory + "/opening.take")).read.bytes() }
            #expect(throws: File.System.Read.Full.Error.self) { try File(File.Path(validating: directory + "/opening.pictures")).read.bytes() }
        }

        @Test func `take through a cache draws a part again only when its pictures changed`() async throws {
            let directory = Self.directory()
            let request = Request(.take, output: try Self.path(directory), cache: try Self.path(directory + "/kept"))
            #expect(try await Film.Command.run(Self.film, request).count == 2)
            #expect(try await Film.Command.run(Self.film, request).isEmpty)
            let changed = Self.cut([Self.opening, Self.laid("ending", 4..<7) { _ in [Self.square(3)] }])
            #expect(try await Film.Command.run(changed, request) == [directory + "/ending.take"])
            #expect(try await Film.Command.run(changed, request).isEmpty)
            #expect(try await Film.Command.run(changed, Request(.take, output: try Self.path(directory), cache: try Self.path(directory + "/kept"), every: 2)).count == 2)
        }

        @Test func `frames writes every chosen frame, numbered from zero`() async throws {
            let directory = Self.directory()
            let written = try await Film.Command.run(Self.film, Request(.frames, output: try Self.path(directory), parts: ["ending"], uncached: true))
            #expect(written == (0..<3).map { directory + "/0000\($0).png" })
        }

        @Test func `movie writes every chosen frame as a movie at the reel's size and rate, replacing one there`() async throws {
            let directory = Self.directory()
            let request = Request(.movie, output: try Self.path(directory), parts: ["opening", "ending"], uncached: true)
            #expect(try await Film.Command.run(Self.film, request) == [directory + "/opening+ending.mp4"])
            #expect(try await Film.Command.run(Self.film, request) == [directory + "/opening+ending.mp4"])
            let movie = try await Motion.Encoding.Inspection(of: URL(filePath: directory + "/opening+ending.mp4").file)
            #expect(movie.frames == 7)
            #expect(movie.width == 32)
            #expect(movie.height == 32)
        }

        /// A second of silence at 48 kHz, written as AAC into `directory`.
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

        @Test func `layers, proofs and settings are read from the command line`() throws {
            let request = try Request.parse(["sheet", "out", "--layer", "dot,glow", "--proof", "dots", "--bare", "--set", "assets=/a/b", "--set", "x=1=2"])
            #expect(request.layers == ["dot", "glow"] && request.proofs == ["dots"] && request.bare)
            #expect(request.value("assets") == "/a/b" && request.value("x") == "1=2" && request.value("y") == nil)
            #expect(throws: Command.Error.self) { try Request.parse(["sheet", "out", "--set", "assets"]) }
        }

        @Test func `a reel is drawn with the layers named, or none, and an unknown layer is refused`() async throws {
            let directory = Self.directory()
            let layered = try await Film.Command.run(Self.film, Request(.frames, output: try Self.path(directory + "/layered"), parts: ["opening"], uncached: true))
            let bare = try await Film.Command.run(Self.film, Request(.frames, output: try Self.path(directory + "/bare"), parts: ["opening"], bare: true, uncached: true))
            let named = try await Film.Command.run(Self.film, Request(.frames, output: try Self.path(directory + "/named"), parts: ["opening"], layers: ["dot"], uncached: true))
            let read = { (file: Swift.String) throws -> [Byte] in try File(File.Path(validating: file)).read.bytes() }
            #expect(try read(layered[0]) != read(bare[0]))
            #expect(try read(layered[0]) == read(named[0]))
            #expect(try read(layered[3]) == read(bare[3]))
            await #expect {
                try await Film.Command.run(Self.film, Request(.frames, output: try Self.path(directory), layers: ["glow"], uncached: true))
            } throws: { error in
                guard let error = error as? Film.Command.Error, case .layer(let name) = error else { return false }
                return name == "glow"
            }
        }

        @Test func `a film's proofs of the whole reel are written by name, with their pictures, and an unknown one is refused`() async throws {
            let directory = Self.directory()
            let span = Reel.Proof.overview(of: Self.reel.positions(ofLayer: "dot"))
            let alone = Reel.Proof(pictures: ["square": [Self.square(0)]])
            let film = Self.cut(proofs: Cut.Proofs(reel: ["dot": span, "alone": alone]))
            let named = try await Film.Command.run(film, Request(.sheet, output: try Self.path(directory), proofs: ["dot"], uncached: true))
            #expect(named == ["sheet-dot", "dot-00000", "dot-00001"].map { directory + "/" + $0 + ".png" })
            let all = try await Film.Command.run(film, Request(.sheet, output: try Self.path(directory), uncached: true))
            #expect(all.suffix(4) == ["alone-square", "sheet-dot", "dot-00000", "dot-00001"].map { directory + "/" + $0 + ".png" })
            await #expect {
                try await Film.Command.run(film, Request(.sheet, output: try Self.path(directory), proofs: ["glow"], uncached: true))
            } throws: { error in
                guard let error = error as? Film.Command.Error, case .proof(let name) = error else { return false }
                return name == "glow"
            }
        }
    }
#endif
