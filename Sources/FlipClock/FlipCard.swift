import AppKit

/// Only value data crosses into the drawing tasks. Layers stay on the main actor.
struct CardValue: Equatable, Sendable {
    let text: String
    let period: String?
    let caption: String?

    init(_ text: String, period: String? = nil, caption: String? = nil) {
        self.text = text
        self.period = period
        self.caption = caption
    }

    var isDate: Bool { caption != nil }

    func draw(pixels: CGSize, style: ClockStyle) -> CGImage? {
        CardArtwork.render(text, period: period, caption: caption, pixels: pixels, style: style)
    }
}

/// One reversible timeline for each changing tile, regardless of its visual treatment.
@MainActor
final class FlipCard {
    private struct Face {
        let key: CardValue
        let image: CGImage
    }

    private static let origin: CFTimeInterval = 1
    private var duration: CFTimeInterval = 0
    let layer = CALayer()
    var frameRate: CAFrameRateRange = .default
    private let style: ClockStyle
    private var transition: CALayer?
    private var current: Face?
    private var opposite: Face?
    private var completion: Task<Void, Never>?
    private var queued: (() -> Void)?
    private var sizeInPixels: CGSize = .zero

    // One spare only in manual full screen. It usually shares its image with a moving leaf.
    private var spare: Face?
    private var preparing: CardValue?
    private(set) var preparation: Task<Void, Never>?

    init(style: ClockStyle = .classic) { self.style = style }

    func clearSpare() {
        preparation?.cancel()
        preparation = nil
        preparing = nil
        spare = nil
    }

    func prepare(_ value: CardValue) {
        guard spare?.key != value, preparing != value, sizeInPixels != .zero else { return }
        clearSpare()
        if let opposite, opposite.key == value {
            spare = opposite
            return
        }
        preparing = value
        let pixels = sizeInPixels
        let style = style
        let drawing = Task.detached(priority: .userInitiated) {
            guard !Task.isCancelled else { return nil as CGImage? }
            return autoreleasepool {
                guard let image = value.draw(pixels: pixels, style: style) else { return nil }
                return style == .matrix ? CardArtwork.preparedMatrixImage(image) : image
            }
        }
        preparation = Task { [weak self] in
            let result = await withTaskCancellationHandler {
                await drawing.value
            } onCancel: {
                drawing.cancel()
            }
            guard !Task.isCancelled, let self, self.preparing == value, self.sizeInPixels == pixels else { return }
            self.preparation = nil
            self.preparing = nil
            self.spare = result.map { Face(key: value, image: $0) }
        }
    }

    func show(_ text: String, period: String? = nil, caption: String? = nil,
              scale: CGFloat, animated: Bool, upward: Bool = false,
              at time: CFTimeInterval = CACurrentMediaTime()) {
        show(CardValue(text, period: period, caption: caption), scale: scale, animated: animated,
             upward: upward, at: time)
    }

