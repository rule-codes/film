#if Command
    import Byte
    import Rational
    import Signal

    extension Film.Command {
        static func bytes(_ signals: [Signal<Float>]) -> [Byte] {
            var bytes: [Byte] = []
            bytes.reserveCapacity(signals.reduce(0) { $0 &+ 64 &+ 4 &* $1.samples.count })
            for signal in signals {
                bytes += [Byte](utf8: "\(signal.rate.frequency) \(Int(bitPattern: signal.channels)) \(signal.samples.count)\n")
                for sample in signal.samples {
                    for shift in 0..<4 { bytes.append(Byte(bitPattern: UInt8(truncatingIfNeeded: sample.bitPattern >> UInt32(8 * shift)))) }
                }
            }
            return bytes
        }

        static func floats(_ bytes: ArraySlice<Byte>) -> [Float] {
            var floats: [Float] = []
            floats.reserveCapacity(bytes.count / 4)
            var (word, shift): (UInt32, UInt32) = (0, 0)
            for byte in bytes {
                word |= UInt32(byte.bitPattern) << shift
                shift = (shift &+ 8) & 31
                guard shift == 0 else { continue }
                floats.append(Float(bitPattern: word))
                word = 0
            }
            return floats
        }

        static func signals(_ bytes: [Byte]) -> [Signal<Float>]? {
            var signals: [Signal<Float>] = []
            var rest = bytes[...]
            while let end = rest.firstIndex(of: Byte(bitPattern: 0x0A)) {
                let head = Swift.String(decoding: rest[..<end].map(\.bitPattern), as: UTF8.self).split(separator: " ")
                rest = rest[end...].dropFirst()
                guard head.count == 3, let frequency = Rational(Swift.String(head[0])), let channels = UInt(head[1]), let count = Int(head[2]),
                    count >= 0, count <= rest.count / 4
                else { return nil }
                let samples = floats(rest.prefix(4 * count))
                rest = rest.dropFirst(4 * count)
                do {
                    signals.append(try Signal(rate: try Rate(frequency), channels: Cardinal(channels), samples: samples))
                } catch {
                    return nil
                }
            }
            return rest.isEmpty && !signals.isEmpty ? signals : nil
        }
    }
#endif
