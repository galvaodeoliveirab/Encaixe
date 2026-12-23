import AppKit
import ApplicationServices
import Combine
import EncaixeCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = Settings.shared
    private let manager = WindowManager()
    private let hotKeys = HotKeyCenter()
    private lazy var snapper = DragSnapper(manager: manager)
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private lazy var mainWindow = MainWindowController(requestAccess: { [weak self] in self?.openAccessSettings() })
    private var subscriptions: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Um app travado não pode congelar o Encaixe.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1)
        Focus.startTracking()

        statusItem.button?.image = NSImage(systemSymbolName: "rectangle.split.2x1", accessibilityDescription: "Encaixe")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        hotKeys.onAction = { [weak self] in self?.run($0) }
        // Os atalhos ficam suspensos enquanto um novo é gravado.
        settings.$shortcuts.combineLatest(settings.$recording).sink { [weak self] shortcuts, recording in
            guard let self else { return }
            let failed = self.hotKeys.register(recording == nil ? shortcuts : [:])
            if !failed.isEmpty { NSLog("Atalhos não registrados: %@", failed.map(\.rawValue).joined(separator: ", ")) }
            DispatchQueue.main.async { self.settings.failed = failed }
        }.store(in: &subscriptions)
        settings.$dragSnap.sink { [weak self] in self?.snapper.setEnabled($0) }.store(in: &subscriptions)

        settings.$showInMenuBar.sink { [weak self] in self?.statusItem.isVisible = $0 }.store(in: &subscriptions)

        requestAccess()

        // Aberto pelo usuário: mostra a janela. Aberto com o Mac: fica quieto em segundo plano.
        let event = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !atLogin { mainWindow.show() }
    }

    private func requestAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    /// O aviso do sistema só aparece uma vez; depois disso é preciso abrir os Ajustes diretamente.
    @objc private func openAccessSettings() {
        requestAccess()  // garante que o app apareça na lista
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    private func run(_ action: WindowAction) {
        AXIsProcessTrusted() ? manager.perform(action) : openAccessSettings()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !AXIsProcessTrusted() {
            add("⚠️ Permitir acesso à Acessibilidade…", #selector(openAccessSettings), to: menu)
            menu.addItem(.separator())
        }
        add("Abrir o Encaixe…", #selector(openMainWindow), to: menu)
        let mosaics = NSMenu()
        for mosaic in [nil] + Mosaic.all.map(Optional.some) {
            let item = add(mosaic?.name ?? "Nenhum", #selector(chooseMosaic), to: mosaics)
            item.representedObject = mosaic?.id
            item.state = settings.mosaicID == mosaic?.id ? .on : .off
            if mosaic == nil { mosaics.addItem(.separator()) }
        }
        let parent = NSMenuItem(title: "Mosaico", action: nil, keyEquivalent: "")
        parent.submenu = mosaics
        menu.addItem(parent)
        menu.addItem(.separator())

        for group in WindowAction.groups {
            for action in group {
                let item = add(action.title, #selector(menuAction), to: menu)
                item.representedObject = action.rawValue
                if let s = settings.shortcuts[action] {
                    item.keyEquivalent = s.menuKey
                    item.keyEquivalentModifierMask = s.modifiers
                }
            }
            menu.addItem(.separator())
        }
        let quit = NSMenuItem(title: "Sair do Encaixe", action: #selector(NSApplication.terminate), keyEquivalent: "")
        menu.addItem(quit)
    }

    @discardableResult
    private func add(_ title: String, _ selector: Selector, to menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return item
    }

    @objc private func menuAction(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let action = WindowAction(rawValue: raw) { run(action) }
    }

    @objc private func chooseMosaic(_ sender: NSMenuItem) {
        settings.choose(Mosaic.named(sender.representedObject as? String))
    }

    @objc private func openMainWindow() { mainWindow.show() }

    /// Abrir pelos Aplicativos ou pelo Spotlight com o app já rodando, mesmo sem o ícone na barra.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openMainWindow()
        return false
    }

    /// Fechar a janela não encerra o app.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
