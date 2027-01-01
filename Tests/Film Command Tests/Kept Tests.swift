#if Command
    import Byte
    import File_Cache
    import Foundation
    import Path
    import Signal
    import Sound_File
    import Standard_Library_Extensions_Test_Support
    import Synchronization
    import Testing

    @testable import Film_Command

    @Suite(.scratch) struct `Kept Tests` {
        struct Score: Sendable {
            var cues: [Double]
            var voice: [Float]
        }

        static func edition(_ digit: Character) throws -> File.Cache.Edition {
            try #require(File.Cache.Edition(hex: Swift.String(repeating: digit, count: 64)))
        }

        static func mixed(
            _ score: Score,
            edition: File.Cache.Edition?,
            in cache: Swift.String,
            uncached: Bool = false
        ) async throws -> (made: Int, sound: Signal<Float>) {
            // SAFETY: a Mutex, not an actor: it guards only the count of this one run, none across an await.
            let made = Mutex(0)
            var film = try `Mix Tests`.film()
            film.sound = { _ async throws(Film.Failure) in
                made.withLock { $0 += 1 }
                do {
                    return try Signal(rate: try Rate(300), channels: [score.cues.map { Float($0) } + score.voice])
                } catch {
                    throw Film.Failure(error)
                }
            }
            film.origin = { () async throws(Film.Failure) in Film.Origin(edition, of: score) }
            var request = Film.Command.Request(.mix, output: try Path(validating: Scratch.path()), uncached: uncached)
            request.cache = try Path(validating: cache)
            let written = try await Film.Command.run(film, request)
            return (made.withLock { $0 }, try Signal<Float>(reading: try Path(validating: try #require(written.first))))
        }

        @Test(.hang) func `a second mix of an unchanged film reads its result and asks for no sound`() async throws {
            let (cache, score) = (Scratch.path(), Score(cues: [0.5, 0.25], voice: [0.125]))
            let first = try await Self.mixed(score, edition: try Self.edition("a"), in: cache)
            let again = try await Self.mixed(score, edition: try Self.edition("a"), in: cache)
            #expect(first.made == 1 && again.made == 0)
            #expect(again.sound == first.sound)
            #expect(try await Self.mixed(score, edition: try Self.edition("a"), in: cache, uncached: true).made == 1)
        }

        @Test(.hang) func `a changed cue, another voice and other code each make the mix again`() async throws {
            let (cache, score) = (Scratch.path(), Score(cues: [0.5, 0.25], voice: [0.125]))
            _ = try await Self.mixed(score, edition: try Self.edition("a"), in: cache)
            var changed = score
            changed.cues[1] = 0.75
            let other = try await Self.mixed(changed, edition: try Self.edition("a"), in: cache)
            #expect(other.made == 1)
            #expect(try other.sound.channel(0)[1] == 0.75)
            changed = score
            changed.voice = [0]
            #expect(try await Self.mixed(changed, edition: try Self.edition("a"), in: cache).made == 1)
            #expect(try await Self.mixed(score, edition: try Self.edition("b"), in: cache).made == 1)
            #expect(try await Self.mixed(score, edition: try Self.edition("a"), in: cache).made == 0)
        }

        @Test(.hang) func `a mix that no edition answers for is made each time and not kept`() async throws {
            let (cache, score) = (Scratch.path(), Score(cues: [0.5], voice: []))
            for _ in 0..<2 { #expect(try await Self.mixed(score, edition: nil, in: cache).made == 1) }
            #expect(!FileManager.default.fileExists(atPath: cache))
        }

        @Test(.hang) func `a pair of sounds is kept as one, and is made again where another number of sounds was kept`() async throws {
            let store = File.Cache(try File.Directory(validating: Scratch.path()))
            var film = try `Mix Tests`.film()
            let edition = try Self.edition("a")
            film.origin = { () async throws(Film.Failure) in Film.Origin(edition, of: 1) }
            let (open, ducked) = (try Signal<Float>(rate: try Rate(300), channels: [[1]]), try Signal<Float>(rate: try Rate(300), channels: [[2], [3]]))
            func pair(_ made: (Signal<Float>, Signal<Float>)?) async throws -> [Signal<Float>] {
                let pair = try await film.kept("ducked", in: store, reading: { $0.count == 2 ? ($0[0], $0[1]) : nil }, writing: { [$0.0, $0.1] }) { () async throws(Film.Failure) in
                    guard let made else { throw Film.Failure("made again") }
                    return made
                }
                return [pair.0, pair.1]
            }
            _ = try await film.kept("ducked", in: store, reading: \.first, writing: { [$0] }) { () async throws(Film.Failure) in open }
            await #expect(throws: Film.Failure("made again")) { try await pair(nil) }
            #expect(try await pair((open, ducked)) == [open, ducked])
            #expect(try await pair(nil) == [open, ducked])
        }

        @Test(.hang) func `a store that cannot keep changes nothing that is heard`() async throws {
            let file = Scratch.path()
            try Data([1]).write(to: URL(fileURLWithPath: file))
            let score = Score(cues: [0.5], voice: [])
            for _ in 0..<2 {
                let mixed = try await Self.mixed(score, edition: try Self.edition("a"), in: file)
                #expect(mixed.made == 1)
                #expect(try mixed.sound.channel(0) == [0.5])
            }
        }

        @Test func `signals are read back from their bytes as they were, and other bytes are refused`() throws {
            let signals = [
                try Signal<Float>(rate: try Rate(44_100), channels: [[0.5, -0.0, 10], [.pi, 1, 2]]),
                try Signal<Float>(rate: try Rate(30_000, per: 1_001), channels: [[10]]),
            ]
            let bytes = Film.Command.bytes(signals)
            #expect(Film.Command.signals(bytes) == signals)
            #expect(Film.Command.signals([]) == nil)
            #expect(Film.Command.signals(Array(bytes.dropLast())) == nil)
            #expect(Film.Command.signals(bytes + bytes.prefix(1)) == nil)
            #expect(Film.Command.signals([Byte](utf8: "1 1 0\n"))?.map(\.samples) == [[]])
            #expect(Film.Command.signals([Byte](utf8: "0 1 0\n")) == nil)
            #expect(Film.Command.signals([Byte](utf8: "1 1 -1\n")) == nil)
        }

        @Test func `what cannot be described has no origin`() throws {
            #expect(Film.Origin(try Self.edition("a"), of: { 1 }) == nil)
            #expect(Film.Origin(try Self.edition("a"), of: (1, [2.0])) == Film.Origin(try Self.edition("a"), of: (1, [2.0])))
            #expect(Film.Origin(try Self.edition("a"), of: (1, [2.0])) != Film.Origin(try Self.edition("a"), of: (1, [3.0])))
        }
    }
#endif
