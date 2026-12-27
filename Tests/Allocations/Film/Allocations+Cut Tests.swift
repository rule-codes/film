#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Film
    import Motion
    import Motion_Reel
    import Picture
    import Testing
    import Timeline

    extension Allocations {
        typealias FilmCut = Film.Cut<Swift.String>

        static let filmFormat = Motion.Format(width: 4, height: 4, rate: .thirty)

        static let filmDrawing = FilmCut.Drawing("one") { { _ in .empty } }

        static let filmCuts: Timeline.Series = {
            do throws(Timeline.Series.Error) {
                return try Timeline.Series(ordered: [0, 1, 2])
            } catch {
                fatalError("\(error)")
            }
        }()

        static let filmParts: Timeline.Stack<FilmCut.Drawing> = {
            do throws(Timeline.Stack<FilmCut.Drawing>.Error) {
                return try Timeline.Stack.sequence([Self.filmDrawing, Self.filmDrawing], cuts: Self.filmCuts)
            } catch {
                fatalError("\(error)")
            }
        }()

        static let filmCut = FilmCut(Self.filmFormat, parts: Self.filmParts)

        private struct FilmError: Swift.Error {}

        @Test
        func `Cut init`() {
            Self.record("Film.Cut.init(_:over:parts:layers:proofs:sound:ducked:measures:)", expected: 0) {
                Benchmark.consume(FilmCut(Self.filmFormat, parts: Self.filmParts))
            }
        }

        @Test
        func `Cut cuts`() {
            Self.record("Film.Cut.cuts", expected: 1) {
                Benchmark.consume(Self.filmCut.cuts)
            }
        }

        @Test
        func `Cut reel`() {
            Self.record("Film.Cut.reel", expected: 315) {
                Benchmark.consume(Self.filmCut.reel)
            }
        }

        @Test
        func `Drawing init`() {
            Self.record("Film.Cut.Drawing.init(_:building:)", expected: 1) {
                Benchmark.consume(FilmCut.Drawing("one") { { _ in .empty } })
            }
        }

        @Test
        func `Drawing init keeping`() {
            Self.record("Film.Cut.Drawing.init(keeping:building:)", expected: 0) {
                Benchmark.consume(FilmCut.Drawing(keeping: "one") { { _, _ in .empty } })
            }
        }

        @Test
        func `Failure init of an error`() {
            Self.record("Film.Failure.init(_:)", expected: 6) {
                Benchmark.consume(Film.Failure(FilmError()))
            }
        }

        @Test
        func `Failure init of any error describes it by reflection`() {
            // CEILING: Swift.String(describing:) reflects on an error that states no description of its own.
            Self.record("Film.Failure.init(_: some Swift.Error)", expected: 7) {
                Benchmark.consume(Film.Failure(Swift.CancellationError()))
            }
        }
    }
#endif
