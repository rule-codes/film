public import Motion_Reel
public import Picture

extension Film.Cut {
    public struct Drawing: Sendable {
        public var key: Key
        public var building: @Sendable () throws(Typesetting.Error) -> @Sendable (Motion.Reel<Key>.Frame, Picture::Picture.Kept) throws(Typesetting.Error) -> Picture::Picture

        public init(
            keeping key: Key,
            building: @escaping @Sendable () throws(Typesetting.Error) -> @Sendable (Motion.Reel<Key>.Frame, Picture::Picture.Kept) throws(Typesetting.Error) -> Picture::Picture
        ) {
            self.key = key
            self.building = building
        }

        public init(
            _ key: Key,
            building: @escaping @Sendable () throws(Typesetting.Error) -> @Sendable (Motion.Reel<Key>.Frame) -> Picture::Picture
        ) {
            self.init(keeping: key) { () throws(Typesetting.Error) in
                let picture = try building()
                return { frame, _ in picture(frame) }
            }
        }
    }
}
