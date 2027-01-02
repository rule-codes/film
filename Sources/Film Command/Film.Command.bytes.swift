#if Command
    import Byte
    import IEEE_754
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

        static func signals(_ bytes: [Byte]) -> [Signal<Float>]? {
            var signals: [Signal<Float>] = []
            var rest = bytes[...]
            while let end = rest.firstIndex(of: Byte(bitPattern: 0x0A)) {
                let head = Swift.String(decoding: rest[..<end], as: UTF8.self).split(separator: " ")
                rest = rest[end...].dropFirst()
                guard head.count == 3, let frequency = Rational(Swift.String(head[0])), let channels = UInt(head[1]), let count = Int(head[2]),
                    count >= 0, count <= rest.count / 4
                else { return nil }
                guard let samples = [Float](bytes: rest.prefix(4 * count).map(\.bitPattern)) else { return nil }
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
