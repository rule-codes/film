extension Film {
    /// Why a film's maker could not make what was asked of it: its sound, the music under the voice, or the lines
    /// it measures. A film only reports the failure, so it keeps the maker's error as the error describes itself.
    public struct Failure: Swift.Error, Sendable, Hashable, CustomStringConvertible {
        public var description: Swift.String

        public init(_ description: Swift.String) {
            self.description = description
        }

        /// The failure of the maker's own error, as `String(describing:)` gives it.
        public init(_ error: some Swift.Error) {
            self.init(Swift.String(describing: error))
        }
    }
}
