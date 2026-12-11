extension Film {
    public struct Failure: Swift.Error, Sendable, Hashable, CustomStringConvertible {
        public var description: Swift.String

        public init(_ description: Swift.String) {
            self.description = description
        }

        public init(_ error: some Swift.Error) {
            self.init(Swift.String(describing: error))
        }
    }
}
