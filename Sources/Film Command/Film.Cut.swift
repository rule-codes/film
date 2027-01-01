#if Command
    import Byte
    import File_Cache
    import Film
    import Signal

    extension Film.Cut {
        func kept<Sound>(
            _ name: Swift.String,
            in store: File.Cache?,
            reading read: ([Signal<Float>]) -> Sound?,
            writing write: (Sound) -> [Signal<Float>],
            making make: () async throws(Film.Failure) -> Sound
        ) async throws(Film.Failure) -> Sound {
            guard let store, let origin = try await origin?() else { return try await make() }
            let key = File.Cache.Key(origin.edition, of: [Byte](utf8: "film \(name)\n") + origin.bytes)
            if let kept = store.bytes(for: key).flatMap(Film.Command.signals).flatMap(read) { return kept }
            let made = try await make()
            do throws(File.Cache.Error) {
                try store.keep(Film.Command.bytes(write(made)), for: key)
            } catch {}
            return made
        }
    }
#endif
