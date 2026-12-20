import AppKit
import WebKit

@MainActor
final class Tab {
    var view: WKWebView?
    var observations = [NSKeyValueObservation]()
    var url: URL?
    var title = "New Tab"
    var pinned = false
    var zoom: CGFloat = 1
    var rate: Double = 1
    var safeGET = false
    var epoch = 0
    var background = ProcessInfo.processInfo.systemUptime
    var retryAfter: TimeInterval = 0
    var restore: (URL, Int, Int)?
    var sleeping: Bool { url != nil && view == nil }
    var link: Link? {
        guard let url, Address.valid(url) else { return nil }
        return Link(url: url, title: String(title.prefix(180)))
    }
    func releasePage() {
        epoch += 1
        observations.removeAll()
        view?.navigationDelegate = nil
        view?.uiDelegate = nil
        view?.stopLoading()
        view?.removeFromSuperview()
        view = nil
        safeGET = false
    }
}

@MainActor
final class Browser: NSObject, NSWindowDelegate {
    let window: NSWindow
    let isPrivate: Bool
    let library: Library
    let chrome = Chrome()
    let home = Home()
    let content = NSView()
    let root = NSView()
    var tabs = [Tab()]
    var index = 0
    var selected: Tab { tabs[index] }
    var closed = [Link]()
    var policy = SleepPolicy()
    var downloads = [ObjectIdentifier: WKDownload]()
    var recentDownloads = [URL]()
    var live: Int { tabs.reduce(0) { $0 + ($1.view == nil ? 0 : 1) } }
    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    var memory: DispatchSourceMemoryPressure?
    var nextCheck: DispatchWorkItem?
    var scheduledFor = Double.infinity
    var checking: UUID?
    var isClosed = false
    var speedPopover: NSPopover?
    var testing = false
    lazy var dataStore: WKWebsiteDataStore = isPrivate ? .nonPersistent() : .default()
    static let world = WKContentWorld.world(name: "Rattle.Activity")
    static let guardJS: String = {
        #if SWIFT_PACKAGE
            let bundle = Bundle.module
        #else
            let bundle = Bundle.main
        #endif
        guard let file = bundle.url(forResource: "sleep_guard", withExtension: "js") else { return "" }
        return (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    }()

    init(privateMode: Bool) {
        isPrivate = privateMode
        library = privateMode ? Library(ephemeral: true) : .shared
        let size = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1300, height: 840)
        window = NSWindow(
            contentRect: NSRect(
                x: 0, y: 0, width: min(1210, size.width - 40), height: min(790, size.height - 36)),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        super.init()
        window.isReleasedWhenClosed = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.tabbingMode = .disallowed
        window.minSize = NSSize(width: 710, height: 465)
        window.delegate = self
        window.contentView = root
        window.isRestorable = false
        root.addSubview(content)
        root.addSubview(chrome)
        chrome.browser = self
        home.browser = self
        chrome.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            chrome.topAnchor.constraint(equalTo: root.topAnchor),
            chrome.heightAnchor.constraint(equalToConstant: 90),
            chrome.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            chrome.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            content.topAnchor.constraint(equalTo: chrome.bottomAnchor),
            content.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: root.trailingAnchor),
        ])
        if let n = UserDefaults.standard.object(forKey: "capacity") as? Int, Self.capacities.contains(n) {
            policy.limit = n
        }
        policy.idle = policy.limit >= 12 ? 1800 : 300
        policy.enabled = !UserDefaults.standard.bool(forKey: "noSleep")
        window.center()
        configurePressure()
        showSelected()
    }

    func present() {
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(chrome.address)
        chrome.address.selectText(nil)
    }

    func newTab(_ url: URL? = nil, foreground: Bool = true) {
        guard tabs.count < 248 else {
            NSSound.beep()
            return
        }
        let t = Tab()
        if let url, Address.valid(url) {
            t.url = url
            t.title = url.host ?? "Page"
        }
        tabs.append(t)
        if foreground { select(tabs.count - 1) } else { chrome.refreshTabs() }
    }

    func select(_ n: Int) {
        guard tabs.indices.contains(n), n != index else { return }
        selected.background = now
        selected.epoch += 1
        selected.view?.removeFromSuperview()
        index = n
        showSelected()
        schedule()
    }

    func showSelected() {
        let tab = selected
        tab.epoch += 1
        tab.retryAfter = 0
        chrome.hideFind()
        home.removeFromSuperview()
        if let url = tab.url, tab.view == nil { load(url) }
        if let view = tab.view {
            attach(view)
            window.makeFirstResponder(view)
        } else {
            attach(home)
            window.makeFirstResponder(chrome.address)
        }
        chrome.refreshTabs()
        sync(force: true)
    }

    func attach(_ view: NSView) {
        guard view.superview !== content else { return }
        view.frame = content.bounds
        view.autoresizingMask = [.width, .height]
        content.addSubview(view)
    }

    func close(_ n: Int) {
        guard tabs.indices.contains(n), !tabs[n].pinned else {
            NSSound.beep()
            return
        }
        let wasSelected = n == index
        if let link = tabs[n].link {
            closed.append(link)
            if closed.count > 16 { closed.removeFirst() }
        }
        tabs[n].releasePage()
        tabs.remove(at: n)
        if tabs.isEmpty { tabs.append(Tab()) }
        if n < index { index -= 1 }
        index = min(index, tabs.count - 1)
        if wasSelected { showSelected() } else { chrome.refreshTabs() }
        schedule()
    }

    func restoreSession() {
        for link in library.session.prefix(max(0, 248 - tabs.count)) {
            let t = Tab()
            t.url = link.url
            t.title = link.title
            tabs.append(t)
        }
        chrome.refreshTabs()
    }

    func sync(force: Bool = false) {
        let t = selected
        window.title = t.title + (isPrivate ? " — Private Browsing" : " — Rattle")
        chrome.refresh(t, force: force)
    }

    func navigate(_ text: String) {
        guard let url = Address.resolve(text) else {
            NSSound.beep()
            focusURL()
            return
        }
        load(url)
    }
    func focusURL() {
        window.makeFirstResponder(chrome.address)
        chrome.address.selectText(nil)
    }
    func load(_ url: URL) {
        guard Address.valid(url) else { return }
        let tab = selected
        home.removeFromSuperview()
        home.search.stringValue = ""
        let web = tab.view ?? makeView(tab)
        tab.url = url
        tab.epoch += 1
        tab.safeGET = false
        attach(web)
        window.makeFirstResponder(web)
        sync(force: true)
        web.load(URLRequest(url: url))
        schedule()
    }

    func makeView(_ t: Tab) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        let script = WKUserScript(
            source: Self.guardJS, injectionTime: .atDocumentStart,
            forMainFrameOnly: true, in: Self.world)
        config.userContentController.addUserScript(script)
        let web = WKWebView(frame: content.bounds, configuration: config)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.pageZoom = t.zoom
        web.isInspectable = true
        t.view = web
        t.observations = [
            web.observe(\.title) { [weak self, weak t] v, _ in
                MainActor.assumeIsolated {
                    guard let self, let t, let title = v.title, !title.isEmpty else { return }
                    t.title = String(title.prefix(180))
                    self.chrome.refreshTab(t)
                    if t === self.selected { self.sync() }
                }
            },
            web.observe(\.url) { [weak self, weak t] v, _ in
                MainActor.assumeIsolated {
                    guard let self, let t, Address.valid(v.url) else { return }
                    t.url = v.url
                    if t === self.selected { self.sync() }
                }
            },
            web.observe(\.estimatedProgress) { [weak self, weak t] v, _ in
                MainActor.assumeIsolated {
                    if let self, self.selected === t { self.chrome.progress(v) }
                }
            },
            web.observe(\.isLoading) { [weak self, weak t] _, _ in
                MainActor.assumeIsolated {
                    if let self, self.selected === t { self.sync() }
                }
            },
        ]
        return web
    }

    func windowDidResignKey(_ notification: Notification) { chrome.suggestions.dismiss() }
    func windowWillClose(_ notification: Notification) {
        isClosed = true
        nextCheck?.cancel()
        memory?.cancel()
        for t in tabs { t.releasePage() }
        for d in Array(downloads.values) { d.cancel { _ in } }
        library.flush()
        (NSApp.delegate as? AppDelegate)?.windows.removeAll { $0 === self }
    }
}
