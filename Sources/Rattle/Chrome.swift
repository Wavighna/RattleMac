import AppKit
import WebKit

extension NSColor {
    convenience init(rgb: Int) {
        self.init(
            srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
    static func adaptive(_ day: Int, _ night: Int) -> NSColor {
        NSColor(name: nil) {
            $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(rgb: night) : NSColor(rgb: day)
        }
    }
    static let bar = adaptive(0xf0f0f4, 0x1c1b22)
    static let paper = adaptive(0xffffff, 0x2b2a33)
    static let field = adaptive(0xf0f0f4, 0x42414d)
    static let ink = adaptive(0x15141a, 0xfbfbfe)
    static let accent = adaptive(0x0060df, 0x80ebff)
}

@MainActor
class Panel: NSView {
    override var isFlipped: Bool { true }
    var color: NSColor = .clear { didSet { needsDisplay = true } }
    var radius: CGFloat = 0
    var border: NSColor? { didSet { needsDisplay = true } }
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(
            roundedRect: bounds.insetBy(dx: border == nil ? 0 : 1, dy: border == nil ? 0 : 1),
            xRadius: radius, yRadius: radius)
        color.setFill()
        path.fill()
        if let border {
            border.setStroke()
            path.lineWidth = 2
            path.stroke()
        }
    }
    func elevated(_ blur: CGFloat = 5) {
        wantsLayer = true
        let s = NSShadow()
        s.shadowColor = NSColor.black.withAlphaComponent(0.18)
        s.shadowOffset = NSSize(width: 0, height: -1)
        s.shadowBlurRadius = blur
        shadow = s
    }
}

@MainActor
func label(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSTextField {
    let f = NSTextField(labelWithString: text)
    f.font = .systemFont(ofSize: size, weight: weight)
    f.textColor = .ink
    f.lineBreakMode = .byTruncatingTail
    f.alignment = .center
    return f
}

@MainActor
class Icon: NSButton {
    var click: () -> Void = {}
    private var hover = false
    convenience init(_ symbol: String, _ tip: String, size: CGFloat = 16, action: @escaping () -> Void) {
        self.init(frame: .zero)
        isBordered = false
        imagePosition = .imageOnly
        title = ""
        self.toolTip = tip
        setAccessibilityLabel(tip)
        imageScaling = .scaleNone
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
        symbolConfiguration = NSImage.SymbolConfiguration(pointSize: size, weight: .regular)
        contentTintColor = .ink
        focusRingType = .none
        self.click = action
        target = self
        self.action = #selector(run)
    }
    @objc func run() { click() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner as? Icon === self { removeTrackingArea(area) }
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .inVisibleRect, .activeAlways], owner: self))
    }
    override func mouseEntered(with event: NSEvent) {
        hover = true
        needsDisplay = true
    }
    override func mouseExited(with event: NSEvent) {
        hover = false
        needsDisplay = true
    }
    override func draw(_ dirtyRect: NSRect) {
        if (hover || isHighlighted) && isEnabled {
            NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.15 : 0.08).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 5, yRadius: 5).fill()
        }
        super.draw(dirtyRect)
    }
}

