#if Command && canImport(AVFoundation)
    import Motion
    import Motion_Picture

    extension Film.Command {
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
