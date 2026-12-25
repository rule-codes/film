#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Command
    import Film
    import Film_Command
    import Motion
    import Motion_Reel
    import Path
    import Picture
    import Testing
    import Timeline

    extension Allocations {
        typealias CommandCut = Film.Cut<Swift.String>

        static let commandCut = CommandCut(
            Motion.Format(width: 4, height: 4, rate: .thirty),
            parts: Timeline.Stack([Timeline.Layer(CommandCut.Drawing("one") { { _ in .empty } }, over: Rate.thirty.start(of: 0)..<Rate.thirty.start(of: 2))])
        )

        static let commandOutput: Path = "/tmp/film-allocations"

        @Test
        func `Request init`() {
            Self.record(
                "Film.Command.Request.init(_:output:parts:at:stills:columns:reference:step:pairs:width:font:proofs:layers:bare:settings:cache:uncached:gpu:times:contexts:scale:every:sound:offset:gain:rise:fall:)",
                expected: 7
            ) {
                Benchmark.consume(Film.Command.Request())
            }
        }

        @Test
        func `Request parse`() {
            Self.record("Film.Command.Request.parse(_:)", expected: 71) {
                do throws(Command::Command.Error) { Benchmark.consume(try Film.Command.Request.parse(["frames", "out"])) } catch { Benchmark.consume(error) }
            }
        }

        @Test
        func `Request schema`() {
            Self.record("Film.Command.Request.schema", expected: 0) {
                Benchmark.consume(Film.Command.Request.schema)
            }
        }

        @Test
        func `Request help`() {
            Self.record("Film.Command.Request.help", expected: 0) {
                Benchmark.consume(Film.Command.Request.help)
            }
        }

        @Test
        func `Request run`() {
            var request = Film.Command.Request()
            Self.record("Film.Command.Request.run()", expected: 1) {
                do throws(Command::Command.Error) { Benchmark.consume(try await request.run()) } catch { Benchmark.consume(error) }
            }
        }

        @Test
        func `Error of a reel error`() {
            Self.record("Film.Command.Error.init(_:)", expected: 0) {
                Benchmark.consume(Film.Command.Error(Motion.Reel<Swift.Int>.Error.outside(0)))
            }
        }

        @Test
        func `Run a cut`() {
            let request = Film.Command.Request(.take, output: Self.commandOutput, uncached: true)
            Self.record("Film.Command.run(_:_:)", expected: 700) {
                do throws(Film.Command.Error) { Benchmark.consume(try await Film.Command.run(Self.commandCut, request)) } catch { Benchmark.consume(error) }
            }
        }
    }
#endif
