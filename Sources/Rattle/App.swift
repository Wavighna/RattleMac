import AppKit
import WebKit

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var windows = [Browser]()
    var active: Browser? { windows.first { $0.window.isKeyWindow } ?? windows.last }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenus()
        let args = CommandLine.arguments
        open(privateMode: args.contains("--private") || args.contains("--self-test"))
        if let b = active {
            if let target = args.dropFirst().first(where: {
                $0.hasPrefix("http://") || $0.hasPrefix("https://")
            }) {
                b.navigate(target)
            }
            if args.contains("--self-test") { runChecks(b) }
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func open(privateMode: Bool) {
        let b = Browser(privateMode: privateMode)
        if let last = windows.last {
            _ = b.window.cascadeTopLeft(
                from: NSPoint(x: last.window.frame.minX + 18, y: last.window.frame.maxY - 18))
        }
        windows.append(b)
        b.present()
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { open(privateMode: false) }
        return true
    }
    func applicationWillTerminate(_ notification: Notification) { windows.forEach { $0.library.flush() } }
    func application(_ application: NSApplication, open urls: [URL]) {
        if windows.isEmpty { open(privateMode: false) }
        for url in urls where Address.valid(url) { active?.newTab(url) }
    }
    func setupMenus() {
        let main = NSMenu()
        NSApp.mainMenu = main
        func group(_ name: String) -> NSMenu {
            let menu = NSMenu(title: name)
            let parent = NSMenuItem()
            main.addItem(parent)
            parent.submenu = menu
            return menu
        }
        func command(
            _ m: NSMenu, _ title: String, _ id: String, _ key: String = "",
            _ mask: NSEvent.ModifierFlags = [.command]
        ) {
            let i = m.addItem(withTitle: title, action: #selector(route(_:)), keyEquivalent: key)
            i.keyEquivalentModifierMask = mask
            i.target = self
            i.representedObject = id
        }
        let app = group("Rattle")
        app.addItem(
            withTitle: "About Rattle", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Hide Rattle", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(
            withTitle: "Quit Rattle", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let file = group("File")
        command(file, "New Tab", "new", "t")
        command(file, "New Window", "window", "n")
        command(file, "New Private Window", "private", "p", [.command, .shift])
        command(file, "Open Location…", "focus", "l")
        command(file, "Reopen Closed Tab", "restore", "t", [.command, .shift])
        command(file, "Close Tab", "close", "w")
        file.addItem(
            withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "W")
        let edit = group("Edit")
        for (name, selector, key) in [
            ("Undo", "undo:", "z"), ("Redo", "redo:", "Z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
            ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a"),
        ] {
            edit.addItem(withTitle: name, action: NSSelectorFromString(selector), keyEquivalent: key)
        }
        command(edit, "Find in Page…", "find", "f")
        let view = group("View")
        command(view, "Reload", "reload", "r")
        command(view, "Reload Without Cache", "hard", "r", [.command, .shift])
        command(view, "Zoom In", "in", "=")
        command(view, "Zoom Out", "out", "-")
        command(view, "Actual Size", "reset", "0")
        let speed = group("Speed")
        command(speed, "Performance and Playback…", "speed", ",")
        command(speed, "Speed Up Playback", "faster", "]", [.command, .option])
        command(speed, "Slow Down Playback", "slower", "[", [.command, .option])
        command(speed, "Normal Playback", "normalRate", "0", [.command, .option])
        let history = group("History")
        command(history, "Back", "back", "[")
        command(history, "Forward", "forward", "]")
        command(history, "Show History", "history", "y")
        command(history, "Downloads", "downloads", "j")
        let bookmarks = group("Bookmarks")
        command(bookmarks, "Bookmark This Page", "bookmark", "d")
        command(bookmarks, "Show Bookmarks", "bookmarks", "b", [.command, .shift])
        command(bookmarks, "Save Open Tabs", "save")
        command(bookmarks, "Restore Saved Tabs", "session")
        let tabs = group("Tabs")
        command(tabs, "Next Tab", "next", "\t", [.control])
        command(tabs, "Previous Tab", "prev", "\t", [.control, .shift])
        command(tabs, "Duplicate Tab", "duplicate")
        command(tabs, "Pin or Unpin Tab", "pin")
        for n in 1...9 { command(tabs, n == 9 ? "Last Tab" : "Select Tab \(n)", String(n), String(n)) }
        let window = group("Window")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.miniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Zoom", action: #selector(NSWindow.zoom(_:)), keyEquivalent: "")
        NSApp.windowsMenu = window
    }
    @objc func route(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        if active == nil {
            open(privateMode: key == "private")
            return
        }
        active?.perform(key)
    }

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
