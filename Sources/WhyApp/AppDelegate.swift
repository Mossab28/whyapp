import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private var web: WebController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = Menu.build()
        web = WebController()
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1240, height: 840),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "WhyApp"
        window.minSize = NSSize(width: 760, height: 520)
        window.contentView = web.view
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setFrameAutosaveName("WhyAppMain")
        if !window.setFrameUsingName("WhyAppMain") { window.center() }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        Notifier.shared.setup { [weak self] id in
            self?.showWindow()
            self?.web.notificationClicked(id)
        }
    }

    // Fermer la fenetre la cache : l'app reste connectee et continue de notifier.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }

    @objc func reloadPage(_ sender: Any?) { web.reload() }
    @objc func zoomIn(_ sender: Any?) { web.zoom(by: 0.1) }
    @objc func zoomOut(_ sender: Any?) { web.zoom(by: -0.1) }
    @objc func zoomReset(_ sender: Any?) { web.zoom(by: 0) }
    @objc func showMainWindow(_ sender: Any?) { showWindow() }

    private func showWindow() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

enum Menu {
    static func build() -> NSMenu {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Masquer WhyApp", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let others = appMenu.addItem(withTitle: "Masquer les autres", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        others.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quitter WhyApp", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        add(appMenu, title: "WhyApp", to: main)

        let edit = NSMenu(title: "Édition")
        edit.addItem(withTitle: "Annuler", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Rétablir", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Couper", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copier", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Coller", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Tout sélectionner", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        add(edit, title: "Édition", to: main)

        let view = NSMenu(title: "Présentation")
        view.addItem(withTitle: "Recharger", action: #selector(AppDelegate.reloadPage(_:)), keyEquivalent: "r")
        view.addItem(.separator())
        view.addItem(withTitle: "Agrandir", action: #selector(AppDelegate.zoomIn(_:)), keyEquivalent: "+")
        view.addItem(withTitle: "Réduire", action: #selector(AppDelegate.zoomOut(_:)), keyEquivalent: "-")
        view.addItem(withTitle: "Taille réelle", action: #selector(AppDelegate.zoomReset(_:)), keyEquivalent: "0")
        add(view, title: "Présentation", to: main)

        let win = NSMenu(title: "Fenêtre")
        win.addItem(withTitle: "Placer dans le Dock", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        win.addItem(withTitle: "Fermer", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        win.addItem(.separator())
        win.addItem(withTitle: "WhyApp", action: #selector(AppDelegate.showMainWindow(_:)), keyEquivalent: "1")
        add(win, title: "Fenêtre", to: main)
        NSApp.windowsMenu = win

        return main
    }

    private static func add(_ menu: NSMenu, title: String, to main: NSMenu) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        main.addItem(item)
    }
}
