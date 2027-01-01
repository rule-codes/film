#if Command
    import Command
    import File_System
    public import Film
    import Formatter
    import Motion
    import Motion_Picture
    import Motion_Reel
    import Path
    import Process
    import Process_Current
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
        import Motion_AVFoundation
        import Raster
        import Sound_AVFoundation
    #endif
    #if canImport(Metal) && canImport(AVFoundation)
        import Motion_Reel_Metal
    #endif

    extension Film {
        public enum Command {}
    }

    extension Film.Command {
        public static func main<Key, Failure: Swift.Error>(
            arguments: [Swift.String]? = nil,
            _ film: (Request) async throws(Failure) -> Film.Cut<Key>
        ) async -> Never {
            let request: Request
            do throws(Command::Command.Error) {
                request = try Request.parse(arguments ?? Array(CommandLine.arguments.dropFirst()))
            } catch {
                if case .helpRequested = error {
                    print(Request.help, terminator: "")
                } else {
                    print(Command::Command.Diagnostic.message(for: error))
                }
                Process.Exit.normal(Command::Command.Diagnostic.exit(for: error).code)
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

        public static func main<Key>(_ film: Film.Cut<Key>, arguments: [Swift.String]? = nil) async -> Never {
            await main(arguments: arguments) { _ in film }
        }

        public static func run<Key>(_ film: Film.Cut<Key>, _ request: Request) async throws(Error) -> [Swift.String] {
            let timing = request.times ? Shader.Metal.Timing() : nil
            var written = try await run(film, request, timing: timing)
            if let timing {
                let file = request.output.string + "/kernel-times.tsv"
                try write([Byte](utf8: timing.report), to: file)
                written.append(file)
            }
            return written
        }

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
                for (name, proof) in film.proofs.reel.sorted(by: { $0.key < $1.key }) {
                    written += try await prints(proof, of: nil, named: name, from: reel, keeping: store, drawing: answer, into: output)
                }
                return written

            case .mix:
                return try await mixed(film, of: whole, keys, to: output + "/" + label, cached: !request.uncached, keeping: sounds(request))

            case .take:
                return try await takes(of: reel, request, keeping: store, drawing: answer)

            case .frames:
                return try await stills(of: reel, keys, keeping: store, drawing: answer, into: output)

            #if canImport(AVFoundation)
                case .movie:
                    let file = output + "/" + label + ".mp4"
                    let movie = try path(file)
                    do throws(File.System.Delete.Error) {
                        try File(movie).delete.existing()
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
                        let owners = request.gpu ? Self.owners(request.contexts, timing: timing) : []
                        if let buffers = reel.hosting(at: positions, store: store).buffers(through: owners, first: Cardinal(UInt(positions.count))) {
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
                    let positions: Int
                    do throws(Cardinal.Error) {
                        positions = if let keys { reel.positions(of: keys).count } else { Int(clamping: try reel.frames) }
                    } catch {
                        throw .length(error)
                    }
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
                    return try await reviewed(film, reel: reel, movie: movie, into: directory, cached: !request.uncached, keeping: sounds(request))
            #endif
            }
        }

        static func stills<Key>(
            of reel: Motion.Reel<Key>,
            _ keys: [Key]?,
            keeping store: Picture::Picture.Store?,
            drawing answer: Picture::Picture.Drawing,
            into directory: Swift.String
        ) async throws(Error) -> [Swift.String] {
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
                switch made {
                case .success(let bytes):
                    let file = directory + "/" + numbered(position) + ".png"
                    try write(bytes, to: file)
                    written.append(file)

                case .failure(let error): throw .png(error)
                }
                position = position.successor.saturating()
            }
        }

        static func mixed<Key>(_ film: Film.Cut<Key>, of reel: Motion.Reel<Key>, _ keys: [Key]?, to name: Swift.String, cached: Bool, keeping store: File.Cache?) async throws(Error) -> [Swift.String]
        {
            let file = name + ".wav"
            guard let sound = film.sound else { throw .silent }
            let whole: Signal<Float>
            do throws(Film.Failure) {
                whole = try await film.kept("mix", in: store, reading: \.first, writing: { [$0] }) { () async throws(Film.Failure) in try await sound(cached) }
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
                                guard let from = positions.first.map({ reel.format.rate.start(of: $0) }),
                                    let until = positions.last.map({ reel.format.rate.start(of: $0 + 1) }),
                                    from < until
                                else { return nil }
                                return from..<until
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
            try write([Byte](utf8: lines.joined(separator: "\n") + "\n"), to: name + ".txt")
            return [file, name + ".txt"]
        }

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

        #if canImport(Metal)
            static func owners(_ count: Cardinal, timing: Shader.Metal.Timing?) -> [Picture::Picture.Renderer.Metal.Owner] {
                (0..<Int(clamping: count)).compactMap { _ in Picture::Picture.Renderer.Metal.Owner(timing: timing, among: count) }
            }
        #endif

        public static let limit = File.Cache.Limit.bytes(10_000_000_000)

        public static let store: File.Cache? = File.Cache.directory("Motion/Frames").map { File.Cache($0, limit: limit) }

        public static let sounds: File.Cache? = File.Cache.directory("Film/Sound").map { File.Cache($0, limit: limit) }

        static func sounds(_ request: Request) -> File.Cache? {
            request.uncached ? nil : request.cache.map { File.Cache(File.Directory($0), limit: limit) } ?? sounds
        }

        #if canImport(AVFoundation)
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

        static func layered<Key>(_ reel: Motion.Reel<Key>, _ request: Request) throws(Error) -> Motion.Reel<Key> {
            guard !request.bare else { return reel.layered([]) }
            guard !request.layers.isEmpty else { return reel }
            let layers = Dictionary(grouping: reel.layers) { Swift.String(describing: $0.key) }
            let keys = try request.layers.map { name throws(Error) in
                guard let layer = layers[name]?.first else { throw .layer(name) }
                return layer.key
            }
            return reel.layered(keys)
        }
    }

    #if canImport(AVFoundation)
        extension Film.Command {
            static func decoding(_ movie: Path) async throws(Error) -> Motion.Decoding {
                do throws(Motion.Encoding.Error) {
                    return try await Motion.Decoding(movie)
                } catch {
                    throw .movie(error)
                }
            }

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
            static func reviewed<Key>(
                _ film: Film.Cut<Key>,
                reel: Motion.Reel<Key>,
                movie: Path,
                into directory: Path,
                cached: Bool,
                keeping store: File.Cache?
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
                var owner: [Int: Swift.String] = [:]
                for (key, positions) in parts {
                    for position in positions where owner[position] == nil { owner[position] = Swift.String(describing: key) }
                }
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
                    let part = owner[flag] ?? "-"
                    let seconds = reel.format.rate.start(of: Integer(flag)).approximation(as: Double.self)
                    lines.append("flag\t\(flag - 1)->\(flag)\t\(Self.decimals(seconds, 2)) s\t\(part)\ttile \(change.column),\(change.row)\tchange \(Self.decimals(change.amount, 3))")
                    let around = (flag - 2...flag + 2).filter { $0 >= 0 && $0 < count }
                    let file = output + "/flag-" + numbered(Ordinal(UInt(flag))) + ".png"
                    try write(try png(try await frames(decoding, around), width: strip), to: file)
                    written.append(file)
                }

                lines += try await heard(film, movie: movie, picture: decoding.inspection.duration, cached: cached, keeping: store)
                let file = output + "/review.txt"
                try write([Byte](utf8: lines.joined(separator: "\n") + "\n"), to: file)
                written.append(file)
                return written
            }

            static let strip: Cardinal = 360

            static let batch = 60

            static func frames(_ decoding: Motion.Decoding, _ positions: [Int]) async throws(Error) -> [Raster<Pixel.BGRA>] {
                do throws(Motion.Encoding.Error) {
                    return try await decoding.frames(positions: positions.map { Ordinal(UInt($0)) })
                } catch {
                    throw .movie(error)
                }
            }

            static func png(_ frames: [Raster<Pixel.BGRA>], width: Cardinal?) throws(Error) -> [Byte] {
                let tiles = try frames.map { frame throws(Error) -> Raster<Picture::Picture.Pixel> in
                    let linear = frame.map { Picture::Picture.Pixel($0) }
                    guard let width, frame.width > .zero else { return linear }
                    let height = Cardinal(UInt(Int(clamping: width) * Int(clamping: frame.height) / Int(clamping: frame.width)))
                    let tile = linear.resampled(width: width, height: height, .box) { (from: Picture::Picture.Pixel, to: Picture::Picture.Pixel, parameter: Float) in
                        from.interpolated(to: to, at: parameter)
                    }
                    guard let tile else { throw .sheet(.count) }
                    return tile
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

            static func heard<Key>(_ film: Film.Cut<Key>, movie: Path, picture: Rational, cached: Bool, keeping store: File.Cache?) async throws(Error) -> [Swift.String] {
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
                let levels: Signal<Float>
                do throws(Signal<Float>.Error) {
                    levels = try Signal<Float>(rate: rate, channels: [mix.channel(.zero)])
                        .levels(every: Cardinal(rate.nearest(to: 0.01)?.clamped(UInt.self) ?? 1))
                } catch {
                    throw .channel(error)
                }
                let reach = levels.rate.start(of: Integer(10))
                for cut in film.cuts {
                    let at = cut.approximation(as: Double.self)
                    let offset = levels.onset(near: cut, within: reach).map { Self.decimals(1000 * ($0 - cut).approximation(as: Double.self), 0) + " ms" } ?? "no onset"
                    lines.append("cue\t\(Self.decimals(at, 2)) s\t\(offset)")
                }
                if let ducked = film.ducked {
                    let made: (open: Signal<Float>, ducked: Signal<Float>)
                    do throws(Film.Failure) {
                        made = try await film.kept(
                            "ducked",
                            in: store,
                            reading: { $0.count == 2 ? (open: $0[0], ducked: $0[1]) : nil },
                            writing: { [$0.open, $0.ducked] },
                            making: { () async throws(Film.Failure) in try await ducked(cached) }
                        )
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
        }
    #endif

    extension Film.Command {
        public static func decimals(_ value: Double, _ places: Cardinal) -> Swift.String {
            let size = Formatter.Number(fractionDigits: places).format(value.magnitude)
            return value < 0 && size.contains { $0 != "0" && $0 != "." } ? "-" + size : size
        }

        static func keys<Key>(_ names: [Swift.String], in reel: Motion.Reel<Key>) throws(Error) -> [Key]? {
            guard !names.isEmpty else { return nil }
            let known = Dictionary(grouping: keys(of: reel)) { Swift.String(describing: $0) }
            return try names.map { name throws(Error) in
                guard let key = known[name]?.first else { throw .part(name) }
                return key
            }
        }

        static func keys<Key>(of reel: Motion.Reel<Key>) -> [Key] {
            var seen: Set<Key> = []
            return reel.parts.map(\.key).filter { seen.insert($0).inserted }
        }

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
            let sheets = proof.sheets.map { ("sheet-" + name + ($0.name.isEmpty ? "" : "-" + $0.name), prints.sheets[$0.name]) }
            let stills = proof.stills.map { (name + "-" + numbered($0), prints.stills[$0]) }
            let pictures = proof.pictures.keys.sorted().map { (name + "-" + $0, prints.pictures[$0]) }
            for case (let print, let bytes?) in sheets + stills + pictures {
                let file = directory + "/" + print + ".png"
                try write(bytes, to: file)
                written.append(file)
            }
            return written
        }

        static func takes<Key>(
            of reel: Motion.Reel<Key>,
            _ request: Request,
            keeping store: Picture::Picture.Store?,
            drawing answer: Picture::Picture.Drawing
        ) async throws(Error) -> [Swift.String] {
            let known = keys(of: reel)
            let named = Dictionary(grouping: known) { Swift.String(describing: $0) }
            let wanted = request.parts.isEmpty ? known : request.parts.compactMap { named[$0]?.first }
            let output = request.output.string
            for name in request.parts where named[name] == nil {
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
                let take: Motion.Take
                do throws(Motion.Reel<Key>.Error) {
                    take = try await reel.take(of: [key], every: request.every, store: store, drawing: answer)
                } catch {
                    throw Error(error)
                }
                let bytes: [Byte]
                do throws(Motion.Take.Error) {
                    bytes = try take.written()
                } catch {
                    throw .take(error)
                }
                try write(bytes, to: file)
                try write([Byte](utf8: drawn ?? ""), to: mark)
                written.append(file)
            }
            return written
        }

        static func replace(_ written: Path) throws(Error) {
            do throws(File.System.Delete.Error) {
                try File(written).delete.existing()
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

        static func path(_ text: Swift.String) throws(Error) -> File.Path {
            do throws(Path.Error) {
                return try File.Path(validating: text)
            } catch {
                throw .path(text)
            }
        }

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
