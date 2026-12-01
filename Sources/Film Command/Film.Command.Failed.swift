#if Command && canImport(AVFoundation)
    import Motion
    import Motion_Picture

    extension Film.Command {
        /// The first reason a frame of a movie was not drawn, kept while the encoder asks for frames that cannot
        /// throw, so the movie's failure names it rather than only the frame that was missing.
        actor Failed {
            var first: Motion.Hosting.Picture.Frames.Error?
        }
    }

    extension Film.Command.Failed {
        func record(_ failure: Motion.Hosting.Picture.Frames.Error) {
            first = first ?? failure
        }
    }
#endif
