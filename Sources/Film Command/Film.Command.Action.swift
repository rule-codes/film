#if Command
    public import Film

    extension Film.Command {
        public enum Action: Swift.String, Sendable, Hashable, CaseIterable {
            case sheet

            case frames

            case take

            case mix

            #if canImport(AVFoundation)
                case movie

                case compare

                case review
            #endif
        }
    }
#endif
