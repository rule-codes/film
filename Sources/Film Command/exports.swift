#if Command
    @_exported public import Film
    @_exported public import Motion
    @_exported public import Motion_Reel
    @_exported public import Picture
    @_exported public import Timeline
    #if canImport(AVFoundation)
        @_exported public import Motion_AVFoundation
    #endif
#endif
