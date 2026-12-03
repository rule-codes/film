#if Command
    import Film_Command
    import Path
    import Picture
    import Signal
    import Sound_File
    import Testing

    @Suite(.scratch) struct `Mix Tests` {
        /// Two parts of two and three frames at thirty, with a sound of ten ticks a frame that counts its ticks.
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
                film.sound = { () throws(Film.Failure) in
                    do throws(Signal<Float>.Error) {
                        return try Signal(rate: rate, channels: [ticks])
                    } catch {
                        throw Film.Failure(error)
                    }
                }
            }
            return film
        }

        @Test func `a film's sound is written whole, or only its parts`() async throws {
            let directory = Scratch.path()
            let film = try Self.film()
            let whole = try await Film.Command.run(film, Film.Command.Request(.mix, output: try Path(validating: directory)))
            let part = try await Film.Command.run(film, Film.Command.Request(.mix, output: try Path(validating: directory), parts: ["two"]))
            #expect(whole == [directory + "/reel.wav"])
            #expect(part == [directory + "/two.wav"])
            #expect(try Signal<Float>(reading: try Path(validating: whole[0])).count == 50)
            #expect(try Signal<Float>(reading: try Path(validating: part[0])).count == 30)
        }

        @Test func `a silent film has nothing to mix`() async throws {
            let film = try Self.film(sounding: false)
            await #expect(throws: Film.Command.Error.self) {
                try await Film.Command.run(film, Film.Command.Request(.mix, output: try Path(validating: Scratch.path())))
            }
        }
    }
#endif
