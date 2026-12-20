import AppKit
import WebKit

extension Browser {
    static let rates: [Double] = [0.5, 1, 1.25, 1.5, 2, 3, 4, 8, 16]
    static let capacities = [1, 4, 12, 50]
    static func rateText(_ n: Double) -> String { String(format: "%g×", n) }
    func changeRate(_ delta: Int) {
        let current = Self.rates.firstIndex(of: selected.rate) ?? 1
        setRate(Self.rates[max(0, min(Self.rates.count - 1, current + delta))])
    }
    func setRate(_ rate: Double, callback: ((String) -> Void)? = nil) {
        guard Self.rates.contains(rate), let v = selected.view else {
            callback?("Open a page with audio or video first.")
            return
        }
        let t = selected
        let old = t.rate
        t.rate = rate
        sync()
        let script = """
            (() => {
              const rate = \(rate);
              const apply = el => {
                try {
                  el.playbackRate = rate;
                  return el.playbackRate === rate;
                } catch (_) { return false; }
              };
              if (globalThis.rattleRateHandler) {
                document.removeEventListener("play", globalThis.rattleRateHandler, true);
              }
              if (rate !== 1) {
                globalThis.rattleRateHandler = e => { if (e.target instanceof HTMLMediaElement) apply(e.target); };
                document.addEventListener("play", globalThis.rattleRateHandler, true);
              }
              const media = Array.from(document.querySelectorAll("video, audio"));
              return media.length ? (media.filter(apply).length || -1) : 0;
            })()
            """
        v.evaluateJavaScript(script, in: nil, in: Self.world) { [weak self, weak v, weak t] result in
            guard let self, let t, t.view === v, t.rate == rate else { return }
            if let value = try? result.get() as? NSNumber, value.intValue >= 0 {
                callback?(
                    value.intValue == 0
                        ? "Ready for media on this page." : "Playback set to " + Self.rateText(rate))
            } else {
                t.rate = old
                if t === self.selected { self.sync() }
                callback?("This page did not accept that speed.")
            }
        }
    }

    func speedPanel() {
        let controller = SpeedPanel(self)
        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = false
        pop.contentViewController = controller
        speedPopover = pop
        pop.show(relativeTo: chrome.speed.bounds, of: chrome.speed, preferredEdge: .maxY)
    }
}

final class SpeedPanel: NSViewController {
    weak var browser: Browser?
    let capacity = NSSegmentedControl()
    let info = label("", 12)
    let hint = label("", 12)
    let rate = NSSegmentedControl()
    let more = NSSegmentedControl()
    let auto = NSButton(checkboxWithTitle: "Sleep inactive tabs", target: nil, action: nil)

    init(_ b: Browser) {
        browser = b
        super.init(nibName: nil, bundle: nil)
        preferredContentSize = NSSize(width: 348, height: 325)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func loadView() {
        let panel = Panel(frame: NSRect(x: 0, y: 0, width: 348, height: 325))
        panel.color = .paper
        view = panel
        guard let b = browser else { return }
        func line(_ string: String, y: Int, size: CGFloat = 13, bold: Bool = false) {
            let f = label(string, size, bold ? .semibold : .regular)
            f.frame = NSRect(x: 18, y: y, width: 312, height: 22)
            f.alignment = .left
            panel.addSubview(f)
        }
        func segments(_ s: NSSegmentedControl, _ labels: [String], y: Int, action: Selector) {
            s.frame = NSRect(x: 16, y: y, width: 316, height: 30)
            s.segmentCount = labels.count
            for (i, title) in labels.enumerated() {
                s.setLabel(title, forSegment: i)
                s.setWidth(0, forSegment: i)
            }
            s.trackingMode = .selectOne
            s.target = self
            s.action = action
            panel.addSubview(s)
        }
        line("Performance", y: 16, size: 17, bold: true)
        line("Live pages per window", y: 50, bold: true)
        segments(capacity, ["1", "4", "12", "50"], y: 73, action: #selector(budget))
        capacity.selectedSegment = Browser.capacities.firstIndex(of: b.policy.limit) ?? 1
        auto.frame = NSRect(x: 18, y: 136, width: 300, height: 24)
        auto.state = b.policy.enabled ? .on : .off
        auto.target = self
        auto.action = #selector(toggle)
        panel.addSubview(auto)
        let divider = NSBox(frame: NSRect(x: 18, y: 170, width: 312, height: 1))
        divider.boxType = .separator
        panel.addSubview(divider)
        line("Playback speed · this tab", y: 184, bold: true)
        segments(rate, Browser.rates.prefix(5).map(Browser.rateText), y: 208, action: #selector(play(_:)))
        segments(more, Browser.rates.dropFirst(5).map(Browser.rateText), y: 244, action: #selector(play(_:)))
        for (field, y) in [(info, 110), (hint, 285)] {
            field.frame = NSRect(x: 18, y: y, width: 312, height: 19)
            field.textColor = .secondaryLabelColor
            field.alignment = .left
            panel.addSubview(field)
        }
        rate.isEnabled = b.selected.view != nil
        more.isEnabled = rate.isEnabled
        hint.stringValue =
            rate.isEnabled
            ? "High speeds may mute audio on some sites." : "Open a page to adjust media speed."
        update()
    }
    func update() {
        guard let b = browser else { return }
        let n = Browser.rates.firstIndex(of: b.selected.rate) ?? 1
        rate.selectedSegment = n < 5 ? n : -1
        more.selectedSegment = n >= 5 ? n - 5 : -1
        capacity.isEnabled = b.policy.enabled
        info.stringValue =
            !b.policy.enabled
            ? "Memory use can grow with each tab."
            : b.policy.pressure
                ? "Low memory · target reduced to \(b.policy.budget)."
                : b.policy.limit >= 12
                    ? "Faster switching · uses more memory."
                    : b.policy.limit == 1
                        ? "Lowest memory · more page reloads." : "Balanced switching and memory use."
    }
    @objc func toggle() {
        browser?.perform("sleep")
        update()
    }
    @objc func budget() {
        browser?.perform("budget\(Browser.capacities[capacity.selectedSegment])")
        update()
    }
    @objc func play(_ sender: NSSegmentedControl) {
        let n = sender.selectedSegment + (sender === more ? 5 : 0)
        guard Browser.rates.indices.contains(n) else { return }
        browser?.setRate(Browser.rates[n]) { [weak self] feedback in
            self?.hint.stringValue = feedback
            self?.update()
        }
        update()
    }
}
