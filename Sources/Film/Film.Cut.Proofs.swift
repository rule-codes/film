public import Motion_Reel

extension Film.Cut {
    /// What to print of a cut: proofs of its parts by key, used in place of their overviews, and proofs of the
    /// whole reel by name, whose frames are counted from the reel's start: of a layer's span, say, through
    /// `Motion.Reel.positions(ofLayer:)`.
    public struct Proofs: Sendable {
        public var parts: [Key: Motion.Reel<Key>.Proof]
        public var reel: [Swift.String: Motion.Reel<Key>.Proof]

        public init(parts: [Key: Motion.Reel<Key>.Proof] = [:], reel: [Swift.String: Motion.Reel<Key>.Proof] = [:]) {
            self.parts = parts
            self.reel = reel
        }
    }
}
