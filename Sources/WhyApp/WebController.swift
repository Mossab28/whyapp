import AppKit
import WebKit

/// Le WhatsApp Web officiel dans une vue WebKit, avec la couche de transcription.
final class WebController: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler,
    WKScriptMessageHandlerWithReply, WKDownloadDelegate
{
    static let home = URL(string: "https://web.whatsapp.com/")!
    static let host = "web.whatsapp.com"
    // WhatsApp Web ne s'ouvre que dans un navigateur qu'il reconnait : on se presente comme Safari.
    static let userAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"

    let view: WKWebView
    private var titleObservation: NSKeyValueObservation?

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.isElementFullscreenEnabled = true
        view = WKWebView(frame: .zero, configuration: config)
        super.init()

        let ucc = config.userContentController
        ucc.addUserScript(WKUserScript(source: Assets.text("notify.js"), injectionTime: .atDocumentStart,
                                       forMainFrameOnly: true, in: .page))
        ucc.addUserScript(WKUserScript(source: Assets.injectScript(), injectionTime: .atDocumentEnd,
                                       forMainFrameOnly: true, in: .page))
        ucc.addScriptMessageHandler(self, contentWorld: .page, name: "wtTranscribe")
        ucc.addScriptMessageHandler(self, contentWorld: .page, name: "wtStyle")
        ucc.add(self, contentWorld: .page, name: "wtNotify")
        ucc.add(self, contentWorld: .page, name: "wtLog")

        view.customUserAgent = Self.userAgent
        view.navigationDelegate = self
        view.uiDelegate = self
        view.allowsBackForwardNavigationGestures = false
        if #available(macOS 13.3, *) { view.isInspectable = true }
        titleObservation = view.observe(\.title, options: [.new]) { webView, _ in
            DispatchQueue.main.async { Dock.updateBadge(fromTitle: webView.title) }
        }
        view.load(URLRequest(url: Self.home))
    }

    func reload() { view.reload() }

    func zoom(by delta: CGFloat) {
        view.pageZoom = delta == 0 ? 1 : min(2, max(0.6, view.pageZoom + delta))
    }

    func notificationClicked(_ id: String) {
        view.evaluateJavaScript("window.__wtNotifClick && window.__wtNotifClick(\(Assets.jsString(id)))")
    }

    private func fromWhatsApp(_ message: WKScriptMessage) -> Bool {
        message.frameInfo.isMainFrame && message.frameInfo.securityOrigin.host == Self.host
    }

    // MARK: messages de la page

    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void)
    {
        if message.name == "wtStyle" {
            guard fromWhatsApp(message), let body = message.body as? [String: Any] else { return replyHandler(nil, "requete") }
            if let items = body["add"] as? [[String]] {
                Style.shared.add(items)
                return replyHandler(true, nil)
            }
            if let n = body["seedAt"] as? Int {
                Style.shared.setSeedAt(n)
                return replyHandler(true, nil)
            }
            return replyHandler(Style.shared.load(), nil)
        }
        guard fromWhatsApp(message),
              let body = message.body as? [String: Any],
              let b64 = body["audio"] as? String,
              let audio = Data(base64Encoded: b64)
        else { return replyHandler(nil, "requete") }
        Task {
            do {
                let text = try await Transcriber.shared.transcribe(audio)
                await MainActor.run { replyHandler(["text": text], nil) }
            } catch {
                NSLog("WhyApp transcription: \(error)")
                await MainActor.run { replyHandler(nil, "transcription") }
            }
        }
    }

    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        guard fromWhatsApp(message) else { return }
        if message.name == "wtLog" {
            NSLog("WhyApp page: %@", String(describing: message.body))
            return
        }
        guard let body = message.body as? [String: Any] else { return }
        if let closed = body["close"] as? String {
            Notifier.shared.remove(id: closed)
        } else if let id = body["id"] as? String {
            Notifier.shared.post(id: id, title: body["title"] as? String ?? "WhatsApp",
                                 body: body["body"] as? String ?? "")
        }
    }

    // MARK: navigation

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void)
    {
        if action.shouldPerformDownload { return decisionHandler(.download) }
        guard let url = action.request.url else { return decisionHandler(.allow) }
        // un fichier lache hors de la zone de depot : WebKit voudrait l'ouvrir, on ne fait rien
        if url.isFileURL { return decisionHandler(.cancel) }
        let inApp = url.host == Self.host || ["about", "blob", "data"].contains(url.scheme ?? "")
        if !inApp, action.navigationType == .linkActivated || action.targetFrame?.isMainFrame == true {
            NSWorkspace.shared.open(url)
            return decisionHandler(.cancel)
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void)
    {
        decisionHandler(response.canShowMIMEType ? .allow : .download)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    // MARK: fenetres, fichiers, micro

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView?
    {
        if let url = action.request.url { NSWorkspace.shared.open(url) }
        return nil
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void)
    {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.canChooseFiles = true
        panel.begin { completionHandler($0 == .OK ? panel.urls : nil) }
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void)
    {
        decisionHandler(origin.host == Self.host ? .grant : .deny)
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void)
    {
        let alert = NSAlert()
        alert.messageText = message
        alert.runModal()
        completionHandler()
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void)
    {
        let alert = NSAlert()
        alert.messageText = message
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Annuler")
        completionHandler(alert.runModal() == .alertFirstButtonReturn)
    }

    // MARK: telechargements vers ~/Downloads

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String, completionHandler: @escaping (URL?) -> Void)
    {
        let dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        let name = suggestedFilename.isEmpty ? "WhatsApp" : suggestedFilename
        var dest = dir.appendingPathComponent(name)
        let base = dest.deletingPathExtension().lastPathComponent
        let ext = dest.pathExtension
        var n = 1
        while FileManager.default.fileExists(atPath: dest.path) {
            dest = dir.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)")
            n += 1
        }
        completionHandler(dest)
    }

    func downloadDidFinish(_ download: WKDownload) {}
}

enum Dock {
    static func updateBadge(fromTitle title: String?) {
        let count = title.flatMap { t -> String? in
            guard let r = t.range(of: #"^\((\d+)\)"#, options: .regularExpression) else { return nil }
            return t[r].trimmingCharacters(in: CharacterSet(charactersIn: "()"))
        }
        NSApp.dockTile.badgeLabel = count
    }
}

enum Assets {
    static func text(_ name: String) -> String {
        let candidates = [
            Bundle.main.resourceURL?.appendingPathComponent(name),
            URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .appendingPathComponent("../../Resources/\(name)").standardized,
        ]
        for case let url? in candidates {
            if let s = try? String(contentsOf: url, encoding: .utf8) { return s }
        }
        NSLog("WhyApp : ressource introuvable \(name)")
        return ""
    }

    /// La transcription, le glisser-deposer et l'autocompletion, precedes de leur feuille de style.
    static func injectScript() -> String {
        let css = jsString(text("inject.css"))
        return "(()=>{const s=document.createElement('style');s.id='wt-style';s.textContent=\(css);"
            + "(document.head||document.documentElement).appendChild(s);})();\n"
            + ["inject.js", "drop.js", "complete.js"].map { text($0) }.joined(separator: "\n;\n")
    }

    static func jsString(_ s: String) -> String {
        let data = try? JSONSerialization.data(withJSONObject: [s])
        let arr = data.flatMap { String(data: $0, encoding: .utf8) } ?? "[\"\"]"
        return String(arr.dropFirst().dropLast())
    }
}
