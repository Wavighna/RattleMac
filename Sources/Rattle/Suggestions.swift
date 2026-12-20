import AppKit

final class Suggestions: Panel {
    weak var browser: Browser?
    var links: [Link] = []
    var highlighted = -1
    var tracking: NSTrackingArea?

    override init(frame: NSRect) {
        super.init(frame: frame)
        color = .paper
        radius = 10
        elevated(12)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let t = NSTrackingArea(
            rect: .zero, options: [.activeInKeyWindow, .mouseMoved, .inVisibleRect], owner: self)
        tracking = t
        addTrackingArea(t)
    }

    func update(_ b: Browser, _ text: String) {
        browser = b
        highlighted = -1
        links.removeAll(keepingCapacity: true)
        let key = text.trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty, key.count < 180 else {
            dismiss()
            return
        }
        for list in [b.library.bookmarks, b.library.history] {
            for link in list {
                if links.count == 6 { break }
                if (link.title.localizedCaseInsensitiveContains(key)
                    || link.url.absoluteString.localizedCaseInsensitiveContains(key))
                    && !links.contains(where: { $0.url == link.url })
                {
                    links.append(link)
                }
            }
        }
        if links.isEmpty {
            dismiss()
            return
        }
        if superview == nil { b.root.addSubview(self, positioned: .above, relativeTo: nil) }
        resize()
        needsDisplay = true
    }
    func resize() {
        guard let b = browser, superview != nil else { return }
        let field = b.chrome.field.convert(b.chrome.field.bounds, to: b.root)
        let h = CGFloat(links.count * 44 + 12)
        frame = NSRect(x: field.minX, y: field.minY - h - 4, width: field.width, height: h)
    }
    func dismiss() {
        removeFromSuperview()
        highlighted = -1
        links.removeAll(keepingCapacity: true)
    }
    func move(_ delta: Int) {
        guard !links.isEmpty else { return }
        highlighted =
            highlighted < 0
            ? (delta > 0 ? 0 : links.count - 1) : (highlighted + delta + links.count) % links.count
        needsDisplay = true
    }
    func accept() -> Bool {
        guard links.indices.contains(highlighted) else { return false }
        let url = links[highlighted].url
        dismiss()
        browser?.load(url)
        return true
    }
    override func mouseMoved(with event: NSEvent) {
        let i = Int(floor((convert(event.locationInWindow, from: nil).y - 6) / 44))
        if i != highlighted && links.indices.contains(i) {
            highlighted = i
            needsDisplay = true
        }
    }
    override func mouseDown(with event: NSEvent) {
        mouseMoved(with: event)
        _ = accept()
    }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        for (n, link) in links.enumerated() {
            let y = CGFloat(n * 44 + 6)
            if n == highlighted {
                NSColor.accent.withAlphaComponent(0.13).setFill()
                NSBezierPath(
                    roundedRect: NSRect(x: 6, y: y, width: bounds.width - 12, height: 44), xRadius: 6,
                    yRadius: 6
                ).fill()
            }
            let bookmark = browser?.library.bookmarks.contains { $0.url == link.url } == true
            let glyph = NSImage(systemSymbolName: bookmark ? "star" : "clock", accessibilityDescription: nil)
            glyph?.draw(
                in: NSRect(x: 17, y: y + 14, width: 16, height: 16), from: .zero, operation: .sourceOver,
                fraction: 0.8, respectFlipped: true, hints: nil)
            let title = link.title.replacingOccurrences(of: "\n", with: " ")
            (title as NSString).draw(
                in: NSRect(x: 45, y: y + 4, width: bounds.width - 66, height: 18),
                withAttributes: [
                    .foregroundColor: NSColor.ink, .font: NSFont.systemFont(ofSize: 13, weight: .medium),
                    .paragraphStyle: style,
                ])
            (link.url.absoluteString as NSString).draw(
                in: NSRect(x: 45, y: y + 22, width: bounds.width - 66, height: 17),
                withAttributes: [
                    .foregroundColor: NSColor.accent, .font: NSFont.systemFont(ofSize: 12),
                    .paragraphStyle: style,
                ])
        }
    }
}
