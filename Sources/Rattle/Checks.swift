import AppKit
import WebKit

// Developer diagnostics use an ephemeral window and optional loopback-only fixtures.
@MainActor
func runChecks(_ b: Browser) {
    Task { @MainActor in
        b.testing = true
        func pause(_ ms: Int) async { try? await Task.sleep(nanoseconds: UInt64(ms) * 1_000_000) }
        func check(_ condition: Bool, _ message: String) {
            if !condition {
                print("FAIL: " + message)
                exit(1)
            }
        }
        @MainActor func wait(_ description: String, seconds: Double = 12, _ ok: @MainActor () -> Bool) async {
            let until = b.now + seconds
            while !ok() && b.now < until { await pause(25) }
            check(ok(), description)
        }
        if CommandLine.arguments.contains("--light") { b.window.appearance = NSAppearance(named: .aqua) }
        await pause(300)
        b.library.visit(Link(url: URL(string: "https://example.org")!, title: "Local tester"))
        b.chrome.suggestions.update(b, "tester")
        check(b.chrome.suggestions.links.count == 1, "Address suggestions")
        b.chrome.suggestions.dismiss()
        check(b.live == 0, "Empty window allocated a renderer")
        if CommandLine.arguments.contains("--capture") {
            let view = b.root
            if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: bitmap)
                if let png = bitmap.representation(using: .png, properties: [:]) {
                    print("PNG " + png.base64EncodedString())
                }
            }
            if let img = Mark.image(1024).tiffRepresentation,
                let png = NSBitmapImageRep(data: img)?.representation(using: .png, properties: [:])
            {
                print("ICON " + png.base64EncodedString())
            }
        }
        if CommandLine.arguments.contains("--capture") {
            b.speedPanel()
            await pause(250)
            if let panel = b.speedPopover?.contentViewController?.view,
                let bitmap = panel.bitmapImageRepForCachingDisplay(in: panel.bounds)
            {
                panel.cacheDisplay(in: panel.bounds, to: bitmap)
                if let png = bitmap.representation(using: .png, properties: [:]) {
                    print("PANEL " + png.base64EncodedString())
                }
            }
            b.speedPopover?.close()
        }
        if CommandLine.arguments.contains("--capture-only") { exit(0) }
        let start = b.now
        for _ in 1..<50 { b.newTab() }
        check(b.tabs.count == 50 && b.live == 0, "Lazy blank tabs")
        print("50 blank tabs created in \((b.now-start)*1000) ms")
        for _ in 1..<50 { b.close(b.index) }
        b.newTab()
        b.perform("pin")
        check(b.selected.pinned, "Pin")
        b.perform("pin")
        b.perform("in")
        check(b.selected.zoom > 1, "Zoom")
        b.close(1)
        let v = b.makeView(b.selected)
        b.home.removeFromSuperview()
        b.attach(v)
        v.loadHTMLString(
            "<title>Local</title><input><script>document.title = 'Script ok'</script>", baseURL: nil)
        await wait("HTML and JavaScript") { v.title == "Script ok" && !v.isLoading }
        let probe = "globalThis.rattleSleepCheck?.() ?? ''"
        let clean = try? await v.evaluateJavaScript(probe, in: nil, contentWorld: Browser.world)
        check(clean as? String == "0,0", "Isolated activity probe")
        _ = try? await v.evaluateJavaScript("document.querySelector('input').value = 'draft'")
        let edited = try? await v.evaluateJavaScript(probe, in: nil, contentWorld: Browser.world)
        check(edited as? String == "", "Unsaved form protection")
        _ = try? await v.evaluateJavaScript("document.body.appendChild(document.createElement('video'));true")
        b.setRate(2)
        await pause(80)
        let rate = try? await v.evaluateJavaScript("document.querySelector('video').playbackRate")
        check((rate as? NSNumber)?.intValue == 2, "Media rate")
        let speed = SpeedPanel(b)
        _ = speed.view
        check(speed.rate.selectedSegment == 4, "Playback speed UI")
        print("PASS: playback rate and controls")
        print("PASS: HTML, JS, isolated edit protection, pin, zoom, close, lazy tabs")
        b.close(0)
        guard let option = CommandLine.arguments.first(where: { $0.hasPrefix("--port=") }),
            let port = UInt16(option.dropFirst(7))
        else { exit(0) }
        b.policy = SleepPolicy()
        let started = b.now
        for i in 0..<50 {
            if i > 0 { b.newTab() }
            b.navigate("http://127.0.0.1:\(port)/tab/\(i)")
            await wait("Fixture \(i)") {
                b.selected.title == "Page \(i)" && b.selected.safeGET && b.selected.view?.isLoading == false
            }
            if b.live >= 10 { await wait("Reducing live views: \(b.live)", seconds: 25) { b.live < 10 } }
        }
        await wait("50-page budget", seconds: 25) { b.live == 4 }
        check(b.tabs.count == 50 && b.tabs.filter(\.sleeping).count == 46, "50-page accounting")
        print("PASS: 50 real local pages, 46 asleep, 4 live in \(b.now-started) s")
        let live = b.tabs.indices.filter { b.tabs[$0].view != nil }
        let sw = b.now
        for i in 0..<100 { b.select(live[i % 4]) }
        print("100 synchronous live tab selections: \((b.now-sw)*1000) ms excluding presentation")
        let n = b.tabs.firstIndex { $0.sleeping }!
        b.select(n)
        await wait("Automatic wake") { b.selected.view?.isLoading == false && b.selected.safeGET }
        b.policy.pressure = true
        b.schedule(0)
        await wait("Pressure trim", seconds: 20) { b.live == 2 }
        print("PASS: wake, pressure trim to two live pages")
        exit(0)
    }
}
