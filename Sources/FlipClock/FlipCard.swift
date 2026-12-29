import AppKit

/// The resting layer always holds the final frame. A temporary stack does the flip.
@MainActor
final class FlipCard {
    let layer = CALayer()
    private var transition: CALayer?
    private var currentImage: CGImage?
    private var label: String?
    private var sizeInPixels: CGSize = .zero

    func show(_ text: String, period: String? = nil, caption: String? = nil, scale: CGFloat, animated: Bool) {
        let pixels = CGSize(
            width: (layer.bounds.width * scale).rounded(),
            height: (layer.bounds.height * scale).rounded()
        )
        let key = text + (period ?? "") + (caption ?? "")
        guard label != key || sizeInPixels != pixels else {
            if !animated { finish() }
            return
        }
        guard let image = CardArtwork.render(text, period: period, caption: caption, pixels: pixels) else { return }
        let old = currentImage
        let shouldFlip = animated && pixels == sizeInPixels && transition == nil
        finish()
        layer.contentsScale = scale
        layer.contents = image
        currentImage = image
        label = key
        sizeInPixels = pixels
        if shouldFlip, let old { flip(from: old, to: image) }
    }

    private func finish() {
        transition?.removeFromSuperlayer()
        transition = nil
    }

    private func flip(from old: CGImage, to new: CGImage) {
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
            clip.cornerRadius = height * CardArtwork.cornerFraction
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

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak stack] in
            MainActor.assumeIsolated {
                if let self, self.transition === stack { self.finish() }
            }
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
            // Zero begin time resolves at transaction commit for both cards. The
            // second leaf waits edge-on, lands, then settles after a slight rebound.
            turn.values = outgoing ? [0, angle] : [-angle, -angle, 0, -0.048, 0]
            shadow.values = outgoing ? [0, 0.56] : [0.56, 0.56, 0, 0.025, 0]
            for animation in [turn, shadow] {
                animation.duration = outgoing ? 0.205 : 0.5
                animation.keyTimes = outgoing ? [0, 1] : [0, 0.41, 0.79, 0.88, 1]
                animation.timingFunctions = outgoing
                    ? [CAMediaTimingFunction(controlPoints: 0.48, 0, 0.84, 0.51)]
                    : [
                        CAMediaTimingFunction(name: .linear),
                        CAMediaTimingFunction(controlPoints: 0.19, 0.59, 0.47, 0.93),
                        CAMediaTimingFunction(name: .easeOut),
                        CAMediaTimingFunction(name: .easeInEaseOut),
                    ]
            }
            if outgoing { flap.transform = CATransform3DMakeRotation(.pi / 2, 1, 0, 0) }
            flap.add(turn, forKey: "flip")
            shade.add(shadow, forKey: "shade")
        }
        animate(outgoing, outgoing: true)
        animate(incoming, outgoing: false)
        CATransaction.commit()
    }
}