final class TabCell: Panel {
    weak var browser: Browser?
    weak var tab: Tab?
    let text = label("", 12, .medium)
    let image = NSImageView()
    lazy var closeButton = Icon("xmark", "Close Tab", size: 11) { [weak self] in self?.close() }
    init(_ b: Browser, _ t: Tab) {
        browser = b
        tab = t
        super.init(frame: .zero)
        radius = 6
        text.alignment = .left
        addSubview(text)
        addSubview(image)
        addSubview(closeButton)
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }
    var position: Int? { browser?.tabs.firstIndex { $0 === tab } }
    func refresh() {
        guard let b = browser, let t = tab else { return }
        let current = t === b.selected
        color = current ? .paper : .clear
        if current { elevated(3) } else { shadow = nil }
        text.stringValue = t.title
        toolTip = t.title + (t.sleeping ? " — Sleeping" : "")
        let symbol =
            t.pinned
            ? "pin.fill" : t.sleeping ? "moon.zzz.fill" : t.url == nil ? "globe" : "globe.americas.fill"
        image.image = NSImage(systemSymbolName: symbol, accessibilityDescription: toolTip)
        image.contentTintColor = t.sleeping ? .accent : .secondaryLabelColor
        text.textColor = t.sleeping ? .secondaryLabelColor : .ink
        closeButton.isHidden = t.pinned
    }
    override func layout() {
        super.layout()
        image.frame = NSRect(x: 10, y: 9, width: 16, height: 16)
        text.frame = NSRect(x: 33, y: 9, width: max(5, bounds.width - 62), height: 17)
        closeButton.frame = NSRect(x: bounds.width - 26, y: 6, width: 22, height: 22)
    }
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        return hit === closeButton ? hit : self
    }
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) { if let i = position { browser?.select(i) } }
    override func mouseDragged(with event: NSEvent) {
        guard let b = browser, let i = position, i == b.index else { return }
        let x = b.chrome.row.convert(event.locationInWindow, from: nil).x
        let target = max(0, min(b.tabs.count - 1, Int(x / max(1, bounds.width + 4))))
        guard target != i else { return }
        let item = b.tabs.remove(at: i)
        b.tabs.insert(item, at: target)
        b.index = target
        b.chrome.refreshTabs()
    }
    override func otherMouseUp(with event: NSEvent) { if event.buttonNumber == 2 { close() } }
    override func rightMouseDown(with event: NSEvent) {
        if let i = position { browser?.select(i) }
        if let menu = browser?.menu(.tab) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
    }
    func close() { if let i = position { browser?.close(i) } }
}

