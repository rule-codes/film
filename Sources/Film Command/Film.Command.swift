#if Command
    import Command
    import File_System
    public import Film
    import Motion
    import Motion_Picture
    import Motion_Reel
    import Path
    import Process
    import Rational
    import Picture_PNG
    import Picture_CPU
    import Picture_Drawing
    import Picture_Store
    import Shader
    import Shader_Metal
    import Signal
    import Sound
    import Sound_File
    public import File_Cache
    #if canImport(Metal)
        import Picture_Metal
    #endif
    #if canImport(AVFoundation)
        import Byte
        import ITU_R_BS_1770_Signal
        import Motion_Encoding
        import Raster
        import Sound_Decoding
    #endif
    #if canImport(Metal) && canImport(AVFoundation)
        import Motion_Reel_Metal
    #endif

    extension Film {
        /// A film's command line: the executable a film is written from calls `main(_:arguments:)` with its cut,
        /// or `main(arguments:_:)` with a function that makes the cut from the request, and nothing else. It
        /// reads the arguments, writes the files and the movie, and holds no drawing of its own.
        ///
        ///     reel sheet <output> [--part <key>...] [--proof <name>...] [--at <frames>] [--stills <frames>] [--columns <count>]
        ///     reel frames <output> [--part <key>...]
        ///     reel mix <output> [--part <key>...]
        ///     reel take <output> [--part <key>...] [--every <frames>]
        ///     reel movie <output> [--part <key>...] [--at <frames>] [--every <frames>] [--sound <file> [--offset <s>] [--gain <g>] [--fade-in <s>] [--fade-out <s>]]
        ///     reel compare <output> --reference <movie> [--part <key>...] [--step <s>] [--pairs <count>] [--width <pixels>] [--font <file>]
        ///
        /// Every action also takes `--layer <key>...` to draw only those layers, `--bare` to draw none,
        /// `--set <name>=<value>...` for the maker of the film, `--cache <directory>` to keep drawn frames there for
        /// later runs rather than in the machine's own store, `--no-cache` to keep none and draw every frame,
        /// `--gpu` to draw on the GPU through Metal, and `--scale <factor>` to draw the reel at a size, such as 0.5 for a draft. `movie` and `compare` need AVFoundation and exist
        /// only where it does.
        public enum Command {}
    }

    extension Film.Command {
        /// Reads the command line, writes what it asks for of the film, says how many files it wrote, and ends
        /// the process: with 0 when it wrote them, 0 after printing the help it was asked for, the arguments'
        /// own code when they could not be read, and 1 when the film could not be made or writing failed.
        public static func main<Key, Failure: Swift.Error>(
            arguments: [Swift.String]? = nil,
            _ film: (Request) async throws(Failure) -> Film.Cut<Key>
        ) async -> Never {
            let request: Request
            do throws(Command_Primitive::Command.Error) {
                request = try Request.parse(arguments ?? Array(CommandLine.arguments.dropFirst()))
            } catch {
                if case .helpRequested = error {
                    print(Request.help, terminator: "")
                } else {
                    print(Command_Primitive::Command.Diagnostic.message(for: error))
                }
                Process.Exit.normal(Command_Primitive::Command.Diagnostic.exitCode(for: error))
            }
            let made: Film.Cut<Key>
            do throws(Failure) {
                made = try await film(request)
            } catch {
                print("error: \(error)")
                Process.Exit.normal(1)
            }
            let clock = ContinuousClock()
            let began = clock.now
            do throws(Error) {
                let written = try await run(made, request)
                print("\(written.count) files written into \(request.output) in \(clock.now - began)")
                Process.Exit.normal(0)
            } catch {
                print("error: \(error)")
                Process.Exit.normal(1)
            }
        }

        /// `main(arguments:_:)` of a cut made before the command line is read.
        public static func main<Key>(_ film: Film.Cut<Key>, arguments: [Swift.String]? = nil) async -> Never {
            await main(arguments: arguments) { _ in film }
        }

        /// Writes what a request asks for of the reel into its output directory, made if it is not there, and
        /// gives the paths written, in the order written.
        ///
        /// The frames are those of the parts the request names, by `String(describing:)` of their keys, played
        /// one after another, or every frame of the reel. `sheet` with frames `at` or `stills` writes one sheet
        /// of the frames `at`, `columns` to a row, as `sheet-<parts>-at.png` and the stills as
        /// `<parts>-<frame>.png`, where `<parts>` is the names joined by `+`, or `reel`. `sheet` with `proofs`
        /// names writes those proofs of the whole reel. `sheet` without any of them writes for each part named,
        /// or each key of the reel, the part's proof in the film, or its `Motion.Reel.Proof.overview(of:)`, and
        /// when no part is named, every proof of the whole reel. A proof named `<name>`, a part's by its key,
        /// is written as its sheets `sheet-<name>.png` or `sheet-<name>-<sheet>.png`, its stills
        /// `<name>-<frame>.png` and its pictures `<name>-<picture>.png`. A reel is drawn with only the layers
        /// `layers` names, or none when `bare`; a layer or proof name the film does not have is refused with
        /// `.layer` or `.proof` before anything is written. `mix` writes the
        /// film's sound as `<parts>.wav`, refusing a film without one with `.silent`. `frames` writes every frame as `<frame>.png`. `movie` writes
        /// `<parts>.mp4` through `Motion.Encoding` at the reel's size and rate, of only the frames `at` when it names
        /// some (`120-210` is a run of them), its frames kept in the cache when there is one, replacing one already there, with
        /// the request's `sound` laid under it from its `offset` at its `gain`, `rise` and `fall` when it names one.
        /// Frames are numbered with at least five digits.
        public static func run<Key>(_ film: Film.Cut<Key>, _ request: Request) async throws(Error) -> [Swift.String] {
            let timing = request.times ? Shader.Metal.Timing() : nil
            var written = try await run(film, request, timing: timing)
            if let timing {
                let file = request.output.string + "/kernel-times.tsv"
                try write(timing.report.utf8.map { Byte(bitPattern: $0) }, to: file)
                written.append(file)
            }
            return written
        }

        /// `run(_:_:)` with each kernel run alone and counted in `timing`, where there is one and the GPU draws.
        static func run<Key>(_ film: Film.Cut<Key>, _ request: Request, timing: Shader.Metal.Timing?) async throws(Error) -> [Swift.String] {
            let whole = film.reel
            let reel = try layered(whole, request).scaled(by: request.scale)
            let (store, answer) = try drawing(request, timing: timing)
            let keys = request.action == .take ? nil : try keys(request.parts, in: reel)
            let named = try request.proofs.map { name throws(Error) in
                guard let proof = film.proofs.reel[name] else { throw .proof(name) }
                return (name, proof)
            }
            let label = request.parts.isEmpty ? "reel" : request.parts.joined(separator: "+")
            let directory = request.output
            let output = directory.string
            do throws(File.System.Create.Directory.Error) {
                try File.Directory(directory).create.recursive()
            } catch {
                throw .directory(error)
            }
            switch request.action {
            case .sheet where !request.at.isEmpty || !request.stills.isEmpty:
                let sheets = request.at.isEmpty ? [] : [Motion.Reel<Key>.Sheet("at", frames: request.at, columns: request.columns)]
                let proof = Motion.Reel<Key>.Proof(sheets: sheets, stills: request.stills)
                return try await prints(proof, of: keys, named: label, from: reel, keeping: store, drawing: answer, into: output)

            case .sheet where !named.isEmpty:
                var written: [Swift.String] = []
                for (name, proof) in named {
                    written += try await prints(proof, of: nil, named: name, from: reel, keeping: store, drawing: answer, into: output)
                }
                return written

            case .sheet:
                var written: [Swift.String] = []
                for key in keys ?? Self.keys(of: reel) {
                    let proof = film.proofs.parts[key] ?? .overview(of: Cardinal(UInt(reel.positions(of: [key]).count)))
                    written += try await prints(proof, of: [key], named: Swift.String(describing: key), from: reel, keeping: store, drawing: answer, into: output)
                }
                guard keys == nil else { return written }
                for name in film.proofs.reel.keys.sorted() {
                    guard let proof = film.proofs.reel[name] else { continue }
                    written += try await prints(proof, of: nil, named: name, from: reel, keeping: store, drawing: answer, into: output)
                }
                return written

            case .mix:
                return try await mixed(film, of: whole, keys, to: output + "/" + label)

            case .take:
                return try await takes(of: reel, request, keeping: store, drawing: answer)

            case .frames:
                let feed = reel.sequence(keys, store: store, drawing: answer)
                var written: [Swift.String] = []
                var position = Ordinal.zero
                while true {
                    let made: Result<[Byte], W3C.PNG.Image.Error>?
                    do throws(Motion.Hosting.Picture.Frames.Error) {
                        made = try await feed.frame(at: position)
                    } catch {
                        throw Error(reel.failure(error, of: keys))
                    }
                    guard let made else { return written }
                    let bytes: [Byte]
                    do throws(W3C.PNG.Image.Error) {
                        bytes = try made.get()
                    } catch {
                        throw .png(error)
                    }
                    let file = output + "/" + numbered(position) + ".png"
                    try write(bytes, to: file)
                    written.append(file)
                    position += Cardinal.one
                }

            #if canImport(AVFoundation)
                case .movie:
                    let file = output + "/" + label + ".mp4"
                    let movie = try path(file)
                    do throws(File.System.Delete.Error) {
                        try File(movie).delete.ifExists()
                    } catch {
                        throw .delete(error)
                    }
                    let window = request.at.isEmpty ? nil : request.at
                    let (positions, places) = reel.held(every: request.every, of: keys, within: window)
                    let count = Cardinal(UInt(places.count))
                    let frame: (Ordinal) async -> Motion.Encoding.Frame?
                    let failed = Failed()
                    var kept: () async -> Void = {}
                    #if canImport(Metal)
                        if request.gpu, let owner = Picture::Picture.Renderer.Metal.Owner(timing: timing) {
                            let buffers = reel.hosting(at: positions, store: store).buffers(through: owner, first: Cardinal(UInt(positions.count)))
                            frame = { position in
                                do throws(Motion.Hosting.Picture.Frames.Error) {
                                    return try await buffers.frame(at: Ordinal(UInt(places[Int(bitPattern: position)])))
                                } catch {
                                    await failed.record(error)
                                    return nil
                                }
                            }
                            kept = { await buffers.kept() }
                        } else {
                            frame = Self.fed(reel.draft(keys, every: request.every, within: window, store: store, drawing: answer), failing: failed)
                        }
                    #else
                        frame = Self.fed(reel.draft(keys, every: request.every, within: window, store: store, drawing: answer), failing: failed)
                    #endif
                    let encoding = Motion.Encoding(reel.format)
                    var cues: [Motion.Encoding.Cue] = []
                    if let sound = request.sound {
                        cues.append(Motion.Encoding.Cue(sound, offset: request.offset, gain: request.gain, rise: request.rise, fall: request.fall))
                    }
                    do throws(Motion.Encoding.Error) {
                        try await encoding.write(count, frames: frame, with: cues, to: movie)
                    } catch {
                        if let failure = await failed.first { throw Error(reel.failure(failure, of: keys)) }
                        throw .movie(error)
                    }
                    await kept()
                    return [file]

                case .compare:
                    guard let referencePath = request.reference else { throw .path("") }
                    let reference = try await decoding(referencePath)
                    let pairs = try layout(width: request.width, font: request.font, of: reference)
                    let positions = keys.map { reel.positions(of: $0).count } ?? Int(clamping: reel.frames)
                    let length = reel.format.rate.start(of: Integer(positions))
                    return try await compare(
                        reference,
                        length: length,
                        step: request.step,
                        count: request.pairs,
                        as: pairs,
                        into: directory,
                        at: { reel.instants($0, of: keys) },
                        other: { instants throws(Error) in
                            do throws(Motion.Hosting.Picture.Frames.Error) {
                                return try await reel.frames(at: instants, of: keys, store: store, drawing: answer)
                            } catch {
                                throw Error(reel.failure(error, of: keys))
                            }
                        }
                    )

                case .review:
                    guard let movie = request.reference else { throw .path("") }
                    return try await reviewed(film, reel: reel, movie: movie, into: directory)
            #endif
            }
        }

        /// The film's sound written as `<name>.wav`, and the lines its maker measures of it as `<name>.txt` where
        /// the film has some.
        static func mixed<Key>(_ film: Film.Cut<Key>, of reel: Motion.Reel<Key>, _ keys: [Key]?, to name: Swift.String) async throws(Error) -> [Swift.String] {
            let file = name + ".wav"
            guard let sound = film.sound else { throw .silent }
            let whole: Signal<Float>
            do throws(Film.Failure) {
                whole = try sound()
            } catch {
                throw .sound(error)
            }
            let path = try path(file)
            let heard: Signal<Float>
            do throws(Signal<Float>.Error) {
                heard =
                    try keys.map { keys throws(Signal<Float>.Error) in
                        try whole.spliced(
                            keys.compactMap { key -> Range<Rational>? in
                                let positions = reel.positions(of: [key]).map { Integer(Int(bitPattern: $0)) }
                                guard let first = positions.first, let last = positions.last else { return nil }
                                let from = reel.format.rate.start(of: first)
                                let until = reel.format.rate.start(of: last + 1)
                                return from < until ? from..<until : nil
                            }
                        )
                    } ?? whole
            } catch {
                throw .cut(error)
            }
            do throws(Sound.File.Error) {
                try heard.write(to: path)
            } catch {
                throw .wave(error)
            }
            guard let measures = film.measures else { return [file] }
            let lines: [Swift.String]
            do throws(Film.Failure) {
                lines = try await measures(heard)
            } catch {
                throw .sound(error)
            }
            try write((lines.joined(separator: "\n") + "\n").utf8.map { Byte(bitPattern: $0) }, to: name + ".txt")
            return [file, name + ".txt"]
        }

        /// The answer a request draws every frame through, one value for the whole run so that what it keeps is
        /// shared, and the store it keeps drawn frames in under the edition of the renderer behind it:
        /// `Picture.Drawing.cpu` and `Picture.Store.cpu(_:)` of a `File.Cache` in its cache directory or `store`, or
        /// with `gpu` and a GPU, `Picture.Drawing.metal` and a store of `Picture.Renderer.Metal.edition`; no store
        /// when it asks for none, or no cache directory can be found. Each kind of part the GPU leaves to the CPU
        /// is named once.
        static func drawing(
            _ request: Request,
            timing: Shader.Metal.Timing? = nil
        ) throws(Error) -> (store: Picture::Picture.Store?, answer: Picture::Picture.Drawing) {
            let cache: File.Cache? =
                if request.uncached { nil } else { request.cache.map { File.Cache(File.Directory($0), limit: limit) } ?? store }
            #if canImport(Metal)
                if request.gpu {
                    if let answer = Picture::Picture.Drawing.metal(timing: timing) {
                        return (cache.map { Picture::Picture.Store($0, edition: Picture::Picture.Renderer.Metal.edition) }, Fallbacks.named(of: answer))
                    }
                    print("no GPU: drawn on the CPU")
                }
            #endif
            return (cache.map { .cpu($0) }, .cpu)
        }

        /// How much a store of drawn frames holds before the least recently used are removed: a fixed 10 GB, so
        /// the store never takes the disk space other work frees.
        public static let limit = File.Cache.Limit.bytes(10_000_000_000)

        /// The machine's own store of drawn frames, shared by every film and run: `Motion/Frames` in the user's
        /// caches, `File.Cache.directory(_:)`, held to `limit`; nil where no home is known.
        public static var store: File.Cache? {
            File.Cache.directory("Motion/Frames").map { File.Cache($0, limit: limit) }
        }

        #if canImport(AVFoundation)
            /// A movie's frames taken from a draft's feed, the frame at each position the one at its place.
            static func fed(
                _ draft: (places: [Int], feed: Motion.Hosting.Picture.Frames.Feed<Raster<Pixel.BGRA>>),
                failing failed: Failed
            ) -> (Ordinal) async -> Motion.Encoding.Frame? {
                { position in
                    do throws(Motion.Hosting.Picture.Frames.Error) {
                        return try await draft.feed.frame(at: Ordinal(UInt(draft.places[Int(bitPattern: position)]))).map(Motion.Encoding.Frame.raster)
                    } catch {
                        await failed.record(error)
                        return nil
                    }
                }
            }
        #endif

        /// The reel with only the layers the request names, by `String(describing:)` of their keys, or none when
        /// it asks for a bare reel, or as it is. A name no layer has fails with `.layer`.
        static func layered<Key>(_ reel: Motion.Reel<Key>, _ request: Request) throws(Error) -> Motion.Reel<Key> {
            guard !request.bare else { return reel.layered([]) }
            guard !request.layers.isEmpty else { return reel }
            let keys = try request.layers.map { name throws(Error) in
                guard let layer = reel.layers.first(where: { Swift.String(describing: $0.key) == name }) else { throw .layer(name) }
                return layer.key
            }
            return reel.layered(keys)
        }
    }

    #if canImport(AVFoundation)
        extension Film.Command {
            /// A movie opened for reading frames, or `.movie`.
            static func decoding(_ movie: Path) async throws(Error) -> Motion.Decoding {
                do throws(Motion.Encoding.Error) {
                    return try await Motion.Decoding(movie)
                } catch {
                    throw .movie(error)
                }
            }

            /// Pairs `width` wide and as tall as keeps the reference's shape, labelled in the font at `font`, or not
            /// labelled when nil.
            static func layout(width: Cardinal, font: Path?, of reference: Motion.Decoding) throws(Error) -> Motion.Pairs {
                let wide = Swift.max(Int(clamping: reference.inspection.width), 1)
                let tall = Int(clamping: width) * Int(clamping: reference.inspection.height) / wide
                guard let file = font else { return Motion.Pairs(width: width, height: Cardinal(UInt(tall))) }
                let bytes: [Byte]
                do throws(File.System.Read.Full.Error) {
                    bytes = try File(file).read.bytes()
                } catch {
                    throw .font(error)
                }
                return Motion.Pairs(width: width, height: Cardinal(UInt(tall)), label: Motion.Pairs.Label(font: bytes))
            }

            /// Sheets of the reference beside another film at every step from zero before `length`, `count` pairs to
            /// a sheet, written into a directory, made if missing, as `pairs-<sheet>.png`. Each pair is the other
            /// film's frame at its instant beside the reference's at the instant `at` gives for it, and is labelled
            /// with the reference's instant.
            static func compare(
                _ reference: Motion.Decoding,
                length: Rational,
                step: Rational,
                count: Cardinal,
                as pairs: Motion.Pairs,
                into folder: Path,
                at timing: ([Rational]) -> [Rational] = { $0 },
                other: ([Rational]) async throws(Error) -> [Raster<Pixel.BGRA>?]
            ) async throws(Error) -> [Swift.String] {
                do throws(File.System.Create.Directory.Error) {
                    try File.Directory(folder).create.recursive()
                } catch {
                    throw .directory(error)
                }
                let directory = folder.string
                var written: [Swift.String] = []
                for (sheet, instants) in Motion.Pairs.instants(every: step, before: length, count: count).enumerated() {
                    let times = timing(instants)
                    let left: [Raster<Pixel.BGRA>?]
                    do throws(Motion.Encoding.Error) {
                        left = try await reference.frames(at: times)
                    } catch {
                        throw .movie(error)
                    }
                    let right = try await other(instants)
                    let set = zip(times, zip(left, right)).map { Motion.Pairs.Pair(time: $0, reference: $1.0, other: $1.1) }
                    let bytes: [Byte]
                    do throws(Motion.Pairs.Error) {
                        bytes = try pairs.png(set)
                    } catch {
                        throw .pairs(error)
                    }
                    let file = directory + "/pairs-" + numbered(Ordinal(UInt(sheet))) + ".png"
                    try write(bytes, to: file)
                    written.append(file)
                }
                return written
            }
        }

        extension Film.Command {
            /// The review of a finished movie of `reel`, written into a directory: `scene-<n>-<part>.png`, the movie's
            /// frame at the middle of each part at full size; `cut-<n>.png`, a strip of the three frames before each cut
            /// and the three from it; `flag-<frame>.png`, a strip of the two frames around each frame whose motion jumps;
            /// and `review.txt`, every flag and the mix's measures. The movie is taken to be the whole reel, frame for
            /// frame. Gives the files written.
            static func reviewed<Key>(
                _ film: Film.Cut<Key>,
                reel: Motion.Reel<Key>,
                movie: Path,
                into directory: Path
            ) async throws(Error) -> [Swift.String] {
                let decoding = try await decoding(movie)
                let count = Int(clamping: decoding.inspection.frames)
                let output = directory.string
                var written: [Swift.String] = []
                var lines: [Swift.String] = ["movie\t\(movie.string)", "frames\t\(count)"]

                let parts = keys(of: reel).map { key in (key, reel.positions(of: [key]).map { Int(bitPattern: $0) }) }
                var owners: [Int: Int] = [:]
                for (_, positions) in parts { for position in positions { owners[position, default: 0] += 1 } }
                let starts = parts.dropFirst().compactMap { $0.1.first }
                let cuts = Set(starts + owners.filter { $0.value > 1 }.map(\.key))

                for (number, (key, positions)) in parts.enumerated() where !positions.isEmpty {
                    let middle = positions[positions.count / 2]
                    guard middle < count else { continue }
                    let frame = try await frames(decoding, [middle])
                    let file = output + "/scene-" + numbered(Ordinal(UInt(number))) + "-" + Swift.String(describing: key) + ".png"
                    try write(try png(frame, width: nil), to: file)
                    written.append(file)
                }

                for (number, cut) in starts.sorted().enumerated() {
                    let around = (cut - 3..<cut + 3).filter { $0 >= 0 && $0 < count }
                    let file = output + "/cut-" + numbered(Ordinal(UInt(number))) + ".png"
                    try write(try png(try await frames(decoding, around), width: strip), to: file)
                    written.append(file)
                }

                var changes: [Motion.Review.Change] = [Motion.Review.Change(amount: 0)]
                var previous: Raster<Pixel.BGRA>?
                for first in stride(from: 0, to: count, by: batch) {
                    for frame in try await frames(decoding, Swift.Array(first..<Swift.min(first + batch, count))) {
                        if let previous { changes.append(Motion.Review.Change(from: previous, to: frame)) }
                        previous = frame
                    }
                }
                let flags = Motion.Review.flags(changes, cuts: cuts)
                lines.append("cuts\t\(starts.count)")
                lines.append("flags\t\(flags.count)")
                for flag in flags {
                    let change = changes[flag]
                    let part = parts.first { $0.1.contains(flag) }.map { Swift.String(describing: $0.0) } ?? "-"
                    let seconds = reel.format.rate.start(of: Integer(flag)).approximation(as: Double.self)
                    lines.append("flag\t\(flag - 1)->\(flag)\t\(Self.decimals(seconds, 2)) s\t\(part)\ttile \(change.column),\(change.row)\tchange \(Self.decimals(change.amount, 3))")
                    let around = (flag - 2...flag + 2).filter { $0 >= 0 && $0 < count }
                    let file = output + "/flag-" + numbered(Ordinal(UInt(flag))) + ".png"
                    try write(try png(try await frames(decoding, around), width: strip), to: file)
                    written.append(file)
                }

                lines += try await heard(film, movie: movie, picture: decoding.inspection.duration)
                let file = output + "/review.txt"
                try write((lines.joined(separator: "\n") + "\n").utf8.map { Byte(bitPattern: $0) }, to: file)
                written.append(file)
                return written
            }

            /// A frame's width in a strip, in pixels.
            static let strip: Cardinal = 360

            /// How many frames are read from the movie in one pass.
            static let batch = 60

            /// The movie's frames at these positions, in order.
            static func frames(_ decoding: Motion.Decoding, _ positions: [Int]) async throws(Error) -> [Raster<Pixel.BGRA>] {
                do throws(Motion.Encoding.Error) {
                    return try await decoding.frames(positions: positions.map { Ordinal(UInt($0)) })
                } catch {
                    throw .movie(error)
                }
            }

            /// Frames side by side in one row as PNG bytes, each `width` wide keeping its shape, or at full size for nil.
            static func png(_ frames: [Raster<Pixel.BGRA>], width: Cardinal?) throws(Error) -> [Byte] {
                let tiles = frames.map { frame -> Raster<Picture::Picture.Pixel> in
                    let linear = frame.map { Picture::Picture.Pixel($0) }
                    guard let width, frame.width > .zero else { return linear }
                    let height = Cardinal(UInt(Int(clamping: width) * Int(clamping: frame.height) / Int(clamping: frame.width)))
                    return linear.resampled(width: width, height: height, .box) { (from: Picture::Picture.Pixel, to: Picture::Picture.Pixel, parameter: Float) in
                        from.interpolated(to: to, at: parameter)
                    }
                }
                let row: Raster<Picture::Picture.Pixel>
                do throws(Raster<Picture::Picture.Pixel>.Error) {
                    row = try Raster(tiling: tiles, columns: Cardinal(UInt(Swift.max(tiles.count, 1))), gap: 8, fill: Picture::Picture.Color(gray: 0.2).pixel)
                } catch {
                    throw .sheet(error)
                }
                do throws(W3C.PNG.Image.Error) {
                    return W3C.PNG.serialize(try W3C.PNG.Image(row), filter: .fixed(.up), level: .fast)
                } catch {
                    throw .png(error)
                }
            }

            /// The mix's lines of a review: its integrated loudness and true peak, its length against the picture's, how
            /// far the nearest onset lies from each of the film's cuts, and how deep the music gives way under the voice.
            static func heard<Key>(_ film: Film.Cut<Key>, movie: Path, picture: Rational) async throws(Error) -> [Swift.String] {
                let rate: Rate
                do throws(Rate.Error) {
                    rate = try Rate(Integer(48_000))
                } catch {
                    throw .rate(error)
                }
                let mix: Signal<Float>
                do throws(Sound.Decoding.Error) {
                    mix = try Signal<Float>(decoding: movie, rate: rate)
                } catch {
                    return ["mix\tnone"]
                }
                let programme: ITU.R.BS.`1770`.Programme
                do throws(ITU.R.BS.`1770`.Error) {
                    programme = try ITU.R.BS.`1770`.Programme(mix)
                } catch {
                    throw .loudness(error)
                }
                let frequency = rate.frequency.approximation(as: Double.self)
                let seconds = Double(Int(bitPattern: mix.count)) / frequency
                var lines = [
                    "loudness\t\(Self.decimals(programme.loudness.lufs, 1)) LUFS",
                    "peak\t\(Self.decimals(programme.peak, 1)) dBTP",
                    "length\t\(Self.decimals(seconds, 2)) s, picture \(Self.decimals(picture.approximation(as: Double.self), 2)) s",
                ]
                let first: Signal<Float>
                do throws(Signal<Float>.Error) {
                    first = try Signal<Float>(rate: rate, channels: [mix.channel(.zero)])
                } catch {
                    throw .channel(error)
                }
                let levels = first.levels(every: Cardinal(rate.nearest(to: 0.01).clamped(UInt.self)))
                let reach = levels.rate.start(of: Integer(10))
                for cut in film.cuts {
                    let at = cut.approximation(as: Double.self)
                    let offset = levels.onset(near: cut, within: reach).map { Self.decimals(1000 * ($0 - cut).approximation(as: Double.self), 0) + " ms" } ?? "no onset"
                    lines.append("cue\t\(Self.decimals(at, 2)) s\t\(offset)")
                }
                if let ducked = film.ducked {
                    let made: (open: Signal<Float>, ducked: Signal<Float>)
                    do throws(Film.Failure) {
                        made = try ducked()
                    } catch {
                        throw .sound(error)
                    }
                    let open: ITU.R.BS.`1770`.Programme
                    let under: ITU.R.BS.`1770`.Programme
                    do throws(ITU.R.BS.`1770`.Error) {
                        open = try ITU.R.BS.`1770`.Programme(made.open)
                        under = try ITU.R.BS.`1770`.Programme(made.ducked)
                    } catch {
                        throw .loudness(error)
                    }
                    let depths = zip(open.momentary, under.momentary).compactMap { pair -> Double? in
                        guard pair.0.isFinite, pair.1.isFinite else { return nil }
                        let depth = pair.0 - pair.1
                        return depth > 1 ? depth : nil
                    }
                    let deepest = depths.max() ?? 0
                    let typical = depths.sorted().dropFirst(depths.count / 2).first ?? 0
                    lines.append("ducking\t\(Self.decimals(typical, 1)) LU typical, \(Self.decimals(deepest, 1)) LU deepest")
                }
                if let measures = film.measures {
                    do throws(Film.Failure) {
                        lines += try await measures(mix)
                    } catch {
                        throw .sound(error)
                    }
                }
                return lines
            }

            /// A number written with `places` decimals.
            static func decimals(_ value: Double, _ places: Int) -> Swift.String {
                guard value.isFinite else { return value < 0 ? "-inf" : "inf" }
                var scale = 1.0
                for _ in 0..<places { scale *= 10 }
                let whole = (abs(value) * scale).rounded()
                let integer = Int(whole / scale)
                let sign = value < 0 && whole > 0 ? "-" : ""
                guard places > 0 else { return sign + "\(integer)" }
                let fraction = Swift.String(Int(whole - Double(integer) * scale))
                return sign + "\(integer)." + Swift.String(repeating: "0", count: Swift.max(places - fraction.count, 0)) + fraction
            }
        }
    #endif

    extension Film.Command {
        /// The keys of the parts with these names, by `String(describing:)`, in the order named; nil for no
        /// names. A name no part has fails with `.part`.
        static func keys<Key>(_ names: [Swift.String], in reel: Motion.Reel<Key>) throws(Error) -> [Key]? {
            guard !names.isEmpty else { return nil }
            let known = keys(of: reel)
            return try names.map { name throws(Error) in
                guard let key = known.first(where: { Swift.String(describing: $0) == name }) else { throw .part(name) }
                return key
            }
        }

        /// Each key of the reel's parts once, in the order of the parts.
        static func keys<Key>(of reel: Motion.Reel<Key>) -> [Key] {
            var seen: Set<Key> = []
            return reel.parts.map(\.key).filter { seen.insert($0).inserted }
        }

        /// A proof printed and written: each sheet as `sheet-<name>.png`, or `sheet-<name>-<sheet>.png` for a
        /// named sheet, each still as `<name>-<frame>.png`, and each picture as `<name>-<picture>.png`.
        static func prints<Key>(
            _ proof: Motion.Reel<Key>.Proof,
            of keys: [Key]?,
            named name: Swift.String,
            from reel: Motion.Reel<Key>,
            keeping store: Picture::Picture.Store?,
            drawing answer: Picture::Picture.Drawing,
            into directory: Swift.String
        ) async throws(Error) -> [Swift.String] {
            let prints: Motion.Reel<Key>.Prints
            do throws(Motion.Reel<Key>.Error) {
                prints = try await reel.prints(proof, of: keys, store: store, drawing: answer)
            } catch {
                throw Error(error)
            }
            var written: [Swift.String] = []
            for sheet in proof.sheets {
                guard let bytes = prints.sheets[sheet.name] else { continue }
                let file = directory + "/sheet-" + name + (sheet.name.isEmpty ? "" : "-" + sheet.name) + ".png"
                try write(bytes, to: file)
                written.append(file)
            }
            for still in proof.stills {
                guard let bytes = prints.stills[still] else { continue }
                let file = directory + "/" + name + "-" + numbered(still) + ".png"
                try write(bytes, to: file)
                written.append(file)
            }
            for picture in proof.pictures.keys.sorted() {
                guard let bytes = prints.pictures[picture] else { continue }
                let file = directory + "/" + name + "-" + picture + ".png"
                try write(bytes, to: file)
                written.append(file)
            }
            return written
        }

        /// A frame's number with at least five digits, zeros before it.
        static func takes<Key>(
            of reel: Motion.Reel<Key>,
            _ request: Request,
            keeping store: Picture::Picture.Store?,
            drawing answer: Picture::Picture.Drawing
        ) async throws(Error) -> [Swift.String] {
            let known = keys(of: reel)
            let wanted = request.parts.isEmpty ? known : request.parts.compactMap { name in known.first { Swift.String(describing: $0) == name } }
            let output = request.output.string
            for name in request.parts where !known.contains(where: { Swift.String(describing: $0) == name }) {
                try replace(try path(output + "/" + name + ".take"))
                try replace(try path(output + "/" + name + ".pictures"))
            }
            var written: [Swift.String] = []
            for key in wanted {
                let file = output + "/" + Swift.String(describing: key) + ".take"
                let mark = output + "/" + Swift.String(describing: key) + ".pictures"
                var drawn: Swift.String?
                if let store {
                    do throws(Motion.Reel<Key>.Error) {
                        drawn = try await reel.key(of: [key], every: request.every, store: store)?.hex
                    } catch {
                        throw Error(error)
                    }
                    if let drawn, read(mark) == [Byte](utf8: drawn), read(file) != nil { continue }
                }
                let bytes: [Byte]
                do throws(Motion.Reel<Key>.Error) {
                    let take = try await reel.take(of: [key], every: request.every, store: store, drawing: answer)
                    do throws(Motion.Take.Error) {
                        bytes = try take.written()
                    } catch {
                        throw Motion.Reel<Key>.Error.take(error)
                    }
                } catch {
                    throw Error(error)
                }
                try write(bytes, to: file)
                try write([Byte](utf8: drawn ?? ""), to: mark)
                written.append(file)
            }
            return written
        }

        /// Removes a file about to be written again, if it is there.
        static func replace(_ written: Path) throws(Error) {
            do throws(File.System.Delete.Error) {
                try File(written).delete.ifExists()
            } catch {
                throw .delete(error)
            }
        }

        static func read(_ file: Swift.String) -> [Byte]? {
            do {
                return try File(try path(file)).read.bytes()
            } catch {
                return nil
            }
        }

        static func numbered(_ frame: Ordinal) -> Swift.String {
            let digits = Swift.String(Int(bitPattern: frame))
            return Swift.String(repeating: "0", count: Swift.max(5 - digits.count, 0)) + digits
        }

        /// A path from its text, or `.path`.
        static func path(_ text: Swift.String) throws(Error) -> File.Path {
            do throws(Path.Error) {
                return try File.Path(validating: text)
            } catch {
                throw .path(text)
            }
        }

        /// Bytes written into a file at once, so that a reader sees the old file or the whole new one.
        static func write(_ bytes: [Byte], to file: Swift.String) throws(Error) {
            let path = try path(file)
            do throws(File.System.Write.Atomic.Error) {
                try File(path).write.atomic(bytes.span)
            } catch {
                throw .write(error)
            }
        }
    }
#endif
