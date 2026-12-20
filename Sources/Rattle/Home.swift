import AppKit

// Draw the same mark for the start page and the macOS bundle icon.
@MainActor
enum Mark {
    static func image(_ size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size))
        image.lockFocus()
        draw(size)
        image.unlockFocus()
        return image
    }
    static func draw(_ size: CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.scale(by: size / 100)
        transform.concat()
        let circle = NSBezierPath(ovalIn: NSRect(x: 4, y: 4, width: 92, height: 92))
        NSGradient(colors: [NSColor(rgb: 0x30107e), NSColor(rgb: 0x7133ea), NSColor(rgb: 0xfa259c)])!.draw(
            in: circle, angle: 70)
        let ribbon = NSBezierPath()
        ribbon.move(to: NSPoint(x: 10, y: 72))
        ribbon.curve(
            to: NSPoint(x: 81, y: 89), controlPoint1: NSPoint(x: 21, y: 84),
            controlPoint2: NSPoint(x: 51, y: 105))
        ribbon.curve(
            to: NSPoint(x: 65, y: 39), controlPoint1: NSPoint(x: 104, y: 74),
            controlPoint2: NSPoint(x: 89, y: 49))
        ribbon.line(to: NSPoint(x: 87, y: 20))
        ribbon.curve(
            to: NSPoint(x: 42, y: 45), controlPoint1: NSPoint(x: 70, y: 17),
            controlPoint2: NSPoint(x: 52, y: 26))
        ribbon.curve(
            to: NSPoint(x: 52, y: 71), controlPoint1: NSPoint(x: 63, y: 47),
            controlPoint2: NSPoint(x: 75, y: 65))
        ribbon.curve(
            to: NSPoint(x: 4, y: 50), controlPoint1: NSPoint(x: 36, y: 75),
            controlPoint2: NSPoint(x: 13, y: 60))
        ribbon.close()
        NSGradient(colors: [NSColor(rgb: 0xff3371), NSColor(rgb: 0xff7c24), NSColor(rgb: 0xffdc35)])!.draw(
            in: ribbon, angle: 92)
        let tail = NSBezierPath()
        tail.move(to: NSPoint(x: 7, y: 33))
        tail.curve(
            to: NSPoint(x: 43, y: 62), controlPoint1: NSPoint(x: 13, y: 46),
            controlPoint2: NSPoint(x: 28, y: 59))
        tail.curve(
            to: NSPoint(x: 63, y: 6), controlPoint1: NSPoint(x: 26, y: 35),
            controlPoint2: NSPoint(x: 42, y: 12))
        tail.curve(
            to: NSPoint(x: 7, y: 33), controlPoint1: NSPoint(x: 35, y: 0),
            controlPoint2: NSPoint(x: 16, y: 12))
        tail.close()
        NSGradient(colors: [NSColor(rgb: 0xff375a), NSColor(rgb: 0xffb726)])!.draw(in: tail, angle: 105)
        NSGraphicsContext.restoreGraphicsState()
    }
}

final class Tile: Panel {
    var action: () -> Void = {}
    let badge = Panel()
    init(_ title: String, _ symbol: String, _ tint: Int, _ dark: Bool = false) {
        super.init(frame: NSRect(x: 0, y: 0, width: 92, height: 108))
        radius = 8
        badge.color = .adaptive(0xffffff, 0x38383f)
        badge.radius = 10
        badge.elevated(4)
        badge.frame = NSRect(x: 12, y: 9, width: 68, height: 68)
        addSubview(badge)
        let caption = label(title, 12)
        caption.frame = NSRect(x: 0, y: 88, width: 92, height: 18)
        addSubview(caption)
        let icon = NSImageView(frame: NSRect(x: 14, y: 14, width: 40, height: 40))
        if symbol == "W" || symbol == "G" || symbol == "in" {
            let text = label(symbol, 33, .bold)
            if symbol == "W" { text.font = NSFont(name: "Georgia", size: 36) }
            text.textColor = dark ? .ink : NSColor(rgb: tint)
            text.frame = NSRect(x: 0, y: 13, width: 68, height: 44)
            badge.addSubview(text)
        } else {
            icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
            icon.symbolConfiguration = .init(pointSize: 30, weight: .semibold)
            icon.contentTintColor = dark ? .ink : NSColor(rgb: tint)
            badge.addSubview(icon)
        }
        toolTip = title
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.inVisibleRect, .activeAlways, .mouseEnteredAndExited], owner: self))
    }
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { action() }
    }
    override func mouseDown(with event: NSEvent) {}
    override func mouseEntered(with event: NSEvent) { color = NSColor.labelColor.withAlphaComponent(0.06) }
    override func mouseExited(with event: NSEvent) { color = .clear }
    override func accessibilityPerformPress() -> Bool {
        action()
        return true
    }
}

