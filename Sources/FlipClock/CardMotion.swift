import AppKit

/// Express both directions as forward-running property animations. A negative parent
/// layer speed can leave long gaps in the composited frames on the return trip.
@MainActor
final class CardTimeline {
    private struct Track {
        let target: CALayer
        let key: String
        let property: String
        let values: [Any]
        let mode: CAAnimationCalculationMode
        let times: [Double]?
        let curves: [CAMediaTimingFunction]
        let delay: CFTimeInterval
        let length: CFTimeInterval
    }

    let stack = CALayer()
    let duration: CFTimeInterval
    private let frameRate: CAFrameRateRange
    private var tracks: [Track] = []
    private var start: CFTimeInterval = 0
    private(set) var returning = false

    init(on layer: CALayer, duration: CFTimeInterval, frameRate: CAFrameRateRange) {
        self.duration = duration
        self.frameRate = frameRate
        stack.frame = layer.bounds
        layer.addSublayer(stack)
    }

    func add(_ target: CALayer, _ property: String, key: String? = nil, values: [CGFloat],
             times: [Double]? = nil, curves: [CAMediaTimingFunction] = [],
             delay: CFTimeInterval = 0, length: CFTimeInterval? = nil) {
        tracks.append(Track(target: target, key: key ?? property, property: property,
                            values: values, mode: .linear, times: times, curves: curves,
                            delay: delay, length: length ?? duration))
    }

    func addFrames(_ target: CALayer, count: Int) {
        let width = 1 / CGFloat(count)
        let frames = (0..<count).map {
            NSValue(rect: CGRect(x: CGFloat($0) * width, y: 0, width: width, height: 1))
        }
        tracks.append(Track(target: target, key: "contentsRect", property: "contentsRect",
                            values: frames, mode: .discrete, times: nil, curves: [],
                            delay: 0, length: duration))
    }

    /// Position on the canonical clock-to-date path, independent of playback direction.
    func position(at time: CFTimeInterval) -> CFTimeInterval {
        let elapsed = min(duration, max(0, time - start))
        return returning ? duration - elapsed : elapsed
    }

    @discardableResult
    func play(from position: CFTimeInterval, returning: Bool, at time: CFTimeInterval) -> CFTimeInterval {
        self.returning = returning
        start = time - (returning ? duration - position : position)
        for track in tracks {
            let animation = CAKeyframeAnimation(keyPath: track.property)
            let delay = returning ? duration - track.delay - track.length : track.delay
            animation.beginTime = track.target.convertTime(start + delay, from: nil)
            animation.duration = track.length
            animation.calculationMode = track.mode
            animation.preferredFrameRateRange = frameRate
            animation.fillMode = .both
            animation.isRemovedOnCompletion = false
            animation.values = returning ? Array(track.values.reversed()) : track.values
            if let times = track.times {
                animation.keyTimes = (returning ? times.reversed().map { 1 - $0 } : times).map(NSNumber.init(value:))
            }
            if !track.curves.isEmpty {
                animation.timingFunctions = returning
                    ? track.curves.reversed().map { Self.mirrored($0) } : track.curves
            }
            track.target.add(animation, forKey: track.key)
        }
        return start + duration
    }

    private static func mirrored(_ curve: CAMediaTimingFunction) -> CAMediaTimingFunction {
        var a: [Float] = [0, 0], b: [Float] = [0, 0]
        curve.getControlPoint(at: 1, values: &a)
        curve.getControlPoint(at: 2, values: &b)
        return CAMediaTimingFunction(controlPoints: 1 - b[0], 1 - b[1], 1 - a[0], 1 - a[1])
    }
}

/// Non-mechanical faces share FlipCard's reversible local timeline.
@MainActor
enum CardMotion {
    static func install(_ motion: ClockStyle.Motion, on timeline: CardTimeline,
                        from old: CGImage, to new: CGImage, scale: CGFloat, scatterSheet: CGImage? = nil) {
        let stack = timeline.stack
        let bounds = stack.bounds
        let height = bounds.height
        func face(_ image: CGImage, in parent: CALayer) -> CALayer {
            let layer = CALayer()
            layer.frame = bounds
            layer.contentsScale = scale
            layer.contents = image
            parent.addSublayer(layer)
            return layer
        }

        func animate(_ layer: CALayer, _ keyPath: String, from: CGFloat, to: CGFloat,
                     easing: CAMediaTimingFunction) {
            timeline.add(layer, keyPath, values: [from, to], curves: [easing])
        }

        switch motion {
        case .dissolve:
            // Fade just the top bitmap. The two weights always sum to one.
            let outgoing = face(old, in: stack)
            animate(outgoing, "opacity", from: 1, to: 0,
                    easing: CAMediaTimingFunction(controlPoints: 0.32, 0.15, 0.68, 0.85))

        case .slide:
            stack.backgroundColor = NSColor.white.cgColor
            stack.masksToBounds = true
            let incoming = face(new, in: stack)
            let outgoing = face(old, in: stack)
            let travel = min(height * 0.035, 26)
            let drift = CAMediaTimingFunction(controlPoints: 0.28, 0.18, 0.62, 0.95)
            animate(incoming, "position.y", from: bounds.midY - travel, to: bounds.midY, easing: drift)
            animate(outgoing, "position.y", from: bounds.midY, to: bounds.midY + travel, easing: drift)
            // The incoming paper stays opaque, avoiding a white flash between thin strokes.
            animate(outgoing, "opacity", from: 1, to: 0,
                    easing: CAMediaTimingFunction(controlPoints: 0.44, 0.08, 0.56, 0.92))

        case .scan:
            // AppKit's origin is at the bottom. Shrinking this viewport reveals rows
            // from the top while the complete dot grid remains fixed in place.
            let clip = CALayer()
            clip.anchorPoint = .zero
            clip.position = .zero
            clip.bounds = bounds
            clip.masksToBounds = true
            stack.addSublayer(clip)
            _ = face(old, in: clip)
            let sweep = CAMediaTimingFunction(controlPoints: 0.24, 0.18, 0.76, 0.82)
            animate(clip, "bounds.size.height", from: height, to: 0, easing: sweep)

            let light = CAGradientLayer()
            let amber = NSColor(srgbRed: 1, green: 0.64, blue: 0.19, alpha: 0.14)
            let clear = amber.withAlphaComponent(0).cgColor
            light.colors = [clear, amber.cgColor, clear]
            light.bounds.size = CGSize(width: bounds.width, height: max(2 / scale, height * 0.018))
            light.position = CGPoint(x: bounds.midX, y: 0)
            light.opacity = 0
            stack.masksToBounds = true
            stack.addSublayer(light)
            animate(light, "position.y", from: height, to: 0, easing: sweep)
            timeline.add(light, "opacity", values: [0, 1, 1, 0], times: [0, 0.08, 0.92, 1])

        case .scatter:
            guard let sheet = scatterSheet ?? PixelScatter.atlas(from: old, to: new) else { return }
            let sprite = face(sheet, in: stack)
            sprite.magnificationFilter = .nearest
            sprite.minificationFilter = .nearest
            sprite.contentsRect = CGRect(x: 0, y: 0, width: 1 / CGFloat(PixelScatter.frameCount), height: 1)
            timeline.addFrames(sprite, count: PixelScatter.frameCount)

        case .flip:
            preconditionFailure("Mechanical transitions use hinged leaves")
        }
    }
}
