import AppKit

/// Non-mechanical faces share FlipCard's reversible local timeline.
@MainActor
enum CardMotion {
    static func install(_ motion: ClockStyle.Motion, on stack: CALayer, from old: CGImage, to new: CGImage,
                        scale: CGFloat, origin: CFTimeInterval, duration: CFTimeInterval,
                        frameRate: CAFrameRateRange) {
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

        func add(_ animation: CAPropertyAnimation, to layer: CALayer) {
            animation.beginTime = origin
            animation.preferredFrameRateRange = frameRate
            animation.duration = duration
            animation.fillMode = .both
            animation.isRemovedOnCompletion = false
            layer.add(animation, forKey: animation.keyPath)
        }

        func animate(_ layer: CALayer, _ keyPath: String, from: CGFloat, to: CGFloat,
                     easing: CAMediaTimingFunction) {
            let animation = CABasicAnimation(keyPath: keyPath)
            animation.fromValue = from
            animation.toValue = to
            animation.timingFunction = easing
            add(animation, to: layer)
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
            let glow = CAKeyframeAnimation(keyPath: "opacity")
            glow.values = [0, 1, 1, 0]
            glow.keyTimes = [0, 0.08, 0.92, 1]
            add(glow, to: light)

        case .flip:
            preconditionFailure("Mechanical transitions use hinged leaves")
        }
    }
}
