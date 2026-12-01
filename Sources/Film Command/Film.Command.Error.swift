#if Command
    public import Command
    public import Film
    public import File_System
    public import Motion
    #if canImport(AVFoundation)
        public import Motion_Encoding
    #endif
    public import Motion_Picture
    public import Motion_Reel
    public import Picture_PNG
    public import Signal
    public import Sound_File

    extension Film.Command {
        /// Why a command wrote nothing more.
        public enum Error: Swift.Error, Sendable {
            /// The arguments could not be read.
            case arguments(Command_Primitive::Command.Error)

            /// The reel has no part of that name.
            case part(Swift.String)

            /// The reel has no layer of that name.
            case layer(Swift.String)

            /// The film has no proof of the whole reel of that name.
            case proof(Swift.String)

            /// A sheet or still asked for a frame beyond the frames written.
            case outside(Ordinal)

            /// The part of that name could not be built: its words did not set.
            case building(Swift.String, Typesetting.Error)

            /// The frames were not drawn.
            case frames(Motion.Hosting.Picture.Frames.Error)

            /// A sheet's tiles could not be laid out.
            case sheet(Raster<Picture::Picture.Pixel>.Error)

            /// A picture could not be made a PNG image.
            case png(W3C.PNG.Image.Error)

            case take(Motion.Take.Error)

            /// The film has no sound to mix.
            case silent

            /// The film's sound could not be made, and why.
            case sound(any Swift.Error)

            /// The sound mixed could not be cut to the parts asked for.
            case cut(Signal<Float>.Error)

            /// The sound mixed could not be written.
            case wave(Sound.File.Error)

            /// A path written to is not a path.
            case path(Swift.String)

            /// The directory written into could not be made.
            case directory(File.System.Create.Directory.Error)

            /// A file could not be written.
            case write(File.System.Write.Atomic.Error)

            /// A movie already there could not be removed.
            case delete(File.System.Delete.Error)

            #if canImport(AVFoundation)
                /// A movie could not be written or read.
                case movie(Motion.Encoding.Error)
            #endif

            /// A sheet of pairs could not be made.
            case pairs(Motion.Pairs.Error)

            /// The font file could not be read.
            case font(File.System.Read.Full.Error)
        }
    }

    extension Film.Command.Error {
        /// A reel's failure as a command's.
        public init<Key>(_ error: Motion.Reel<Key>.Error) {
            switch error {
            case .building(let key, let failure): self = .building(Swift.String(describing: key), failure)

            case .outside(let frame): self = .outside(frame)

            case .frames(let failure): self = .frames(failure)

            case .sheet(let failure): self = .sheet(failure)

            case .png(let failure): self = .png(failure)

            case .take(let failure): self = .take(failure)
            }
        }
    }
#endif
