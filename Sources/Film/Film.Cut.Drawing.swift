public import Motion_Reel
public import Picture

extension Film.Cut {
    /// What draws a part or a layer of a cut: its key, by which it is named, and what builds its picture of a
    /// frame. The building is called the first time a frame of it is drawn, once for whoever draws, as a reel's
    /// part's is, and is lent what is kept from one frame to the next.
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

        /// A drawing that keeps nothing from one frame to the next.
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
