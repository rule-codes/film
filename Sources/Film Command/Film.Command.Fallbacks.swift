#if Command && canImport(Metal)
    import Film
    import Motion
    import Picture
    import Picture_Drawing

    extension Film.Command {
        actor Fallbacks {
            var named: Set<Picture::Picture.Drawing.Fallback> = []
        }
    }

    extension Film.Command.Fallbacks {
        func name(_ left: [Picture::Picture.Drawing.Fallback]) {
            for fallback in left where named.insert(fallback).inserted {
                print("drawn on the CPU: \(fallback)")
            }
        }

        static func named(of answer: Picture::Picture.Drawing) -> Picture::Picture.Drawing {
            let fallbacks = Self()
            return Picture::Picture.Drawing(
                make: { input throws(Typesetting.Error) in try await answer.make(input.making) },
                draw: { input throws(Picture::Picture.Renderer.Error) in
                    let frame = try await answer.draw(input.picture, width: input.width, height: input.height, over: input.background, as: input.form)
                    if !frame.left.isEmpty { await fallbacks.name(frame.left) }
                    return frame
                }
            )
        }
    }
#endif
