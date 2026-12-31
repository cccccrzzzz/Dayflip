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

    let layer = CALayer()
    var frameRate: CAFrameRateRange = .default
    private let style: ClockStyle
    private(set) var transition: CardTimeline?
    private var current: Face?
    private var opposite: Face?
    private var completion: Task<Void, Never>?
    private var queued: (() -> Void)?
    private var sizeInPixels: CGSize = .zero

    // One spare only in manual full screen. It usually shares its image with a moving leaf.
    private var spare: Face?
    private var scatterSheet: CGImage?
    private var preparing: CardValue?
    private(set) var preparation: Task<Void, Never>?

    init(style: ClockStyle = .classic) {
        self.style = style
        if style == .pixel {
            layer.magnificationFilter = .nearest
            layer.minificationFilter = .nearest
        }
    }

    func clearSpare() {
        preparation?.cancel()
        preparation = nil
        preparing = nil
        spare = nil
        scatterSheet = nil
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
        let pixelSource = style == .pixel && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? current?.image : nil
        let drawing = Task.detached(priority: .userInitiated) { () -> (CGImage, CGImage?)? in
            guard !Task.isCancelled else { return nil }
            return autoreleasepool {
                guard let image = value.draw(pixels: pixels, style: style) else { return nil }
                let sheet = pixelSource.flatMap {
                    value.isDate ? PixelScatter.atlas(from: $0, to: image) : PixelScatter.atlas(from: image, to: $0)
                }
                return (style == .matrix ? CardArtwork.preparedMatrixImage(image) : image, sheet)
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
            self.spare = result.map { Face(key: value, image: $0.0) }
            self.scatterSheet = result?.1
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
        } else if style == .pixel, pixels.width > 0, pixels.height > 0 {
            pixels = CGSize(width: PixelArtwork.side, height: PixelArtwork.side)
        }
        let sameSize = sizeInPixels == pixels
        if !sameSize { clearSpare() }
        queued = nil
        guard current?.key != key || !sameSize else {
            if !animated { finish() }
            return
        }
        // The sheet belongs to the current/spare pair. A new minute or date
        // invalidates both, but reversing the pair reuses the same sheet.
        if style == .pixel, spare?.key != key { clearSpare() }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if animated, sameSize, let timeline = transition {
            if opposite?.key == key {
                reverse(timeline, at: time)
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
                if style == .pixel {
                    // A new minute changes one endpoint of the sprite sheet.
                    let start = timeline.returning ? current?.image : next
                    let end = timeline.returning ? next : current?.image
                    if let start, let end {
                        timeline.stack.sublayers?.first?.contents = PixelScatter.atlas(from: start, to: end)
                        layer.contents = end
                    }
                } else {
                    replaceContents(in: layer, from: previous.image, to: next)
                }
                opposite = Face(key: key, image: next)
                reverse(timeline, at: time)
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
        guard animated, sameSize, let old, let motion = style.motion else {
            layer.contents = image
            return
        }
        opposite = old
        let start = upward ? image : old.image
        let end = upward ? old.image : image
        layer.contents = end
        let dateFlip = upward || key.isDate
        let duration = motion.duration(forDate: dateFlip)
        let timeline = CardTimeline(on: layer, duration: duration, frameRate: frameRate)
        transition = timeline
        if motion == .flip {
            flip(on: timeline, from: start, to: end, dateFlip: dateFlip)
        } else {
            CardMotion.install(motion, on: timeline, from: start, to: end, scale: scale,
                               scatterSheet: scatterSheet)
        }
        play(timeline, from: upward ? duration : 0, upward: upward, at: time)
    }

    private func image(for key: CardValue, pixels: CGSize) -> CGImage? {
        if let spare, spare.key == key { return spare.image }
        return key.draw(pixels: pixels, style: style)
    }

    private func replaceContents(in node: CALayer, from old: CGImage, to new: CGImage) {
        if node.contents as AnyObject? === old { node.contents = new }
        for child in node.sublayers ?? [] { replaceContents(in: child, from: old, to: new) }
    }

    private func reverse(_ timeline: CardTimeline, at time: CFTimeInterval) {
        (current, opposite) = (opposite, current)
        if style == .pixel, spare != nil { spare = opposite }
        play(timeline, from: timeline.position(at: time), upward: !timeline.returning, at: time)
    }

    private func play(_ timeline: CardTimeline, from position: CFTimeInterval, upward: Bool, at time: CFTimeInterval) {
        let deadline = timeline.play(from: position, returning: upward, at: time)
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
        transition.stack.removeFromSuperlayer()
        self.transition = nil
        CATransaction.commit()
    }

    private func flip(on timeline: CardTimeline, from old: CGImage, to new: CGImage, dateFlip: Bool) {
        let stack = timeline.stack
        let duration = timeline.duration
        let height = stack.bounds.height
        let pivot = CGPoint(x: stack.bounds.midX, y: height / 2)
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / (height * (dateFlip ? 9 : 4.5))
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

            let angle = CGFloat.pi / 2
            if outgoing { flap.transform = CATransform3DMakeRotation(angle, 1, 0, 0) }
            if !dateFlip && !outgoing {
                let times = [0.0, 0.41, 0.79, 0.88, 1.0]
                let curves = [
                    CAMediaTimingFunction(name: .linear),
                    CAMediaTimingFunction(controlPoints: 0.19, 0.59, 0.47, 0.93),
                    CAMediaTimingFunction(name: .easeOut),
                    CAMediaTimingFunction(name: .easeInEaseOut),
                ]
                timeline.add(flap, "transform.rotation.x", key: "flip", values: [-angle, -angle, 0, -0.048, 0],
                             times: times, curves: curves)
                timeline.add(shade, "opacity", key: "shade", values: [0.56, 0.56, 0, 0.025, 0],
                             times: times, curves: curves)
            } else {
                // A rotating leaf moves fastest on screen near 90 degrees. Reduce
                // angular speed towards the hinge, then mirror it on the other side.
                let curve: CAMediaTimingFunction
                if dateFlip {
                    curve = outgoing
                        ? CAMediaTimingFunction(controlPoints: 1/3, 0.45, 2/3, 0.775)
                        : CAMediaTimingFunction(controlPoints: 1/3, 0.225, 2/3, 0.55)
                } else {
                    curve = CAMediaTimingFunction(controlPoints: 0.36, 0, 0.78, 0.48)
                }
                let length = dateFlip ? duration / 2 : 0.205
                let delay = outgoing ? 0 : duration / 2
                timeline.add(flap, "transform.rotation.x", key: "flip", values: outgoing ? [0, angle] : [-angle, 0],
                             curves: [curve], delay: delay, length: length)
                timeline.add(shade, "opacity", key: "shade", values: outgoing ? [0, 0.56] : [0.56, 0],
                             curves: [curve], delay: delay, length: length)
            }
        }
        animate(outgoing, outgoing: true)
        animate(incoming, outgoing: false)
    }
}
