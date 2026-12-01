#if Command
    public import Film

    extension Film.Command {
        /// What a command writes of a reel.
        public enum Action: Swift.String, Sendable, Hashable, CaseIterable {
            /// Contact sheets and stills, as PNGs.
            case sheet

            /// Every frame as a PNG, numbered from zero.
            case frames

            case take

            /// The film's sound, as a WAVE file.
            case mix

            #if canImport(AVFoundation)
                /// Every frame as an H.264 MP4.
                case movie

                /// Sheets of a reference movie and the reel drawn directly, side by side at the same instants, as PNGs.
                case compare

                /// A finished movie's review sheet: a frame of every scene, strips across every cut and around every
                /// frame whose motion jumps, and its mix measured, beside the movie as `review.txt` and PNGs.
                case review
            #endif
        }
    }
#endif