    func show(_ key: CardValue, scale: CGFloat, animated: Bool, upward: Bool,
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
        let sameSize = sizeInPixels == pixels
        if !sameSize { clearSpare() }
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
                reverse(stack, at: time)
                return
            }
            if current?.key.isDate == key.isDate {
                // A regular tick can introduce a third value during a flip.
                queued = { [weak self] in
                    self?.show(key, scale: scale, animated: true, upward: upward)
                }
                return
            }
            // A date gesture takes priority over a minute tick. If the minute changed
            // while Space was held, update the returning side without restarting the turn.
            if let previous = opposite, previous.key.isDate == key.isDate,
               let next = image(for: key, pixels: pixels) {
                replaceContents(in: layer, from: previous.image, to: next)
                opposite = Face(key: key, image: next)
                reverse(stack, at: time)
                return
            }
        }
        guard let image = image(for: key, pixels: pixels) else { return }
        let old = current
        finish()
        layer.contentsScale = scale
        current = Face(key: key, image: image)
        sizeInPixels = pixels
        if sameSize, spare?.key == key { spare = old }
        guard animated, sameSize, let old else {
            layer.contents = image
            return
        }
        opposite = old
        let start = upward ? image : old.image
        let end = upward ? old.image : image
        layer.contents = end
        let dateFlip = upward || key.isDate
        duration = style.motion.duration(forDate: dateFlip)
        let stack = CALayer()
        stack.frame = layer.bounds
        layer.addSublayer(stack)
        transition = stack
        if style.motion == .flip {
            flip(on: stack, from: start, to: end, dateFlip: dateFlip)
        } else {
            CardMotion.install(style.motion, on: stack, from: start, to: end, scale: scale,
                               origin: Self.origin, duration: duration, frameRate: frameRate)
        }
        play(stack, from: upward ? duration : 0, upward: upward, at: time)
    }

    private func image(for key: CardValue, pixels: CGSize) -> CGImage? {
        if let spare, spare.key == key { return spare.image }
        return key.draw(pixels: pixels, style: style)
    }

    private func replaceContents(in node: CALayer, from old: CGImage, to new: CGImage) {
        if node.contents as AnyObject? === old { node.contents = new }
        for child in node.sublayers ?? [] { replaceContents(in: child, from: old, to: new) }
    }

    private func reverse(_ stack: CALayer, at time: CFTimeInterval) {
        (current, opposite) = (opposite, current)
        let position = stack.convertTime(time, from: nil) - Self.origin
        play(stack, from: position, upward: stack.speed > 0, at: time)
    }

    private func play(_ stack: CALayer, from position: CFTimeInterval, upward: Bool, at time: CFTimeInterval) {
        let offset = min(duration, max(0, position))
        // Rebase the stack's local time without touching either leaf animation.
        stack.beginTime = layer.convertTime(time, from: nil)
        stack.timeOffset = Self.origin + offset
        stack.speed = upward ? -1 : 1
        let deadline = time + (upward ? offset : duration - offset)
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

    private func flip(on stack: CALayer, from old: CGImage, to new: CGImage, dateFlip: Bool) {
        let height = stack.bounds.height
        let pivot = CGPoint(x: stack.bounds.midX, y: height / 2)
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / (height * 4.5)
        stack.sublayerTransform = perspective

        // Sample a half of the existing texture directly. The CGImage already has
        // rounded corners against black, so the flaps need no clipping containers.
        func leaf(_ image: CGImage, top: Bool) -> CALayer {
            let face = CALayer()
            face.bounds.size = CGSize(width: stack.bounds.width, height: height / 2)
            face.anchorPoint = CGPoint(x: 0.5, y: top ? 0 : 1)
            face.position = pivot
            // In this unflipped AppKit tree, y = 0 samples the bottom half.
            face.contentsRect = CGRect(x: 0, y: top ? 0.5 : 0, width: 1, height: 0.5)
            face.contents = image
            face.contentsScale = layer.contentsScale
            face.isOpaque = true
            stack.addSublayer(face)
            return face
        }

        _ = leaf(old, top: false)
        let outgoing = leaf(old, top: true)
        let incoming = leaf(new, top: false)
        func animate(_ flap: CALayer, outgoing: Bool) {
            let shade = CALayer()
            shade.frame = flap.bounds
            shade.backgroundColor = NSColor.black.cgColor
            shade.opacity = outgoing ? 0.56 : 0
            flap.addSublayer(shade)

            let angle = Double.pi / 2
            let turn = CAKeyframeAnimation(keyPath: "transform.rotation.x")
            let shadow = CAKeyframeAnimation(keyPath: "opacity")
            // Both directions share the same local timeline. Retain the outgoing
            // animation after it reaches the hinge so a later reversal can replay it.
            let rebound = !dateFlip && !outgoing
            turn.values = outgoing ? [0, angle] : [-angle, 0]
            shadow.values = outgoing ? [0, 0.56] : [0.56, 0]
            if rebound {
                turn.values = [-angle, -angle, 0, -0.048, 0]
                shadow.values = [0.56, 0.56, 0, 0.025, 0]
            }
            for animation in [turn, shadow] {
                animation.preferredFrameRateRange = frameRate
                animation.beginTime = Self.origin
                animation.fillMode = .both
                animation.isRemovedOnCompletion = false
                if rebound {
                    animation.duration = duration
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
                    animation.duration = dateFlip ? duration / 2 : 0.205
                    if !outgoing { animation.beginTime += duration / 2 }
                    animation.timingFunctions = [outgoing
                        ? CAMediaTimingFunction(controlPoints: 0.36, dateFlip ? 0.16 : 0, 0.78, 0.48)
                        : CAMediaTimingFunction(controlPoints: 0.22, 0.52, 0.64, dateFlip ? 0.84 : 1)]
                }
            }
            if outgoing { flap.transform = CATransform3DMakeRotation(.pi / 2, 1, 0, 0) }
            flap.add(turn, forKey: "flip")
            shade.add(shadow, forKey: "shade")
        }
        animate(outgoing, outgoing: true)
        animate(incoming, outgoing: false)
    }
}
