public import Motion
public import Motion_Reel
public import Picture
public import Signal
public import Timeline

extension Film {
    public struct Cut<Key: Hashable & Sendable>: Film.`Protocol`, Sendable {
        public var format: Motion.Format

        public var ground: Picture::Picture.Color

        public var parts: Timeline.Stack<Drawing>

        public var layers: Timeline.Stack<Drawing>

        public var proofs: Proofs

        public var sound: (@Sendable (_ cached: Bool) async throws(Film.Failure) -> Signal<Float>)?

        public var ducked: (@Sendable (_ cached: Bool) async throws(Film.Failure) -> (open: Signal<Float>, ducked: Signal<Float>))?

        public var origin: (@Sendable () async throws(Film.Failure) -> Film.Origin?)?

        public var measures: (@Sendable (Signal<Float>) async throws(Film.Failure) -> [Swift.String])?

        public init(
            _ format: Motion.Format,
            over ground: Picture::Picture.Color = .black,
            parts: Timeline.Stack<Drawing>,
            layers: Timeline.Stack<Drawing> = Timeline.Stack(),
            proofs: Proofs = Proofs(),
            sound: (@Sendable (_ cached: Bool) async throws(Film.Failure) -> Signal<Float>)? = nil,
            ducked: (@Sendable (_ cached: Bool) async throws(Film.Failure) -> (open: Signal<Float>, ducked: Signal<Float>))? = nil,
            origin: (@Sendable () async throws(Film.Failure) -> Film.Origin?)? = nil,
            measures: (@Sendable (Signal<Float>) async throws(Film.Failure) -> [Swift.String])? = nil
        ) {
            self.format = format
            self.ground = ground
            self.parts = parts
            self.layers = layers
            self.proofs = proofs
            self.sound = sound
            self.ducked = ducked
            self.origin = origin
            self.measures = measures
        }
    }
}

extension Film.Cut {
    public var reel: Motion.Reel<Key> {
        let rate = format.rate
        return Motion.Reel(
            format,
            over: ground,
            parts: parts.snapped(to: rate).layers.map { part in
                let frames = rate.index(at: part.lifetime.upperBound) - rate.index(at: part.lifetime.lowerBound)
                return Motion.Reel<Key>.Part(
                    keeping: part.content.key,
                    frames: Cardinal(frames.clamped(UInt.self)),
                    building: part.content.building
                )
            },
            layers: layers.layers.map { layer in
                Motion.Reel<Key>.Layer(keeping: layer.content.key, over: layer.lifetime, building: layer.content.building)
            }
        )
    }

    @inlinable
    public var cuts: [Rational] {
        parts.layers.dropFirst().map { $0.lifetime.lowerBound }
    }
}
