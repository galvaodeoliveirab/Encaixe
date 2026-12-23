import AppKit
import EncaixeCore
import ServiceManagement

final class Settings: ObservableObject {
    static let shared = Settings()
    private let store = UserDefaults.standard

    @Published var shortcuts: [WindowAction: Shortcut] { didSet { saveShortcuts() } }
    @Published var gap: CGFloat { didSet { store.set(Double(gap), forKey: "gap") } }
    @Published var dragSnap: Bool { didSet { store.set(dragSnap, forKey: "dragSnap") } }
    /// ⇧ sempre inverte: se ligado, só encaixa com ⇧; se desligado, ⇧ deixa mover livremente.
    @Published var snapNeedsShift: Bool { didSet { store.set(snapNeedsShift, forKey: "snapNeedsShift") } }
    @Published private(set) var mosaicID: String? { didSet { store.set(mosaicID, forKey: "mosaic") } }
    @Published var showInMenuBar: Bool { didSet { store.set(showInMenuBar, forKey: "showInMenuBar") } }
    @Published private(set) var opensAtLogin = false
    @Published private(set) var systemTiling = Settings.systemEdgeTiling
    @Published var recording: WindowAction?
    @Published var failed: Set<WindowAction> = []

    var mosaic: Mosaic? { Mosaic.named(mosaicID) }

    /// Escolher um mosaico só faz sentido com o encaixe ao arrastar ligado.
    func choose(_ mosaic: Mosaic?) {
        mosaicID = mosaic?.id
        if mosaic != nil { dragSnap = true }
    }

    // MARK: Encaixe do próprio macOS (15+), ligado por padrão

    private static let windowManager = "com.apple.WindowManager" as CFString

    private static var systemEdgeTiling: Bool {
        guard #available(macOS 15, *) else { return false }
        CFPreferencesAppSynchronize(windowManager)
        return CFPreferencesCopyAppValue("EnableTilingByEdgeDrag" as CFString, windowManager) as? Bool ?? true
    }

    func disableSystemTiling() {
        for key in ["EnableTilingByEdgeDrag", "EnableTopTilingByEdgeDrag", "EnableTilingOptionAccelerator"] {
            CFPreferencesSetAppValue(key as CFString, kCFBooleanFalse, Self.windowManager)
        }
        refresh()
    }

    private init() {
        if let data = store.data(forKey: "shortcuts"),
           let saved = try? JSONDecoder().decode([String: Shortcut].self, from: data) {
            shortcuts = Dictionary(uniqueKeysWithValues: saved.compactMap { k, v in WindowAction(rawValue: k).map { ($0, v) } })
        } else {
            shortcuts = Shortcut.defaults
        }
        gap = store.double(forKey: "gap")
        // Evita dois encaixes disputando a mesma janela na primeira abertura.
        dragSnap = store.object(forKey: "dragSnap") as? Bool ?? !Self.systemEdgeTiling
        snapNeedsShift = store.bool(forKey: "snapNeedsShift")
        mosaicID = store.string(forKey: "mosaic")
        showInMenuBar = store.object(forKey: "showInMenuBar") as? Bool ?? true
        refresh()
    }

    private func saveShortcuts() {
        let raw = Dictionary(uniqueKeysWithValues: shortcuts.map { ($0.key.rawValue, $0.value) })
        store.set(try? JSONEncoder().encode(raw), forKey: "shortcuts")
    }

    func assign(_ shortcut: Shortcut, to action: WindowAction) {
        var s = shortcuts.filter { $0.value != shortcut }  // um atalho pertence a uma única ação
        s[action] = shortcut
        shortcuts = s
    }

    /// Estas opções também mudam nos Ajustes do Sistema, então são relidas.
    func refresh() {
        opensAtLogin = SMAppService.mainApp.status == .enabled
        systemTiling = Self.systemEdgeTiling
    }

    func setOpensAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSAlert(error: error).runModal()
        }
        refresh()
    }
}
