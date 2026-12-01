public import Motion

extension Film {
    /// A film: a picture and a sound on one clock, drawn at one format. It has no tempo, since a film laid on its
    /// recording has none; a grammar that cuts on beats adds its own.
    public protocol `Protocol` {
        /// The size of the film's frames and the rate they are shown at.
        var format: Motion.Format { get }
    }
}
