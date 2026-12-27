#if Command
    import Command
    import File_System
    import Path
    import Motion
    import Film_Command
    import Foundation
    import Motion_Reel
    import Picture
    import Picture_PNG
    #if canImport(Metal)
        import Picture_Metal
    #endif
    import Signal
    import Testing

    @Suite(.scratch) struct `Command Tests` {
        typealias Request = Film.Command.Request
        typealias Reel = Motion.Reel<Swift.String>

        typealias Cut = Film.Cut<Swift.String>

        static func laid(_ key: Swift.String, _ frames: Range<Int>, _ picture: @escaping @Sendable (Reel.Frame) -> Picture::Picture) -> Timeline.Layer<Cut.Drawing> {
            Timeline.Layer(Cut.Drawing(key) { picture }, over: Rate.thirty.start(of: Integer(frames.lowerBound))..<Rate.thirty.start(of: Integer(frames.upperBound)))
        }

        static let dot = laid("dot", 0..<2) { _ in [square(10)] }

        static let opening = laid("opening", 0..<4) { frame in [square(Double(Int(bitPattern: frame.position)))] }

        static let ending = laid("ending", 4..<7) { _ in .empty }

        static func cut(_ parts: [Timeline.Layer<Cut.Drawing>] = [opening, ending], layers: [Timeline.Layer<Cut.Drawing>] = [dot], proofs: Cut.Proofs = Cut.Proofs()) -> Cut {
            Cut(Motion.Format(width: 32, height: 32, rate: .thirty), over: .white, parts: Timeline.Stack(parts), layers: Timeline.Stack(layers), proofs: proofs)
        }

        static let film = cut()

        static var reel: Reel { film.reel }

        static func square(_ x: Double) -> Picture.Element {
            let corners: [Picture.Plane.Point<2>] = [.init([x, 1]), .init([x + 4, 1]), .init([x + 4, 5]), .init([x, 5])]
            let sides = zip(corners, corners.dropFirst() + corners.prefix(1)).map { start, end in
                Picture.Plane.Path.Segment.line(.init(start: start, end: end))
            }
            let path = Picture.Plane.Path(subpaths: [.init(start: corners[0], segments: sides, isClosed: true)])
            return .shape(Picture.Shape(path, fill: .init(.solid(.black))))
        }

        static func directory() -> Swift.String {
            Scratch.path()
        }

        static func path(_ text: Swift.String) throws -> Path {
            try Path(validating: text)
        }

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
        }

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

        @Test(.timeLimit(.minutes(1))) func `a changed reel through a warm cache writes what it draws, never what was kept`() async throws {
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

        @Test(.timeLimit(.minutes(1))) func `a draft is the reel at a scale, kept apart from its full size in one cache`() async throws {
            let directory = Self.directory()
            let cache = directory + "/cache"
            _ = try await Film.Command.run(Self.film, Request(.frames, output: try Self.path(directory + "/full"), cache: try Self.path(cache)))
            let plain = try await Film.Command.run(Self.film, Request(.frames, output: try Self.path(directory + "/plain"), uncached: true, scale: 0.5))
            let warm = try await Film.Command.run(Self.film, Request(.frames, output: try Self.path(directory + "/warm"), cache: try Self.path(cache), scale: 0.5))
            #expect(try Self.contents(warm) == Self.contents(plain))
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

        @Test func `an action and a directory are all a request needs`() throws {
            #expect(try Request.parse(["frames", "out"]) == Request(.frames, output: "out"))
            #expect(try Request.parse(["take", "/a/b"]) == Request(.take, output: "/a/b"))
            #expect(try Request.parse(["sheet", "out"]).columns == 5)
        }

        @Test func `parts are given one by one or joined by commas, in order, and frames with commas`() throws {
            let arguments = ["sheet", "out", "--part", "ending,opening", "--part", "middle", "--at", "0,3,12", "--stills", "7", "--columns", "4"]
            let request = try Request.parse(arguments)
            #expect(request == Request(.sheet, output: "out", parts: ["ending", "opening", "middle"], at: [0, 3, 12], stills: [7], columns: 4))
        }

        @Test func `a run of frames is written with a hyphen, beside single frames`() throws {
            #expect(try Request.parse(["take", "out", "--at", "4,10-13"]).at == [4, 10, 11, 12, 13])
            #expect(try Request.parse(["take", "out", "--at", "7-7"]).at == [7])
            #expect(throws: Command.Error.self) { try Request.parse(["take", "out", "--at", "13-10"]) }
            #expect(throws: Command.Error.self) { try Request.parse(["take", "out", "--at", "1-2-3"]) }
            #expect(throws: Command.Error.self) { try Request.parse(["take", "out", "--at", "-3"]) }
        }

        @Test func `a run of ten million frames is read, and a longer one is refused`() throws {
            #expect(try Request.parse(["take", "out", "--at", "5-10000004"]).at.count == 10_000_000)
            #expect(throws: Command.Error.self) { try Request.parse(["take", "out", "--at", "5-10000005"]) }
            #expect(throws: Command.Error.self) { try Request.parse(["take", "out", "--at", "0-18446744073709551615"]) }
        }

        @Test func `an unknown action, a frame that is no number, no columns and a missing directory are refused`() {
            #expect(throws: Command.Error.self) { try Request.parse(["print", "out"]) }
            #expect(throws: Command.Error.self) { try Request.parse(["sheet", "out", "--at", "1,x"]) }
            #expect(throws: Command.Error.self) { try Request.parse(["sheet", "out", "--columns", "0"]) }
            #expect(throws: Command.Error.self) { try Request.parse(["sheet"]) }
            #expect(throws: Command.Error.helpRequested) { try Request.parse(["--help"]) }
            #expect(Request.help.contains("--part") && Request.help.contains("--sound <"))
        }

        @Test(.timeLimit(.minutes(1))) func `a part no reel has is refused before anything is written`() async throws {
            let directory = Self.directory()
            await #expect {
                try await Film.Command.run(Self.film, Request(.sheet, output: try Self.path(directory), parts: ["middle"], uncached: true))
            } throws: { error in
                guard let error = error as? Film.Command.Error, case .part(let name) = error else { return false }
                return name == "middle"
            }
            #expect(throws: File.System.Read.Full.Error.self) { try File(File.Path(validating: directory)).read.bytes() }
        }

        @Test(.timeLimit(.minutes(1))) func `sheet writes each part's proof, or one sheet of the chosen frames, as the reel prints them`() async throws {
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

        @Test(.timeLimit(.minutes(1))) func `take writes each part the reel has as a take of its held frames, and skips a name it lacks`() async throws {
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

        @Test(.timeLimit(.minutes(1))) func `take through a cache draws a part again only when its pictures changed`() async throws {
            let directory = Self.directory()
            let request = Request(.take, output: try Self.path(directory), cache: try Self.path(directory + "/kept"))
            #expect(try await Film.Command.run(Self.film, request).count == 2)
            #expect(try await Film.Command.run(Self.film, request).isEmpty)
            let changed = Self.cut([Self.opening, Self.laid("ending", 4..<7) { _ in [Self.square(3)] }])
            #expect(try await Film.Command.run(changed, request) == [directory + "/ending.take"])
            #expect(try await Film.Command.run(changed, request).isEmpty)
            #expect(try await Film.Command.run(changed, Request(.take, output: try Self.path(directory), cache: try Self.path(directory + "/kept"), every: 2)).count == 2)
        }

        @Test(.timeLimit(.minutes(1))) func `frames writes every chosen frame, numbered from zero`() async throws {
            let directory = Self.directory()
            let written = try await Film.Command.run(Self.film, Request(.frames, output: try Self.path(directory), parts: ["ending"], uncached: true))
            #expect(written == (0..<3).map { directory + "/0000\($0).png" })
        }

        @Test func `the options of compare, a draft and a sound are read on every platform`() throws {
            let arguments = ["take", "out", "--reference", "a.mp4", "--step", "0.25", "--pairs", "2", "--width", "10", "--font", "f.ttf", "--contexts", "3", "--every", "2"]
            let request = try Request.parse(arguments + ["--offset", "2", "--fade-in", "1", "--fade-out", "3", "--gain", "1"])
            let step = try Rational(numerator: 1, denominator: 4)
            #expect(request == Request(.take, output: "out", reference: "a.mp4", step: step, pairs: 2, width: 10, font: "f.ttf", contexts: 3, every: 2, offset: 2, rise: 1, fall: 3))
            #expect(throws: Command.Error.self) { try Request.parse(["take", "out", "--step", "-1"]) }
            #expect(throws: Command.Error.self) { try Request.parse(["take", "out", "--gain", "-1"]) }
            #expect(throws: Command.Error.self) { try Request.parse(["take", "out", "--sound", "s.m4a"]) }
        }

        @Test func `a request run on its own changes nothing and writes nothing`() async throws {
            let directory = Self.directory()
            let request = Request(.frames, output: try Self.path(directory))
            var ran = request
            try await ran.run()
            #expect(ran == request)
            #expect(throws: File.System.Read.Full.Error.self) { try File(File.Path(validating: directory)).read.bytes() }
        }

        @Test(.timeLimit(.minutes(1))) func `a still past the reel's last frame is refused by its number`() async throws {
            let directory = Self.directory()
            await #expect {
                try await Film.Command.run(Self.film, Request(.sheet, output: try Self.path(directory), stills: [99], uncached: true))
            } throws: { error in
                guard let error = error as? Film.Command.Error, case .outside(let frame) = error else { return false }
                return frame == 99
            }
        }

        static func failure(_ film: Cut, _ request: Request) async throws -> Film.Command.Error? {
            do throws(Film.Command.Error) {
                _ = try await Film.Command.run(film, request)
                return nil
            } catch {
                return error
            }
        }

        @Test func `a reel's error is told as the command's, with the key by its name`() {
            typealias Failure = Film.Command.Error
            #expect(Failure(Reel.Error.building("opening", .measure)) == .building("opening", .measure))
            #expect(Failure(Reel.Error.outside(7)) == .outside(7))
            #expect(Failure(Reel.Error.frames(.building(.size, at: 2))) == .frames(.building(.size, at: 2)))
            #expect(Failure(Reel.Error.sheet(.count)) == .sheet(.count))
            #expect(Failure(Reel.Error.png(.pixels)) == .png(.pixels))
            #expect(Failure(Reel.Error.take(.rate)) == .take(.rate))
        }

        @Test func `seconds, a level and a path that are none are refused, and kernel times without the GPU`() throws {
            for option in [["--step", "soon"], ["--fade-in", "-1/2"], ["--gain", "loud"], ["--gain", "inf"], ["--cache", ""], ["--kernel-times"]] {
                #expect(throws: Command.Error.self) { try Request.parse(["take", "out"] + option) }
            }
            #expect(try Request.parse(["take", "out", "--gain", "0", "--step", "0"]).gain == 0)
            #expect(try Request.parse(["take", "out", "--gpu", "--kernel-times"]).times)
        }

        @Test(.timeLimit(.minutes(1))) func `a run that times its kernels writes their table last`() async throws {
            let directory = Self.directory()
            let written = try await Film.Command.run(Self.film, Request(.take, output: try Self.path(directory), parts: ["ending"], uncached: true, times: true))
            #expect(written == [directory + "/ending.take", directory + "/kernel-times.tsv"])
            #expect(try String(contentsOfFile: written[1], encoding: .utf8) == "kernel\truns\tseconds\tms a run\tshare\n")
        }

        @Test(.timeLimit(.minutes(1))) func `the proofs of chosen parts leave the reel's own proofs out`() async throws {
            let directory = Self.directory()
            let film = Self.cut(proofs: Cut.Proofs(reel: ["alone": Reel.Proof(pictures: ["square": [Self.square(0)]])]))
            let written = try await Film.Command.run(film, Request(.sheet, output: try Self.path(directory), parts: ["ending"], uncached: true))
            #expect(written == ["sheet-ending", "ending-00000", "ending-00001", "ending-00002"].map { directory + "/" + $0 + ".png" })
        }

        @Test(.timeLimit(.minutes(1)), arguments: [Film.Command.Action.frames, .take]) func `a part that cannot be drawn is refused by its name`(action: Film.Command.Action) async throws {
            let directory = Self.directory()
            let drawing = Cut.Drawing(keeping: "broken") { { _, _ throws(Typesetting.Error) in throw .measure } }
            let film = Self.cut([Self.opening, Timeline.Layer(drawing, over: Rate.thirty.start(of: 4)..<Rate.thirty.start(of: 6))])
            #expect(try await Self.failure(film, Request(action, output: try Self.path(directory), uncached: true)) == .building("broken", .measure))
            #expect(try await Self.failure(film, Request(action, output: try Self.path(directory), cache: try Self.path(directory + "/cache"))) == .building("broken", .measure))
        }

        @Test(.timeLimit(.minutes(1))) func `a take at a rate its file cannot hold is refused`() async throws {
            let rate = try Rate(36_893_488_147_419_103_232)
            let part = Timeline.Layer(Cut.Drawing("quick") { { _ in .empty } }, over: 0..<rate.start(of: 1))
            let film = Cut(Motion.Format(width: 4, height: 4, rate: rate), parts: Timeline.Stack([part]))
            #expect(try await Self.failure(film, Request(.take, output: try Self.path(Self.directory()), uncached: true)) == .take(.rate))
        }

        @Test(.timeLimit(.minutes(1))) func `frames of no width are no pictures`() async throws {
            let film = Cut(Motion.Format(width: 0, height: 32, rate: .thirty), parts: Timeline.Stack([Self.ending]))
            #expect(try await Self.failure(film, Request(.frames, output: try Self.path(Self.directory()), uncached: true)) == .png(.dimensions))
        }

        @Test(.timeLimit(.minutes(1))) func `a run that cannot make its directory, write a file or delete one says so`() async throws {
            let directory = Self.directory()
            try FileManager.default.createDirectory(atPath: directory + "/00000.png/full", withIntermediateDirectories: true)
            try FileManager.default.createDirectory(atPath: directory + "/gone.take/full", withIntermediateDirectories: true)
            try Data().write(to: URL(filePath: directory + "/file"))
            func failure(_ request: Request) async throws -> Swift.String {
                switch try await Self.failure(Self.film, request) {
                case .directory: "directory"
                case .write: "write"
                case .delete: "delete"
                case .path(let path): path
                default: "another"
                }
            }
            #expect(try await failure(Request(.frames, output: try Self.path(directory + "/file/below"), uncached: true)) == "directory")
            #expect(try await failure(Request(.frames, output: try Self.path(directory), uncached: true)) == "write")
            #expect(try await failure(Request(.take, output: try Self.path(directory), parts: ["gone"], uncached: true)) == "delete")
            #expect(try await failure(Request(.take, output: try Self.path(directory), parts: ["a\0b"], uncached: true)) == directory + "/a\0b.take")
        }

        @Test func `layers, proofs and settings are read from the command line`() throws {
            let request = try Request.parse(["sheet", "out", "--layer", "dot,glow", "--proof", "dots", "--bare", "--set", "assets=/a/b", "--set", "x=1=2"])
            #expect(request.layers == ["dot", "glow"] && request.proofs == ["dots"] && request.bare)
            #expect(request.value("assets") == "/a/b" && request.value("x") == "1=2" && request.value("y") == nil)
            #expect(throws: Command.Error.self) { try Request.parse(["sheet", "out", "--set", "assets"]) }
        }

        @Test(.timeLimit(.minutes(1))) func `a reel is drawn with the layers named, or none, and an unknown layer is refused`() async throws {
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

        @Test(.timeLimit(.minutes(1))) func `a film's proofs of the whole reel are written by name, with their pictures, and an unknown one is refused`() async throws {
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

        @Test func `a number is written with the places asked, rounded, and its sign kept only where a digit is left`() {
            #expect(Film.Command.decimals(3.14159, 2) == "3.14" && Film.Command.decimals(2.05, 3) == "2.050")
            #expect(Film.Command.decimals(1.96, 1) == "2.0" && Film.Command.decimals(-7.6, 0) == "-8")
            #expect(Film.Command.decimals(-0.01, 1) == "0.0")
            #expect(Film.Command.decimals(.infinity, 1) == "inf" && Film.Command.decimals(-.infinity, 1) == "-inf")
        }

        @Test func `a number of any size is written with any count of places`() {
            #expect(Film.Command.decimals(1e19, 0) == "10000000000000000000")
            #expect(Film.Command.decimals(-1e22, 1) == "-10000000000000000000000.0")
            #expect(Film.Command.decimals(3.5, 20) == "3.50000000000000000000")
            #expect(Film.Command.decimals(0, 400) == "0." + Swift.String(repeating: "0", count: 400))
            #expect(Film.Command.decimals(.nan, 2) == "nan")
        }
    }
#endif
