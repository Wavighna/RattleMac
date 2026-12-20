import AppKit
import WebKit

extension Browser: WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    func webView(
        _ web: WKWebView, decidePolicyFor action: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        let url = action.request.url
        if testing, url?.absoluteString == "about:blank" {
            decisionHandler(.allow)
            return
        }
        if action.targetFrame?.isMainFrame == false {
            decisionHandler(.allow)
            return
        }
        guard Address.valid(url) else {
            decisionHandler(.cancel)
            return
        }
        if action.shouldPerformDownload {
            decisionHandler(.download)
            return
        }
        if action.targetFrame == nil
            || (action.navigationType == .linkActivated && action.modifierFlags.contains(.command))
        {
            decisionHandler(.cancel)
            if action.navigationType == .linkActivated {
                newTab(url, foreground: !action.modifierFlags.contains(.command))
            }
            return
        }
        if let t = tabs.first(where: { $0.view === web }) {
            t.safeGET = action.request.httpMethod == "GET"
            t.epoch += 1
        }
        decisionHandler(.allow)
    }

    func webView(
        _ web: WKWebView, decidePolicyFor response: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        if response.isForMainFrame, let tab = tabs.first(where: { $0.view === web }) {
            tab.safeGET = tab.safeGET && (response.response as? HTTPURLResponse)?.statusCode == 200
            if !response.canShowMIMEType {
                decisionHandler(.download)
                return
            }
        }
        decisionHandler(.allow)
    }

    func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
        guard let t = tabs.first(where: { $0.view === web }) else { return }
        if let link = t.link { library.visit(link) }
        if let (url, x, y) = t.restore {
            t.restore = nil
            if web.url == url && (x != 0 || y != 0) {
                web.evaluateJavaScript("window.scrollTo(\(x),\(y))", in: nil, in: Self.world)
            }
        }
        if selected === t {
            sync()
            if t.rate != 1 { setRate(t.rate) }
        }
        chrome.refreshTab(t)
        schedule()
    }

    func webView(
        _ web: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error
    ) {
        failed(web, error)
    }
    func webView(_ web: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        failed(web, error)
    }
    func failed(_ web: WKWebView, _ error: Error) {
        let e = error as NSError
        guard e.code != NSURLErrorCancelled, e.domain != "WebKitErrorDomain" || e.code != 102,
            let t = tabs.first(where: { $0.view === web })
        else { return }
        t.safeGET = false
        t.title = "Page unavailable"
        t.url = web.url.flatMap { Address.valid($0) ? $0 : nil }
        chrome.refreshTab(t)
        if selected === t {
            sync(force: true)
            message("Couldn’t open this page", error.localizedDescription)
        }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard let tab = tabs.first(where: { $0.view === webView }) else { return }
        tab.safeGET = false
        if selected === tab {
            message("Page stopped", "Press ⌘R to reload this page.")
        } else {
            tab.releasePage()
            chrome.refreshTab(tab)
        }
    }

    func message(_ title: String, _ explanation: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = explanation
        a.beginSheetModal(for: window)
    }

    func webView(
        _ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
        initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void
    ) {
        guard webView === selected.view else {
            completionHandler(nil)
            return
        }
        let p = NSOpenPanel()
        p.allowsMultipleSelection = parameters.allowsMultipleSelection
        p.canChooseDirectories = parameters.allowsDirectories
        p.beginSheetModal(for: window) { completionHandler($0 == .OK ? p.urls : nil) }
    }

    func webView(_ web: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        watch(download)
    }
    func webView(_ web: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        watch(download)
    }
    func watch(_ download: WKDownload) {
        downloads[ObjectIdentifier(download)] = download
        download.delegate = self
    }
    func download(
        _ download: WKDownload, decideDestinationUsing response: URLResponse,
        suggestedFilename: String, completionHandler: @escaping (URL?) -> Void
    ) {
        let p = NSSavePanel()
        p.nameFieldStringValue = (suggestedFilename as NSString).lastPathComponent
        p.beginSheetModal(for: window) { [weak self] result in
            guard result == .OK, let url = p.url, !FileManager.default.fileExists(atPath: url.path) else {
                if result == .OK {
                    self?.message("Choose a new filename", "Overwriting existing files is disabled.")
                }
                self?.downloads.removeValue(forKey: ObjectIdentifier(download))
                completionHandler(nil)
                return
            }
            self?.recentDownloads.insert(url, at: 0)
            completionHandler(url)
        }
    }
    func downloadDidFinish(_ download: WKDownload) {
        downloads.removeValue(forKey: ObjectIdentifier(download))
        schedule()
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        downloads.removeValue(forKey: ObjectIdentifier(download))
        if (error as NSError).code != NSURLErrorCancelled {
            message("Download failed", error.localizedDescription)
        }
    }
}

extension Browser {
    private func dialog(_ web: WKWebView, _ frame: WKFrameInfo, _ text: String) -> NSAlert? {
        guard web === selected.view, window.attachedSheet == nil else { return nil }
        let alert = NSAlert()
        alert.messageText = frame.securityOrigin.host.isEmpty ? "Website" : frame.securityOrigin.host
        alert.informativeText = String(text.prefix(1024))
        alert.addButton(withTitle: "OK")
        return alert
    }
    func webView(
        _ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void
    ) {
        guard let alert = dialog(webView, frame, message) else {
            completionHandler()
            return
        }
        alert.beginSheetModal(for: window) { _ in completionHandler() }
    }
    func webView(
        _ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void
    ) {
        guard let alert = dialog(webView, frame, message) else {
            completionHandler(false)
            return
        }
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { completionHandler($0 == .alertFirstButtonReturn) }
    }
    func webView(
        _ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
        initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void
    ) {
        guard let alert = dialog(webView, frame, prompt) else {
            completionHandler(nil)
            return
        }
        let text = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        text.stringValue = defaultText ?? ""
        alert.accessoryView = text
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) {
            completionHandler($0 == .alertFirstButtonReturn ? text.stringValue : nil)
        }
    }
    func webView(
        _ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
        decisionHandler: @escaping (WKPermissionDecision) -> Void
    ) {
        decisionHandler(.deny)
    }
}
