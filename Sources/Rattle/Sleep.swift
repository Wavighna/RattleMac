import AppKit
import WebKit

extension Browser {
    func configurePressure() {
        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.normal, .warning, .critical], queue: .main)
        memory = source
        source.setEventHandler { [weak self] in
            guard let self, let event = self.memory?.data else { return }
            self.policy.pressure = !event.contains(.normal)
            self.schedule(0.1)
        }
        source.resume()
    }

    func schedule(_ delay: Double = 1) {
        guard !isClosed, policy.enabled, checking == nil, now + delay < scheduledFor,
            tabs.contains(where: { $0 !== selected && $0.view != nil && !$0.pinned })
        else { return }
        nextCheck?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.trim() }
        nextCheck = work
        scheduledFor = now + delay
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func eligible(_ tab: Tab, _ web: WKWebView, _ count: Int) -> Bool {
        !isClosed && selected !== tab && !tab.pinned && tab.safeGET && tab.view === web && downloads.isEmpty
            && web.url == tab.url && Address.valid(tab.url) && !web.isLoading
            && web.cameraCaptureState == .none && web.microphoneCaptureState == .none
            && policy.due(live: count, age: now - tab.background)
    }

    func trim() {
        nextCheck = nil
        scheduledFor = .infinity
        guard !isClosed, policy.enabled, checking == nil else { return }
        let count = live
        let candidates = tabs.filter { t in
            guard let v = t.view, t.retryAfter <= now else { return false }
            return eligible(t, v, count)
        }
        guard let tab = candidates.min(by: { $0.background < $1.background }), let v = tab.view else {
            schedule(count > policy.budget ? 4 : 25)
            return
        }
        let key = UUID()
        let epoch = tab.epoch
        checking = key
        let finish: (String?) -> Void = { [weak self, weak tab, weak v] result in
            guard let self, self.checking == key else { return }
            self.checking = nil
            defer { self.schedule(0.08) }
            guard let tab, let v, let url = tab.url, tab.epoch == epoch,
                self.eligible(tab, v, self.live)
            else { return }
            let xy = result?.split(separator: ",").compactMap { Int($0) } ?? []
            guard xy.count == 2 else {
                tab.retryAfter = self.now + 60
                return
            }
            tab.restore = (url, xy[0], xy[1])
            tab.releasePage()
            self.chrome.refreshTab(tab)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { finish(nil) }
        v.requestMediaPlaybackState { [weak v] state in
            guard state == .none || state == .paused, let v else {
                finish(nil)
                return
            }
            v.evaluateJavaScript("globalThis.rattleSleepCheck?.() ?? ''", in: nil, in: Self.world) { result in
                finish((try? result.get()) as? String)
            }
        }
    }
}
