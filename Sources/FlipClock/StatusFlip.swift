import AppKit

@MainActor
final class StatusFlip {
    private weak var button: NSStatusBarButton?
    private var finalImage: NSImage?
    private var animation: Task<Void, Never>?

    func play(on button: NSStatusBarButton, from old: NSImage, to new: NSImage) {
        cancel()
        guard old.size == new.size, old.size.width > 0, old.size.height > 0 else {
            button.image = new
            return
        }
        self.button = button
        finalImage = new
        button.image = old
        let clock = ContinuousClock()
        let start = clock.now
        animation = Task { @MainActor [weak self, weak button] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
                guard !Task.isCancelled else { return }
                guard let self, let button else {
                    button?.image = new
                    self?.cancel()
                    return
                }
                let progress = start.duration(to: clock.now) / Duration.milliseconds(450)
                guard progress < 1 else {
                    self.cancel()
                    return
                }
                button.image = Self.frame(from: old, to: new, progress: progress)
            }
        }
    }

    func cancel() {
        animation?.cancel()
        animation = nil
        if let finalImage { button?.image = finalImage }
        finalImage = nil
        button = nil
    }

    static func frame(from old: NSImage, to new: NSImage, progress: Double) -> NSImage {
        if progress <= 0 { return old }
        if progress >= 1 { return new }
        let size = new.size
        let half = size.height / 2
        // Orthographic projection of a leaf rotating about its horizontal edge.
        let height = half * CGFloat(abs(cos(.pi * progress)))
        let folding = progress < 0.5
        let image = NSImage(size: size, flipped: false) { _ in
            func strip(_ y: CGFloat, _ h: CGFloat) -> NSRect {
                NSRect(x: 0, y: y, width: size.width, height: h)
            }
            // Draw only exposed strips. Transparent cutouts in a template must
            // never reveal the other day's digits behind the moving leaf.
            let bottom = strip(0, folding ? half : half - height)
            let top = strip(folding ? half + height : half, folding ? half - height : half)
            if bottom.height > 0 { old.draw(in: bottom, from: bottom, operation: .sourceOver, fraction: 1) }
            if top.height > 0 { new.draw(in: top, from: top, operation: .sourceOver, fraction: 1) }
            if height > 0.001 {
                let leaf = folding ? old : new
                let source = strip(folding ? half : 0, half)
                let target = strip(folding ? half : half - height, height)
                leaf.draw(in: target, from: source, operation: .sourceOver, fraction: 1)
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
