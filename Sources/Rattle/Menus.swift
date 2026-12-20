import AppKit
import WebKit

enum MenuKind { case library, tabs, tab, downloads, main, history, bookmarks }

extension Browser {
    func perform(_ key: String) {
        let web = selected.view
        switch key {
        case "speed": speedPanel()
        case "faster": changeRate(1)
        case "slower": changeRate(-1)
        case "normalRate": setRate(1)
        case "new": newTab()
        case "close": close(index)
        case "focus": focusURL()
        case "restore": if let item = closed.popLast() { newTab(item.url) }
        case "duplicate": newTab(selected.url)
        case "pin":
            selected.pinned.toggle()
            chrome.refreshTab(selected)
            schedule()
        case "next": select((index + 1) % tabs.count)
        case "prev": select((index + tabs.count - 1) % tabs.count)
        case "reload": web?.reload()
        case "hard": web?.reloadFromOrigin()
        case "back": web?.goBack()
        case "forward": web?.goForward()
        case "bookmark":
            if let item = selected.link {
                library.toggle(item)
                sync()
            }
        case "bookmarks": chrome.popup(.bookmarks)
        case "history": chrome.popup(.history)
        case "downloads": chrome.popup(.downloads)
        case "find":
            guard web != nil else { return }
            chrome.find.isHidden = false
            chrome.needsLayout = true
            window.makeFirstResponder(chrome.find)
        case "reset", "in", "out":
            selected.zoom = key == "reset" ? 1 : max(0.5, min(3, selected.zoom + (key == "in" ? 0.1 : -0.1)))
            web?.pageZoom = selected.zoom
            sync()
        case "save": library.save(tabs.compactMap(\.link))
        case "session": restoreSession()
        case "clear":
            let alert = NSAlert()
            alert.messageText = "Clear history and the saved tab list?"
            alert.informativeText = "Bookmarks and website data will stay on this Mac."
            alert.addButton(withTitle: "Clear")
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn { library.clear() }
        case "sleep":
            policy.enabled.toggle()
            if !isPrivate { UserDefaults.standard.set(!policy.enabled, forKey: "noSleep") }
            schedule(0)
        case "window", "private": (NSApp.delegate as? AppDelegate)?.open(privateMode: key == "private")
        default:
            if let number = Int(key) { select(number == 9 ? tabs.count - 1 : number - 1) }
            if key.hasPrefix("budget"), let n = Int(key.dropFirst(6)) {
                policy.limit = n
                policy.idle = n >= 12 ? 1800 : 300
                if !isPrivate { UserDefaults.standard.set(n, forKey: "capacity") }
                schedule(0)
            }
        }
    }

    func menu(_ kind: MenuKind) -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        func item(_ name: String, _ key: String, _ enabled: Bool = true) -> NSMenuItem {
            let i = NSMenuItem(title: name, action: #selector(choose(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = key
            i.isEnabled = enabled
            m.addItem(i)
            return i
        }
        func add(_ name: String, _ key: String) { _ = item(name, key) }
        func sep() { m.addItem(.separator()) }
        func links(_ entries: [Link], _ empty: String) {
            if entries.isEmpty { _ = item(empty, "", false) }
            for link in entries.prefix(100) {
                let i = item(String(link.title.prefix(54)), "")
                i.toolTip = link.url.absoluteString
                i.representedObject = link.url
            }
        }
        switch kind {
        case .tab:
            add(selected.pinned ? "Unpin Tab" : "Pin Tab", "pin")
            add("Duplicate Tab", "duplicate")
            _ = item("Reopen Closed Tab", "restore", !closed.isEmpty)
            sep()
            _ = item("Close Tab", "close", !selected.pinned)
        case .tabs:
            for (i, t) in tabs.enumerated() {
                let mi = item((t.sleeping ? "☾  " : "") + String(t.title.prefix(55)), "")
                mi.tag = i + 1
                mi.state = i == index ? .on : .off
            }
        case .library:
            m.setSubmenu(menu(.bookmarks), for: item("Bookmarks", ""))
            m.setSubmenu(menu(.history), for: item("History", ""))
            sep()
            add("Save Open Tabs", "save")
            _ = item("Restore Saved Tabs", "session", !library.session.isEmpty)
        case .bookmarks: links(library.bookmarks, "No bookmarks yet")
        case .history:
            add("Clear History…", "clear")
            sep()
            links(library.history, "No history yet")
        case .downloads:
            _ = item("\(downloads.count) active downloads", "", false)
            for url in recentDownloads.prefix(25) { item(url.lastPathComponent, "").representedObject = url }
        case .main:
            add("New Tab", "new")
            add("New Window", "window")
            add("New Private Window", "private")
            sep()
            m.setSubmenu(menu(.bookmarks), for: item("Bookmarks", ""))
            m.setSubmenu(menu(.history), for: item("History", ""))
            add("Find in Page…", "find")
            sep()
            _ = item(
                "\(tabs.count) tabs · \(live) live · \(tabs.filter(\.sleeping).count) sleeping", "", false)
            add("Performance and Playback…", "speed")
            sep()
            add("Save Open Tabs", "save")
            _ = item("Restore Saved Tabs", "session", !library.session.isEmpty)
        }
        return m
    }
    @objc func choose(_ item: NSMenuItem) {
        if item.tag > 0 {
            select(item.tag - 1)
            return
        }
        if let url = item.representedObject as? URL {
            if url.isFileURL { NSWorkspace.shared.activateFileViewerSelecting([url]) } else { newTab(url) }
        } else if let key = item.representedObject as? String {
            perform(key)
        }
    }
}
