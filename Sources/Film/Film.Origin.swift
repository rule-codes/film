public import Byte
public import File_Cache
import Fingerprint

extension Film {
    public struct Origin: Sendable, Hashable {
        public let edition: File.Cache.Edition
        public let bytes: [Byte]

        public init(_ edition: File.Cache.Edition, bytes: [Byte]) {
            self.edition = edition
            self.bytes = bytes
        }
    }
}

extension Film.Origin {
    public init?(_ edition: File.Cache.Edition?, of subject: some Any) {
        guard let edition, let bytes = Fingerprint.bytes(of: subject) else { return nil }
        self.init(edition, bytes: bytes.map(Byte.init(bitPattern:)))
    }
}
