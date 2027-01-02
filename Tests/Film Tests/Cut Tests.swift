import Film
import Film_Test_Support
import Motion
import Motion_Reel
import Picture
import Testing
import Timeline

@Suite
struct `Cut Tests` {
    typealias Cut = Film.Cut<Swift.String>

    static let format = Motion.Format(width: 4, height: 4, rate: .thirty)

    static func ratio(_ numerator: Int, _ denominator: Int) -> Rational {
        do throws(Rational.Error) {
            return try Rational(numerator: numerator, denominator: denominator)
        } catch {
            return .zero
        }
    }

    static func drawing(_ key: Swift.String) -> Cut.Drawing {
        Cut.Drawing(key) { { _ in .empty } }
    }

    @Test func `a cut keeps the law of a film`() throws {
        #expect(Film.Laws.format(of: try Self.cut()))
    }

    static func cut() throws -> Cut {
        try Cut(
            format,
            parts: Timeline.Stack.sequence(
                ["one", "none", "two"].map(drawing),
                cuts: Timeline.Series(ordered: [0, Self.ratio(1, 10), Self.ratio(1, 10), Self.ratio(1, 4)])
            ),
            layers: Timeline.Stack([Timeline.Layer(drawing("over"), over: Self.ratio(1, 30)..<Self.ratio(1, 10))])
        )
    }

    @Test func `a part lasts the frames between its snapped ends`() throws {
        let reel = try Self.cut().reel
        #expect(reel.parts.map(\.key) == ["one", "none", "two"])
        #expect(reel.parts.map(\.frames) == [3, 0, 5])
        #expect(try reel.frames == 8)
        #expect(reel.format == Self.format)
    }

    @Test func `a part of more frames than a count holds has the largest count`() {
        let layer = Timeline.Layer(Self.drawing("endless"), over: 0..<Rate.thirty.start(of: 36_893_488_147_419_103_232))
        #expect(Cut(Self.format, parts: Timeline.Stack([layer])).reel.parts.map(\.frames) == [Cardinal(UInt.max)])
    }

    @Test func `a part of no frames shows nowhere`() throws {
        let reel = try Self.cut().reel
        #expect(reel.positions(of: ["none"]).isEmpty)
        #expect(reel.place(of: 3)?.key == "two")
    }

    @Test func `the layers keep their lifetimes`() throws {
        let reel = try Self.cut().reel
        #expect(reel.layers.map(\.key) == ["over"])
        #expect(reel.layers.map(\.lifetime) == [Self.ratio(1, 30)..<Self.ratio(1, 10)])
        #expect(reel.positions(ofLayer: "over") == [1, 2])
    }

    @Test func `the cuts are the starts of the parts after the first, exact`() throws {
        #expect(try Self.cut().cuts == [Self.ratio(1, 10), Self.ratio(1, 10)])
    }
}
