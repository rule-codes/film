public import Motion_Reel

extension Film.Cut {
    public struct Proofs: Sendable {
        public var parts: [Key: Motion.Reel<Key>.Proof]
        public var reel: [Swift.String: Motion.Reel<Key>.Proof]

        public init(parts: [Key: Motion.Reel<Key>.Proof] = [:], reel: [Swift.String: Motion.Reel<Key>.Proof] = [:]) {
            self.parts = parts
            self.reel = reel
        }
    }
}

extension Film.Cut.Proofs: Swift.Equatable where Key: Swift.Equatable {}
