public import Motion
public import Motion_Reel
public import Picture
public import Signal
public import Timeline

extension Film {
    /// A film laid in time: its format, the colour of its ground, its parts as a `Timeline.Stack` and the layers
    /// over them as a second stack, its proofs, and its sound. The parts are played one after another; a layer
    /// draws over every frame whose center falls in its lifetime.
    ///
    /// Instants are seconds from the film's start, exact. `reel` is the film as a `Motion.Reel`, and `cuts` the
    /// instants where one part gives way to the next.
    public struct Cut<Key: Hashable & Sendable>: Film.`Protocol`, Sendable {
        public var format: Motion.Format

        /// The colour under every part.
        public var ground: Picture::Picture.Color

        /// The parts, each laid over its lifetime, in the order they are played.
        public var parts: Timeline.Stack<Drawing>

        /// What lies over the parts, each over its own lifetime, drawn in this order.
        public var layers: Timeline.Stack<Drawing>

        public var proofs: Proofs

        /// The film's sound from its first frame to its last, made when it is asked for; nil for a silent film.
        public var sound: (@Sendable () throws(Film.Failure) -> Signal<Float>)?

        /// The music before and after it gives way under the voice, made when a review asks; nil where nothing
        /// ducks.
        public var ducked: (@Sendable () throws(Film.Failure) -> (open: Signal<Float>, ducked: Signal<Float>))?

        /// Lines only the film's maker can measure of its sound as it is heard, the mix given: a review writes
        /// them after its own, and a mix beside its sound; nil where there are none.
        public var measures: (@Sendable (Signal<Float>) async throws(Film.Failure) -> [Swift.String])?

        public init(
            _ format: Motion.Format,
            over ground: Picture::Picture.Color = .black,
            parts: Timeline.Stack<Drawing>,
            layers: Timeline.Stack<Drawing> = Timeline.Stack(),
            proofs: Proofs = Proofs(),
            sound: (@Sendable () throws(Film.Failure) -> Signal<Float>)? = nil,
            ducked: (@Sendable () throws(Film.Failure) -> (open: Signal<Float>, ducked: Signal<Float>))? = nil,
            measures: (@Sendable (Signal<Float>) async throws(Film.Failure) -> [Swift.String])? = nil
        ) {
            self.format = format
            self.ground = ground
            self.parts = parts
            self.layers = layers
            self.proofs = proofs
            self.sound = sound
            self.ducked = ducked
            self.measures = measures
        }
    }
}

extension Film.Cut {
    /// The cut as a reel: each part, in the order of the stack, lasts the frames between its lifetime's ends
    /// snapped to the format's rate, `rate.index(at:)` of each, so parts that meet still meet on a frame; each
    /// layer is laid over its own lifetime. The parts are played one after another from the reel's start, so a
    /// gap between two parts, or an overlap, is not kept, and a part that snaps to no frames shows nowhere.
    public var reel: Motion.Reel<Key> {
        let rate = format.rate
        return Motion.Reel(
            format,
            over: ground,
            parts: parts.snapped(to: rate).layers.map { part in
                let frames = rate.index(at: part.lifetime.upperBound) - rate.index(at: part.lifetime.lowerBound)
                return Motion.Reel<Key>.Part(
                    keeping: part.content.key,
                    frames: Cardinal(UInt(Swift.max(frames.exactly(Int.self) ?? 0, 0))),
                    building: part.content.building
                )
            },
            layers: layers.layers.map { layer in
                Motion.Reel<Key>.Layer(keeping: layer.content.key, over: layer.lifetime, building: layer.content.building)
            }
        )
    }

    /// The instants where one part gives way to the next: the start of every part after the first, in seconds
    /// from the film's start, exact.
    public var cuts: [Rational] {
        parts.layers.dropFirst().map(\.lifetime.lowerBound)
    }
}