final class Home: Panel {
    weak var browser: Browser?
    let mark = NSImageView()
    let title = label("Rattle", 44, .bold)
    let box = Panel()
    let search = NSTextField()
    var tiles = [Tile]()
    override init(frame: NSRect) {
        super.init(frame: frame)
        color = .adaptive(0xf9f9fb, 0x2b2a33)
        mark.image = Mark.image(80)
        addSubview(mark)
        addSubview(title)
        box.radius = 9
        box.elevated(10)
        box.color = .adaptive(0xffffff, 0x42414d)
        addSubview(box)
        let magnifier = NSImageView(frame: NSRect(x: 19, y: 15, width: 22, height: 22))
        magnifier.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: "Search")
        magnifier.symbolConfiguration = .init(pointSize: 18, weight: .medium)
        magnifier.contentTintColor = .secondaryLabelColor
        box.addSubview(magnifier)
        search.isBordered = false
        search.drawsBackground = false
        search.font = .systemFont(ofSize: 16)
        search.placeholderString = "Search with Google or enter address"
        search.target = self
        search.action = #selector(go)
        search.focusRingType = .none
        search.cell?.isScrollable = true
        box.addSubview(search)
        let links: [(String, String, Int, String)] = [
            ("YouTube", "play.rectangle.fill", 0xff0033, "youtube.com"),
            ("Wikipedia", "W", 0, "wikipedia.org"),
            ("Apple", "apple.logo", 0, "apple.com"),
            ("GitHub", "chevron.left.forwardslash.chevron.right", 0, "github.com"),
            ("Swift", "swift", 0xf05233, "swift.org"),
            ("LinkedIn", "in", 0x0a66c2, "linkedin.com"),
            ("Maps", "map.fill", 0x2eaa62, "maps.apple.com"),
            ("Google", "G", 0x4285f4, "google.com"),
        ]
        for (name, symbol, tint, host) in links {
            let tile = Tile(name, symbol, tint, tint == 0)
            tile.action = { [weak self] in self?.browser?.navigate(host) }
            addSubview(tile)
            tiles.append(tile)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc func go() { browser?.navigate(search.stringValue) }
    override func layout() {
        super.layout()
        let w = bounds.width
        let y = max(20, round((bounds.height - 330) * 0.38))
        mark.frame = NSRect(x: w / 2 - 113, y: y, width: 80, height: 80)
        title.frame = NSRect(x: w / 2 - 26, y: y + 13, width: 145, height: 58)
        let sw = min(w - 110, 700)
        box.frame = NSRect(x: (w - sw) / 2, y: y + 116, width: sw, height: 52)
        search.frame = NSRect(x: 54, y: 15, width: sw - 68, height: 24)
        let visible = min(8, Int(w - 40) / 100)
        for (i, t) in tiles.enumerated() {
            t.isHidden = i >= visible
            t.frame.origin = NSPoint(x: (w - CGFloat(visible * 100)) / 2 + CGFloat(i * 100 + 4), y: y + 202)
        }
    }
}
