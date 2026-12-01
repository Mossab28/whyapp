// Rend visuel.html en PNG 2x : swift render.swift visuel.html sortie.png 1280 800
import AppKit
import WebKit

let args = CommandLine.arguments
let html = URL(fileURLWithPath: args[1]), out = URL(fileURLWithPath: args[2])
let W = CGFloat(Double(args[3])!), H = CGFloat(Double(args[4])!)

final class R: NSObject, WKNavigationDelegate {
    let web = WKWebView(frame: NSRect(x: 0, y: 0, width: W, height: H))
    let win = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: W, height: H), styleMask: [.borderless], backing: .buffered, defer: false)
    func go() { web.setValue(false, forKey: "drawsBackground"); win.backgroundColor = .clear; win.isOpaque = false; win.contentView = web; win.orderBack(nil); web.navigationDelegate = self; web.loadFileURL(html, allowingReadAccessTo: html.deletingLastPathComponent()) }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        w.evaluateJavaScript("document.fonts.ready.then(() => document.fonts.size)") { _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                let cfg = WKSnapshotConfiguration(); cfg.rect = NSRect(x: 0, y: 0, width: W, height: H); cfg.snapshotWidth = NSNumber(value: Double(W))
                w.takeSnapshot(with: cfg) { img, err in
                    guard let img, let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print("echec", err as Any); exit(1) }
                    let rep = NSBitmapImageRep(cgImage: cg)
                    try! rep.representation(using: .png, properties: [:])!.write(to: out)
                    print("ok", cg.width, "x", cg.height); exit(0)
                }
            }
        }
    }
}
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let r = R(); r.go()
app.run()
