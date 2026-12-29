import AppKit

/// Keep a single three-leaf stack while moving between two faces, even on reversal.
@MainActor
final class FlipCard {
    private struct Face {
        let key: String
        let image: CGImage
    }

    // A nonzero begin time keeps Core Animation from substituting commit time.
    private static let origin: CFTimeInterval = 1
    private static let duration: CFTimeInterval = 0.5
    let layer = CALayer()
    private let style: ClockStyle
    private var transition: CALayer?
    private var current: Face?
    private var opposite: Face?
    private var completion: Task<Void, Never>?
    private var queued: (() -> Void)?
    private var sizeInPixels: CGSize = .zero

    init(style: ClockStyle = .classic) { self.style = style }

    func show(_ text: String, period: String? = nil, caption: String? = nil,
              scale: CGFloat, animated: Bool, upward: Bool = false,
              at time: CFTimeInterval = CACurrentMediaTime()) {
        var pixels = CGSize(
            width: (layer.bounds.width * scale).rounded(),
            height: (layer.bounds.height * scale).rounded()
        )
        // Core Animation expands indexed colors when compositing. At 800 px each
        // LED is already 31 px across, even on the largest dot-matrix face.
        if style == .matrix, pixels.height > 800 {
            pixels = CGSize(width: 800, height: 800)
        }
        let key = text + (period ?? "") + (caption.map { "|" + $0 } ?? "")
        let sameSize = sizeInPixels == pixels
        queued = nil
        guard current?.key != key || !sameSize else {
            if !animated { finish() }
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if animated, sameSize, let stack = transition {
            if opposite?.key == key {
                (current, opposite) = (opposite, current)
                let position = stack.convertTime(time, from: nil) - Self.origin
                play(stack, from: position, upward: stack.speed > 0, at: time)
            } else {
                // A minute boundary can introduce a third face. Keep only the
                // latest request and render it once the current leaf has landed.
                queued = { [weak self] in
                    self?.show(text, period: period, caption: caption, scale: scale,
                               animated: true, upward: upward)
                }
            }
            return
        }
        guard let image = CardArtwork.render(text, period: period, caption: caption,
                                             pixels: pixels, style: style) else { return }
        let old = current
        finish()
        layer.contentsScale = scale
        current = Face(key: key, image: image)
        sizeInPixels = pixels
        guard animated, sameSize, let old else {
            layer.contents = image
            return
        }
        opposite = old
        let start = upward ? image : old.image
        let end = upward ? old.image : image
        layer.contents = end
        let stack = flip(from: start, to: end, dateFlip: upward || caption != nil)
        play(stack, from: upward ? Self.duration : 0, upward: upward, at: time)
    }

    private func play(_ stack: CALayer, from position: CFTimeInterval, upward: Bool, at time: CFTimeInterval) {
        let offset = min(Self.duration, max(0, position))
        // Rebase the stack's local time without touching either leaf animation.
        stack.beginTime = layer.convertTime(time, from: nil)
        stack.timeOffset = Self.origin + offset
        stack.speed = upward ? -1 : 1
        let deadline = time + (upward ? offset : Self.duration - offset)
        completion?.cancel()
        completion = Task { @MainActor [weak self] in
            let remaining = max(0, deadline - CACurrentMediaTime())
            do { try await Task.sleep(for: .seconds(remaining)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            let next = self.queued
            self.finish()
            next?()
        }
    }

    private func finish() {
        guard let transition else { return }
        completion?.cancel()
        completion = nil
        queued = nil
        opposite = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contents = current?.image
        transition.removeFromSuperlayer()
        self.transition = nil
        CATransaction.commit()
    }

    private func flip(from old: CGImage, to new: CGImage, dateFlip: Bool) -> CALayer {
        let stack = CALayer()
        stack.frame = layer.bounds
        let height = stack.bounds.height
        let pivot = CGPoint(x: stack.bounds.midX, y: height / 2)
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / (height * 4.5)
        stack.sublayerTransform = perspective
        layer.addSublayer(stack)
        transition = stack

        // Use unflipped AppKit coordinates. The two leaves share a pivot and texture.
        func leaf(_ image: CGImage, top: Bool) -> CALayer {
            let clip = CALayer()
            clip.bounds.size = CGSize(width: stack.bounds.width, height: height / 2)
            clip.anchorPoint = CGPoint(x: 0.5, y: top ? 0 : 1)
            clip.position = pivot
            clip.masksToBounds = true
            clip.cornerRadius = height * style.cornerFraction
            clip.maskedCorners = top
                ? [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
                : [.layerMinXMinYCorner, .layerMaxXMinYCorner]
            let face = CALayer()
            face.frame = stack.bounds.offsetBy(dx: 0, dy: top ? -height / 2 : 0)
            face.contents = image
            face.contentsScale = layer.contentsScale
            clip.addSublayer(face)
            stack.addSublayer(clip)
            return clip
        }

        _ = leaf(old, top: false)
        let outgoing = leaf(old, top: true)
        let incoming = leaf(new, top: false)
        func animate(_ flap: CALayer, outgoing: Bool) {
            let shade = CALayer()
            shade.frame = flap.bounds
            // Ghost has no visible plate at rest. A faint reflection reveals the moving leaf.
            shade.backgroundColor = (style == .ghost ? NSColor.white.withAlphaComponent(0.13) : .black).cgColor
            shade.opacity = outgoing ? 0.56 : 0
            flap.addSublayer(shade)

            let angle = Double.pi / 2
            let turn = CAKeyframeAnimation(keyPath: "transform.rotation.x")
            let shadow = CAKeyframeAnimation(keyPath: "opacity")
            // Both directions share the same local timeline. Retain the outgoing
            // animation after it reaches the hinge so a later reversal can replay it.
            let rebound = !dateFlip && !outgoing && style != .mono && style != .ghost
            turn.values = outgoing ? [0, angle] : [-angle, 0]
            shadow.values = outgoing ? [0, 0.56] : [0.56, 0]
            if rebound {
                turn.values = [-angle, -angle, 0, -0.048, 0]
                shadow.values = [0.56, 0.56, 0, 0.025, 0]
            }
            for animation in [turn, shadow] {
                animation.beginTime = Self.origin
                animation.fillMode = .both
                animation.isRemovedOnCompletion = false
                if rebound {
                    animation.duration = Self.duration
                    animation.keyTimes = [0, 0.41, 0.79, 0.88, 1]
                    animation.timingFunctions = [
                        CAMediaTimingFunction(name: .linear),
                        CAMediaTimingFunction(controlPoints: 0.19, 0.59, 0.47, 0.93),
                        CAMediaTimingFunction(name: .easeOut),
                        CAMediaTimingFunction(name: .easeInEaseOut),
                    ]
                } else {
                    // A spring settling at the end would hesitate on reversal.
                    // For date flips, mirror the easing at the hinge instead.
                    animation.duration = dateFlip || style == .ghost || style == .mono ? Self.duration / 2 : 0.205
                    if !outgoing { animation.beginTime += Self.duration / 2 }
                    animation.timingFunctions = [outgoing
                        ? CAMediaTimingFunction(controlPoints: 0.48, 0, 0.84, 0.51)
                        : CAMediaTimingFunction(controlPoints: 0.16, 0.49, 0.52, 1)]
                }
            }
            if outgoing { flap.transform = CATransform3DMakeRotation(.pi / 2, 1, 0, 0) }
            flap.add(turn, forKey: "flip")
            shade.add(shadow, forKey: "shade")
        }
        animate(outgoing, outgoing: true)
        animate(incoming, outgoing: false)
        return stack
    }
}
