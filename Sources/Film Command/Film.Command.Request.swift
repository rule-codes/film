#if Command
    public import Command
    public import Film
    import Motion
    public import Path
    public import Signal

    extension Film.Command {
        /// What a command was asked to write: the action, the directory it writes into, the parts whose frames
        /// it writes, and for sheets the frames chosen for one sheet and for stills, and how many to a row.
        ///
        /// Frames are counted among the frames of the chosen parts, played one after another: for one part, the
        /// part's own frames; for none, the reel's.
        public struct Request: Sendable, Equatable {
            public var action: Action
            public var output: Path
            public var parts: [Swift.String]
            public var at: [Ordinal]
            public var stills: [Ordinal]
            public var columns: Cardinal
            /// For compare: the movie the reel is set beside, on the left.
            public var reference: Path?
            /// For compare: the time between one pair and the next.
            public var step: Rational
            /// For compare: how many pairs to a sheet.
            public var pairs: Cardinal
            /// For compare: a frame's width on a sheet; its height keeps the reference's shape.
            public var width: Cardinal
            /// For compare: a font file the instants are written in, or nil for no labels.
            public var font: Path?
            /// For sheet: the names of proofs of the whole reel to write.
            public var proofs: [Swift.String]
            /// The keys of the layers to draw, by name; empty for every layer.
            public var layers: [Swift.String]
            /// Whether to draw the reel without any layer.
            public var bare: Bool
            /// Values for the maker of the film, each `<name>=<value>`.
            public var settings: [Swift.String]
            /// A directory drawn frames are kept in and read back from, or nil for the machine's own store
            /// (`Film.Command.store`).
            public var cache: Path?
            /// Whether every frame is drawn and none kept, whatever `cache` says.
            public var uncached: Bool
            /// Whether frames are drawn on the GPU through Metal, where the machine has one.
            public var gpu: Bool
            /// With `gpu`: whether each kernel is run alone and its GPU time reported, slower than drawing for a film.
            public var times: Bool
            /// How large the reel is drawn: 1 at its own size, 0.5 as a draft of half the width and height.
            public var scale: Double
            /// For movie: one frame in this many is drawn and held until the next, counted from each part's first.
            public var every: Cardinal
            /// For movie: a sound file laid under the movie as it is written, or nil for a silent movie.
            public var sound: Path?
            /// For movie with a sound: where in the sound it starts.
            public var offset: Rational
            public var gain: Signal<Float>.Gain
            /// For movie with a sound: how long it takes to rise from silence.
            public var rise: Rational
            /// For movie with a sound: how long it takes to fall to silence at its end.
            public var fall: Rational

            public init(
                _ action: Action = .sheet,
                output: Path = ".",
                parts: [Swift.String] = [],
                at: [Ordinal] = [],
                stills: [Ordinal] = [],
                columns: Cardinal = 5,
                reference: Path? = nil,
                step: Rational = .half,
                pairs: Cardinal = 10,
                width: Cardinal = 480,
                font: Path? = nil,
                proofs: [Swift.String] = [],
                layers: [Swift.String] = [],
                bare: Bool = false,
                settings: [Swift.String] = [],
                cache: Path? = nil,
                uncached: Bool = false,
                gpu: Bool = false,
                times: Bool = false,
                scale: Double = 1,
                every: Cardinal = 1,
                sound: Path? = nil,
                offset: Rational = .zero,
                gain: Signal<Float>.Gain = .unity,
                rise: Rational = .zero,
                fall: Rational = .zero
            ) {
                self.action = action
                self.output = output
                self.parts = parts
                self.at = at
                self.stills = stills
                self.columns = columns
                self.reference = reference
                self.step = step
                self.pairs = pairs
                self.width = width
                self.font = font
                self.proofs = proofs
                self.layers = layers
                self.bare = bare
                self.settings = settings
                self.cache = cache
                self.uncached = uncached
                self.gpu = gpu
                self.times = times
                self.scale = scale
                self.every = every
                self.sound = sound
                self.offset = offset
                self.gain = gain
                self.rise = rise
                self.fall = fall
            }
        }
    }

    extension Film.Command.Request: Command_Primitive::Command.`Protocol` {
        public static var configuration: Command_Primitive::Command.Configuration {
            Command_Primitive::Command.Configuration(
                name: "reel",
                abstract: "Writes proofs of a reel: contact sheets and stills, every frame, its sound, or a movie."
            )
        }

        public static var schema: Command_Primitive::Command.Schema.Definition<Self> {
            Command_Primitive::Command.Schema.Definition<Self> {
                Command_Primitive::Command.Positional(
                    \.action,
                    name: "action",
                    help: .init(abstract: "sheet, frames, take or mix, and where AVFoundation is, movie, compare or review."),
                    transform: Self.action
                )
                Command_Primitive::Command.Positional(
                    \.output,
                    name: "output",
                    help: .init(abstract: "The directory written into."),
                    transform: Self.path
                )
                Command_Primitive::Command.Option.Many(
                    \.parts,
                    name: .long(.literal("part")),
                    help: .init(abstract: "The parts whose frames are written, in this order; commas may join several. For take: each of these the reel has.")
                )
                Command_Primitive::Command.Option(
                    \.at,
                    name: .long(.literal("at")),
                    help: .init(abstract: "For sheet: the frames of one sheet; for movie: the frames it is made of. Commas between frames, a hyphen for a run of them: 0,15,120-210."),
                    transform: Self.frames
                )
                Command_Primitive::Command.Option(
                    \.stills,
                    name: .long(.literal("stills")),
                    help: .init(abstract: "For sheet: the frames written at full size, with commas between."),
                    transform: Self.frames
                )
                Command_Primitive::Command.Option(
                    \.columns,
                    name: .long(.literal("columns")),
                    help: .init(abstract: "For sheet with --at: how many frames to a row.", defaults: "5"),
                    transform: Self.count
                )
                Command_Primitive::Command.Option(
                    \.reference,
                    name: .long(.literal("reference")),
                    help: .init(abstract: "For compare: the movie the reel is set beside; for review: the finished movie."),
                    transform: Self.optionalPath
                )
                Command_Primitive::Command.Option(
                    \.step,
                    name: .long(.literal("step")),
                    help: .init(abstract: "For compare: seconds from one pair to the next.", defaults: "0.5"),
                    transform: Self.seconds
                )
                Command_Primitive::Command.Option(
                    \.pairs,
                    name: .long(.literal("pairs")),
                    help: .init(abstract: "For compare: pairs to a sheet.", defaults: "10"),
                    transform: Self.count
                )
                Command_Primitive::Command.Option(
                    \.width,
                    name: .long(.literal("width")),
                    help: .init(abstract: "For compare: a frame's width on a sheet, in pixels.", defaults: "480"),
                    transform: Self.count
                )
                Command_Primitive::Command.Option(
                    \.font,
                    name: .long(.literal("font")),
                    help: .init(abstract: "For compare: a TrueType or OpenType font file the instants are written in; without it, no labels."),
                    transform: Self.optionalPath
                )
                Command_Primitive::Command.Option.Many(
                    \.proofs,
                    name: .long(.literal("proof")),
                    help: .init(abstract: "For sheet: the proofs of the whole reel to write; commas may join several.")
                )
                Command_Primitive::Command.Option.Many(
                    \.layers,
                    name: .long(.literal("layer")),
                    help: .init(abstract: "The layers to draw, by key, and no other; commas may join several.")
                )
                Command_Primitive::Command.Flag(
                    \.bare,
                    name: .long(.literal("bare")),
                    help: .init(abstract: "Draw the reel without any layer.")
                )
                Command_Primitive::Command.Option.Many(
                    \.settings,
                    name: .long(.literal("set")),
                    help: .init(abstract: "A value for the film's maker, as <name>=<value>; may be given more than once.")
                )
                Command_Primitive::Command.Option(
                    \.cache,
                    name: .long(.literal("cache")),
                    help: .init(
                        abstract: "A directory drawn frames are kept in and read back from by later runs; without it, the machine's own store in its caches, which leaves 20 GB of the disk free."
                    ),
                    transform: Self.optionalPath
                )
                Command_Primitive::Command.Flag(
                    \.uncached,
                    name: .long(.literal("no-cache")),
                    help: .init(abstract: "Draw every frame and keep none, as for timing the drawing itself.")
                )
                Command_Primitive::Command.Flag(
                    \.gpu,
                    name: .long(.literal("gpu")),
                    help: .init(abstract: "Draw frames on the GPU through Metal where the machine has one; what it cannot draw yet is drawn on the CPU, and each kind is named once.")
                )
                Command_Primitive::Command.Flag(
                    \.times,
                    name: .long(.literal("kernel-times")),
                    help: .init(abstract: "With --gpu: run each kernel alone and write how long the GPU spent in each, as kernel-times.tsv; slower than drawing for a film.")
                )
                Command_Primitive::Command.Option(
                    \.scale,
                    name: .long(.literal("scale")),
                    help: .init(abstract: "Draw the reel this many times its size, such as 0.5 for a draft.", defaults: "1"),
                    transform: Self.factor
                )
                Command_Primitive::Command.Option(
                    \.every,
                    name: .long(.literal("every")),
                    help: .init(abstract: "For movie and take: draw one frame in this many and hold it until the next, such as 6 for a draft.", defaults: "1"),
                    transform: Self.count
                )
                Command_Primitive::Command.Option(
                    \.sound,
                    name: .long(.literal("sound")),
                    help: .init(abstract: "For movie: a sound file laid under the movie as it is written, cut where the movie ends."),
                    transform: Self.optionalPath
                )
                Command_Primitive::Command.Option(
                    \.offset,
                    name: .long(.literal("offset")),
                    help: .init(abstract: "For movie with --sound: seconds into the sound where it starts.", defaults: "0"),
                    transform: Self.seconds
                )
                Command_Primitive::Command.Option(
                    \.gain,
                    name: .long(.literal("gain")),
                    help: .init(abstract: "For movie with --sound: the sound's level as a multiple of its own.", defaults: "1"),
                    transform: Self.gain
                )
                Command_Primitive::Command.Option(
                    \.rise,
                    name: .long(.literal("fade-in")),
                    help: .init(abstract: "For movie with --sound: seconds the sound takes to rise from silence.", defaults: "0"),
                    transform: Self.seconds
                )
                Command_Primitive::Command.Option(
                    \.fall,
                    name: .long(.literal("fade-out")),
                    help: .init(abstract: "For movie with --sound: seconds the sound takes to fall to silence at its end.", defaults: "0"),
                    transform: Self.seconds
                )
            }
        }

        /// Parts, proofs and layers joined by commas count as given one by one, a setting needs its `=`,
        /// compare needs a reference, and a sound is for movie alone.
        public mutating func validate() throws(Command_Primitive::Command.Error) {
            parts = parts.flatMap { $0.split(separator: ",").map(Swift.String.init) }
            proofs = proofs.flatMap { $0.split(separator: ",").map(Swift.String.init) }
            layers = layers.flatMap { $0.split(separator: ",").map(Swift.String.init) }
            if let setting = settings.first(where: { !$0.contains("=") }) {
                throw .validationFailed(reason: "no setting \(setting): <name>=<value>")
            }
            #if canImport(AVFoundation)
                if action == .compare, reference == nil { throw .validationFailed(reason: "compare needs --reference") }
                if action == .review, reference == nil { throw .validationFailed(reason: "review needs --reference, the finished movie") }
                let sounding = action == .movie
            #else
                let sounding = false
            #endif
            if sound != nil, !sounding { throw .validationFailed(reason: "--sound is for movie") }
            if times, !gpu { throw .validationFailed(reason: "--kernel-times is for --gpu") }
        }

        /// A request is read and not run: `Film.Command.run(_:_:)` acts on it with a cut.
        public mutating func run() async throws(Command_Primitive::Command.Error) {}
    }

    extension Film.Command.Request {
        /// The value given for a name with `--set <name>=<value>`, the last one when given more than once, or nil.
        public func value(_ name: Swift.String) -> Swift.String? {
            settings.last { $0.hasPrefix(name + "=") }.map { Swift.String($0.dropFirst(name.count + 1)) }
        }

        /// A request read from a command line's arguments, without the executable's name.
        public static func parse(_ arguments: [Swift.String]) throws(Command_Primitive::Command.Error) -> Self {
            try Command_Primitive::Command.parse(Self.self, from: arguments, initial: Self())
        }

        /// The help a command prints when asked with `--help`.
        public static var help: Swift.String {
            var text = ""
            Command_Primitive::Command.Help<Self>().serialize(schema, into: &text)
            return text
        }

        @Sendable static func action(_ text: Swift.String) throws(Command_Primitive::Command.Error) -> Film.Command.Action {
            guard let action = Film.Command.Action(rawValue: text) else { throw .validationFailed(reason: "no action \(text)") }
            return action
        }

        @Sendable static func frames(_ text: Swift.String) throws(Command_Primitive::Command.Error) -> [Ordinal] {
            var frames: [Ordinal] = []
            for item in text.split(separator: ",") {
                let ends = item.split(separator: "-", omittingEmptySubsequences: false)
                guard ends.count <= 2, let first = ends.first.flatMap({ UInt($0) }), let last = ends.last.flatMap({ UInt($0) }), first <= last else {
                    throw .validationFailed(reason: "no frame \(item)")
                }
                frames += (first...last).map { Ordinal($0) }
            }
            return frames
        }

        /// Seconds written as a whole number, a decimal or a fraction, never below zero, as `Rational.init?(_:)`
        /// reads them: `1`, `0.5`, `1001/30000`.
        @Sendable static func seconds(_ text: Swift.String) throws(Command_Primitive::Command.Error) -> Rational {
            guard let seconds = Rational(text), seconds >= .zero else { throw .validationFailed(reason: "no seconds \(text)") }
            return seconds
        }

        /// A scale: a decimal number above zero, such as `0.5`.
        @Sendable static func factor(_ text: Swift.String) throws(Command_Primitive::Command.Error) -> Double {
            guard let factor = Double(text), factor > 0, factor.isFinite else { throw .validationFailed(reason: "no scale \(text)") }
            return factor
        }

        @Sendable static func gain(_ text: Swift.String) throws(Command_Primitive::Command.Error) -> Signal<Float>.Gain {
            guard let gain = Float(text), gain.isFinite, gain >= 0 else { throw .validationFailed(reason: "no gain \(text)") }
            return Signal<Float>.Gain(gain)
        }

        @Sendable static func count(_ text: Swift.String) throws(Command_Primitive::Command.Error) -> Cardinal {
            guard let count = UInt(text), count > 0 else { throw .validationFailed(reason: "no count \(text)") }
            return Cardinal(count)
        }

        @Sendable static func path(_ text: Swift.String) throws(Command_Primitive::Command.Error) -> Path {
            do throws(Path.Error) {
                return try Path(validating: text)
            } catch {
                throw .validationFailed(reason: "no path \(text)")
            }
        }

        @Sendable static func optionalPath(_ text: Swift.String) throws(Command_Primitive::Command.Error) -> Path? {
            try path(text)
        }
    }
#endif