final class Chrome: Panel, NSSearchFieldDelegate {
    weak var browser: Browser?
    let suggestions = Suggestions()
    let address = NSTextField()
    let field = Panel()
    let strip = NSScrollView()
    let row = Panel()
    let line = Panel()
    let find = NSSearchField()
    let security = NSImageView()
    let zoom = NSButton()
    var cells = [TabCell]()
    weak var lastSelected: TabCell?
    var editing = false
    var lastShown = ""
    lazy var back = Icon("arrow.left", "Back (⌘[)") { [weak self] in self?.browser?.selected.view?.goBack() }
    lazy var forward = Icon("arrow.right", "Forward (⌘])") { [weak self] in
        self?.browser?.selected.view?.goForward()
    }
    lazy var reload = Icon("arrow.clockwise", "Reload (⌘R)") { [weak self] in
        guard let web = self?.browser?.selected.view else {
            self?.browser?.focusURL()
            return
        }
        if web.isLoading { web.stopLoading() } else { web.reload() }
    }
    lazy var plus = Icon("plus", "New Tab (⌘T)", size: 15) { [weak self] in self?.browser?.newTab() }
    lazy var list = Icon("chevron.down", "List All Tabs", size: 13) { [weak self] in self?.popup(.tabs) }
    lazy var star = Icon("star", "Bookmark This Page (⌘D)", size: 15) { [weak self] in
        self?.browser?.perform("bookmark")
    }
    lazy var speed = Icon("speedometer", "Performance and Playback Speed") { [weak self] in
        self?.browser?.speedPanel()
    }
    lazy var downloads = Icon("arrow.down.to.line", "Downloads") { [weak self] in self?.popup(.downloads) }
    lazy var library = Icon("books.vertical", "Bookmarks and History") { [weak self] in self?.popup(.library)
    }
    lazy var settings = Icon("line.3.horizontal", "Application Menu") { [weak self] in self?.popup(.main) }
    lazy var priv = Icon("theatermasks.fill", "Private Browsing") {}
    override init(frame: NSRect) {
        super.init(frame: frame)
        strip.documentView = row
        strip.automaticallyAdjustsContentInsets = false
        strip.contentInsets = .init()
        strip.drawsBackground = false
        strip.hasHorizontalScroller = false
        strip.hasVerticalScroller = false
        strip.horizontalScrollElasticity = .none
        field.color = .field
        field.radius = 6
        address.isBordered = false
        address.drawsBackground = false
        address.font = .systemFont(ofSize: 14)
        address.placeholderString = "Search with Google or enter address"
        address.focusRingType = .none
        address.delegate = self
        address.target = self
        address.action = #selector(submit)
        address.cell?.isScrollable = true
        address.cell?.wraps = false
        address.setAccessibilityLabel("Address and search")
        line.color = .accent
        find.placeholderString = "Find in page"
        find.isHidden = true
        find.delegate = self
        find.target = self
        find.action = #selector(findNext)
        find.sendsWholeSearchString = true
        zoom.isBordered = false
        zoom.font = .systemFont(ofSize: 11)
        zoom.target = self
        zoom.action = #selector(resetZoom)
        for item in [
            strip, back, forward, reload, speed, plus, list, field, downloads, library, settings, priv, line,
            find,
        ] as [NSView] { addSubview(item) }
        for item in [address, security, star, zoom] as [NSView] { field.addSubview(item) }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.bar.setFill()
        bounds.fill()
        NSColor.paper.setFill()
        NSRect(x: 0, y: 44, width: bounds.width, height: 46).fill()
        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: 89, width: bounds.width, height: 1).fill()
    }
    override func layout() {
        super.layout()
        let w = bounds.width
        priv.isHidden = browser?.isPrivate != true
        priv.contentTintColor = .systemPurple
        priv.frame = NSRect(x: w - 69, y: 7, width: 30, height: 30)
        list.frame = NSRect(x: w - 36, y: 7, width: 30, height: 30)
        let start: CGFloat = window?.styleMask.contains(.fullScreen) == true ? 8 : 86
        strip.frame = NSRect(x: start, y: 0, width: w - start - (priv.isHidden ? 80 : 115), height: 44)
        let tabWidth = max(112, min(224, floor(strip.bounds.width / CGFloat(max(1, cells.count)))))
        row.frame = NSRect(
            x: 0, y: 0, width: max(strip.bounds.width, tabWidth * CGFloat(cells.count)), height: 44)
        for (i, c) in cells.enumerated() {
            c.frame = NSRect(x: CGFloat(i) * tabWidth + 2, y: 5, width: tabWidth - 4, height: 34)
        }
        plus.frame = NSRect(
            x: start + min(strip.bounds.width, tabWidth * CGFloat(cells.count)) + 3, y: 7, width: 30,
            height: 30)
        for (i, b) in [back, forward, reload].enumerated() {
            b.frame = NSRect(x: 8 + i * 35, y: 50, width: 32, height: 32)
        }
        for (i, b) in [settings, library, downloads].enumerated() {
            b.frame = NSRect(x: w - 40 - CGFloat(i * 35), y: 50, width: 32, height: 32)
        }
        speed.frame = NSRect(x: 113, y: 50, width: 32, height: 32)
        let inset = max(152, min(202, w * 0.158))
        field.frame = NSRect(x: inset, y: 50, width: w - inset * 2, height: 33)
        let fw = field.bounds.width
        security.frame = NSRect(x: 10, y: 8, width: 17, height: 17)
        address.frame = NSRect(x: 35, y: 7, width: max(80, fw - (zoom.isHidden ? 76 : 122)), height: 20)
        zoom.frame = NSRect(x: fw - 84, y: 5, width: 48, height: 22)
        star.frame = NSRect(x: fw - 32, y: 3, width: 27, height: 27)
        find.frame = NSRect(x: w - 366, y: 50, width: 250, height: 32)
        if !find.isHidden {
            field.frame.size.width = w - inset - 376
            address.frame.size.width = max(50, field.bounds.width - 80)
            star.isHidden = true
            zoom.isHidden = true
        } else {
            star.isHidden = false
        }
        suggestions.resize()
    }
    func refreshTabs() {
        guard let b = browser else { return }
        if cells.count != b.tabs.count || zip(cells, b.tabs).contains(where: { $0.tab !== $1 }) {
            let byID = Dictionary(
                uniqueKeysWithValues: cells.compactMap { c in c.tab.map { (ObjectIdentifier($0), c) } })
            let old = cells
            cells = b.tabs.map { t in byID[ObjectIdentifier(t)] ?? TabCell(b, t) }
            let kept = Set(cells.map(ObjectIdentifier.init))
            for c in old where !kept.contains(ObjectIdentifier(c)) { c.removeFromSuperview() }
            for c in cells where c.superview == nil { row.addSubview(c) }
        }
        lastSelected?.refresh()
        cells[b.index].refresh()
        lastSelected = cells[b.index]
        needsLayout = true
        layoutSubtreeIfNeeded()
        cells[b.index].scrollToVisible(cells[b.index].bounds)
    }
    func refreshTab(_ tab: Tab) { cells.first { $0.tab === tab }?.refresh() }
    func refresh(_ t: Tab, force: Bool) {
        speed.contentTintColor = t.rate == 1 ? .ink : .accent
        speed.toolTip = "Performance · Playback " + Browser.rateText(t.rate)
        lastShown = t.url?.absoluteString ?? ""
        if force { suggestions.dismiss() }
        if force || !editing { address.stringValue = lastShown }
        back.isEnabled = t.view?.canGoBack == true
        forward.isEnabled = t.view?.canGoForward == true
        let loading = t.view?.isLoading == true
        reload.image = NSImage(
            systemSymbolName: loading ? "xmark" : "arrow.clockwise",
            accessibilityDescription: "Reload or stop")
        security.image = NSImage(
            systemSymbolName: t.url == nil
                ? "magnifyingglass"
                : t.view?.hasOnlySecureContent == true && t.url?.scheme == "https" ? "lock" : "info.circle",
            accessibilityDescription: "Site information")
        security.contentTintColor = .secondaryLabelColor
        let saved = browser?.library.bookmarks.contains { $0.url == t.url } == true
        star.image = NSImage(
            systemSymbolName: saved ? "star.fill" : "star", accessibilityDescription: "Bookmark")
        star.contentTintColor = saved ? .accent : .ink
        star.isEnabled = t.url != nil
        zoom.isHidden = abs(t.zoom - 1) < 0.001
        zoom.title = "\(Int((t.zoom*100).rounded()))%"
        needsLayout = true
        if let v = t.view { progress(v) } else { line.isHidden = true }
    }
    func progress(_ v: WKWebView) {
        line.isHidden = !v.isLoading
        line.frame = NSRect(x: 0, y: 88, width: bounds.width * v.estimatedProgress, height: 2)
    }
    @objc func submit() {
        editing = false
        if !suggestions.accept() {
            suggestions.dismiss()
            browser?.navigate(address.stringValue)
        }
    }
    @objc func resetZoom() { browser?.perform("reset") }
    @objc func findNext() { browser?.selected.view?.find(find.stringValue) { _ in } }
    func hideFind() {
        if !find.isHidden { browser?.selected.view?.find("") { _ in } }
        find.isHidden = true
        find.stringValue = ""
        needsLayout = true
    }
    func popup(_ kind: MenuKind) {
        let anchor =
            kind == .downloads ? downloads : kind == .library ? library : kind == .tabs ? list : settings
        browser?.menu(kind).popUp(
            positioning: nil, at: NSPoint(x: anchor.frame.maxX, y: anchor.frame.maxY + 3), in: self)
    }
    func controlTextDidBeginEditing(_ obj: Notification) {
        if obj.object as? NSTextField === address {
            editing = true
            field.border = .accent
        }
    }
    func controlTextDidChange(_ obj: Notification) {
        if let b = browser, obj.object as? NSTextField === address {
            suggestions.update(b, address.stringValue)
        }
    }
    func controlTextDidEndEditing(_ obj: Notification) {
        if obj.object as? NSTextField === address {
            editing = false
            field.border = nil
            suggestions.dismiss()
            address.stringValue = lastShown
        }
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if control === find {
            if selector == #selector(NSResponder.cancelOperation(_:)) {
                hideFind()
                window?.makeFirstResponder(browser?.selected.view)
                return true
            }
            return false
        }
        if suggestions.superview != nil {
            if selector == #selector(NSResponder.moveDown(_:)) {
                suggestions.move(1)
                return true
            }
            if selector == #selector(NSResponder.moveUp(_:)) {
                suggestions.move(-1)
                return true
            }
        }
        if selector == #selector(NSResponder.insertNewline(_:)) {
            submit()
            return true
        }
        if selector == #selector(NSResponder.cancelOperation(_:)) {
            address.stringValue = lastShown
            window?.makeFirstResponder(browser?.selected.view)
            return true
        }
        return false
    }
}
