#if Command
    import Film_Command
    import Foundation
    import Path
    import Picture
    import Signal
    import Sound_File
    import Synchronization
    import Testing

    @Suite(.scratch) struct `Mix Tests` {
        static func film(sounding: Bool = true) throws -> Film.Cut<Swift.String> {
            let frames = Rate.thirty
            let parts = [("one", 0, 2), ("two", 2, 5)].map { key, from, to in
                Timeline.Layer(
                    Film.Cut<Swift.String>.Drawing(key) { { _ in .empty } },
                    over: frames.start(of: Integer(from))..<frames.start(of: Integer(to))
                )
            }
            let rate = try Rate(300)
            let ticks = (0..<50).map { Float($0) / 100 }
            var film = Film.Cut(Motion.Format(width: 4, height: 4, rate: .thirty), parts: Timeline.Stack(parts))
            if sounding {
                film.sound = { _ throws(Film.Failure) in
                    do throws(Signal<Float>.Error) {
                        return try Signal(rate: rate, channels: [ticks])
                    } catch {
                        throw Film.Failure(error)
                    }
                }
            }
            return film
        }

        @Test(.timeLimit(.minutes(1))) func `a film's sound is written whole, or only its parts`() async throws {
            let directory = Scratch.path()
            let film = try Self.film()
            let whole = try await Film.Command.run(film, Film.Command.Request(.mix, output: try Path(validating: directory)))
            let part = try await Film.Command.run(film, Film.Command.Request(.mix, output: try Path(validating: directory), parts: ["two"]))
            #expect(whole == [directory + "/reel.wav"])
            #expect(part == [directory + "/two.wav"])
            #expect(try Signal<Float>(reading: try Path(validating: whole[0])).count == 50)
            #expect(try Signal<Float>(reading: try Path(validating: part[0])).count == 30)
        }

        @Test(.timeLimit(.minutes(1))) func `no-cache reaches the film's sound, and a run without it leaves the store in use`() async throws {
            // SAFETY: a Mutex, not an actor: it guards only short appends and reads of this record, none across an await; no atomic holds a collection.
            let asked = Mutex<[Bool]>([])
            var film = try Self.film()
            let sound = try #require(film.sound)
            film.sound = { cached async throws(Film.Failure) in
                asked.withLock { $0.append(cached) }
                return try await sound(cached)
            }
            let directory = try Path(validating: Scratch.path())
            _ = try await Film.Command.run(film, Film.Command.Request(.mix, output: directory, uncached: true))
            _ = try await Film.Command.run(film, Film.Command.Request(.mix, output: directory))
            #expect(asked.withLock { $0 } == [false, true])
        }

        @Test(.timeLimit(.minutes(1))) func `a film's measures of its sound are written beside it`() async throws {
            var film = try Self.film()
            film.measures = { sound throws(Film.Failure) in ["samples \(sound.count)", "done"] }
            let directory = Scratch.path()
            let written = try await Film.Command.run(film, Film.Command.Request(.mix, output: try Path(validating: directory)))
            #expect(written == [directory + "/reel.wav", directory + "/reel.txt"])
            #expect(try String(contentsOfFile: written[1], encoding: .utf8) == "samples 50\ndone\n")
        }

        @Test(.timeLimit(.minutes(1))) func `a sound that fails is reported with what failed`() async throws {
            struct Missing: Swift.Error {}
            var film = try Self.film()
            film.sound = { _ throws(Film.Failure) in throw Film.Failure(Missing()) }
            await #expect {
                try await Film.Command.run(film, Film.Command.Request(.mix, output: try Path(validating: Scratch.path())))
            } throws: { error in
                guard let error = error as? Film.Command.Error, case .sound(let failure) = error else { return false }
                return failure == Film.Failure("Missing()")
            }
        }

        @Test(.timeLimit(.minutes(1))) func `measures that fail are reported with what failed`() async throws {
            var film = try Self.film()
            film.measures = { _ throws(Film.Failure) in throw Film.Failure("no level") }
            let request = Film.Command.Request(.mix, output: try Path(validating: Scratch.path()))
            await #expect {
                try await Film.Command.run(film, request)
            } throws: { error in
                guard let error = error as? Film.Command.Error, case .sound(let failure) = error else { return false }
                return failure == Film.Failure("no level")
            }
        }

        @Test(.timeLimit(.minutes(1))) func `a part of no frames has no sound`() async throws {
            var film = try Self.film()
            let end = Rate.thirty.start(of: 5)
            film.parts = Timeline.Stack(film.parts.layers + [Timeline.Layer(Film.Cut<Swift.String>.Drawing("none") { { _ in .empty } }, over: end..<end)])
            let written = try await Film.Command.run(film, Film.Command.Request(.mix, output: try Path(validating: Scratch.path()), parts: ["none"]))
            #expect(try Signal<Float>(reading: try Path(validating: written[0])).count == 0)
        }

        @Test(.timeLimit(.minutes(1))) func `a sound that cannot be written is reported`() async throws {
            let directory = Scratch.path()
            try FileManager.default.createDirectory(atPath: directory + "/reel.wav/full", withIntermediateDirectories: true)
            let film = try Self.film()
            let request = Film.Command.Request(.mix, output: try Path(validating: directory))
            await #expect {
                try await Film.Command.run(film, request)
            } throws: { error in
                guard let error = error as? Film.Command.Error, case .wave(.unwritable) = error else { return false }
                return true
            }
        }

        @Test(.timeLimit(.minutes(1))) func `a silent film has nothing to mix`() async throws {
            let film = try Self.film(sounding: false)
            await #expect(throws: Film.Command.Error.self) {
                try await Film.Command.run(film, Film.Command.Request(.mix, output: try Path(validating: Scratch.path())))
            }
        }
    }
#endif
