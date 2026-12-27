#if Command
    public import Command
    public import Film
    public import File_System
    public import Motion
    #if canImport(AVFoundation)
        public import ITU_R_BS_1770_Signal
        public import Motion_AVFoundation
    #endif
    public import Motion_Picture
    public import Motion_Reel
    public import Picture_PNG
    public import Signal
    public import Sound_File

    extension Film.Command {
        public enum Error: Swift.Error, Sendable {
            case arguments(Command::Command.Error)

            case part(Swift.String)

            case layer(Swift.String)

            case proof(Swift.String)

            case outside(Ordinal)

            case length(Cardinal.Error)

            case building(Swift.String, Typesetting.Error)

            case frames(Motion.Hosting.Picture.Frames.Error)

            case sheet(Raster<Picture::Picture.Pixel>.Error)

            case png(W3C.PNG.Image.Error)

            case take(Motion.Take.Error)

            case silent

            case sound(Film.Failure)

            case rate(Rate.Error)

            case channel(Signal<Float>.Error)

            #if canImport(AVFoundation)
                case loudness(ITU.R.BS.`1770`.Error)
            #endif

            case cut(Signal<Float>.Error)

            case wave(Sound.File.Error)

            case path(Swift.String)

            case directory(File.System.Create.Directory.Error)

            case write(File.System.Write.Atomic.Error)

            case delete(File.System.Delete.Error)

            #if canImport(AVFoundation)
                case movie(Motion.Encoding.Error)
            #endif

            case pairs(Motion.Pairs.Error)

            case font(File.System.Read.Full.Error)
        }
    }

    extension Film.Command.Error {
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

    extension Film.Command.Error: Swift.Equatable {}
#endif
