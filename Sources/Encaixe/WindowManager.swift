import AppKit
import ApplicationServices
import EncaixeCore

/// Janela de outro app, acessada pela API de Acessibilidade.
struct AXWindow: Hashable {
    let element: AXUIElement

    static func == (a: AXWindow, b: AXWindow) -> Bool { CFEqual(a.element, b.element) }
    func hash(into h: inout Hasher) { h.combine(CFHash(element)) }

    static func focused() -> AXWindow? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier, pid != getpid() else { return nil }
        return copyElement(AXUIElementCreateApplication(pid), kAXFocusedWindowAttribute).map(AXWindow.init)
    }

    static func at(_ p: CGPoint) -> AXWindow? {
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(p.x), Float(p.y), &hit) == .success,
              let hit else { return nil }
        var role: CFTypeRef?
        AXUIElementCopyAttributeValue(hit, kAXRoleAttribute as CFString, &role)
        let window = role as? String == kAXWindowRole ? hit : copyElement(hit, kAXWindowAttribute)
        guard let window else { return nil }
        var pid: pid_t = 0
        AXUIElementGetPid(window, &pid)
        return pid == getpid() ? nil : AXWindow(element: window)
    }

    var isFullScreen: Bool {
        var v: CFTypeRef?
        AXUIElementCopyAttributeValue(element, "AXFullScreen" as CFString, &v)
        return v as? Bool ?? false
    }

    var frame: CGRect? {
        var p: CFTypeRef?, s: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &p) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &s) == .success,
              let p, let s, CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var r = CGRect.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &r.origin)
        AXValueGetValue(s as! AXValue, .cgSize, &r.size)
        return r
    }

    func setFrame(_ r: CGRect, in area: CGRect) {
        // Com essa opção ligada, alguns apps animam a mudança e ignoram parte dela.
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        let app = AXUIElementCreateApplication(pid)
        let key = "AXEnhancedUserInterface" as CFString
        var enhanced: CFTypeRef?
        AXUIElementCopyAttributeValue(app, key, &enhanced)
        let wasEnhanced = enhanced as? Bool ?? false
        if wasEnhanced { AXUIElementSetAttributeValue(app, key, kCFBooleanFalse) }
        defer { if wasEnhanced { AXUIElementSetAttributeValue(app, key, kCFBooleanTrue) } }

        // O macOS limita o tamanho à tela atual, então ele é reaplicado depois de mover.
        set(size: r.size)
        set(position: r.origin)
        set(size: r.size)

        // Apps com tamanho mínimo podem ficar maiores que o pedido: evita sair da tela.
        if let actual = frame, actual.width > r.width + 1 || actual.height > r.height + 1 {
            let fixed = Layout.clamp(CGRect(origin: r.origin, size: actual.size), in: area)
            if fixed.origin != actual.origin { set(position: fixed.origin) }
        }
    }

    private func set(position: CGPoint) {
        var p = position
        if let v = AXValueCreate(.cgPoint, &p) { AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, v) }
    }

    private func set(size: CGSize) {
        var s = size
        if let v = AXValueCreate(.cgSize, &s) { AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, v) }
    }

    private static func copyElement(_ e: AXUIElement, _ attribute: String) -> AXUIElement? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, attribute as CFString, &v) == .success,
              let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }
}

/// Tela em coordenadas de Acessibilidade.
struct Display {
    let full: CGRect
    let usable: CGRect

    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    /// Telas da esquerda para a direita.
    static var all: [Display] {
        let h = primaryHeight
        return NSScreen.screens
            .map { Display(full: Layout.flip($0.frame, primaryHeight: h), usable: Layout.flip($0.visibleFrame, primaryHeight: h)) }
            .sorted { ($0.full.minX, $0.full.minY) < ($1.full.minX, $1.full.minY) }
    }
}

final class WindowManager {
    private struct Record {
        var original: CGRect
        var applied: CGRect
        var action: WindowAction?
        var step: Int
    }

    private var records: [AXWindow: Record] = [:]

    /// Coloca a janela em um lugar exato, como a zona de um mosaico.
    func place(_ window: AXWindow, at frame: CGRect, in area: CGRect) {
        guard let current = window.frame else { return }
        apply(frame, to: window, in: area, current: current, original: validRecord(window, current)?.original, action: nil)
    }

    func perform(_ action: WindowAction, on target: AXWindow? = nil) {
        guard let window = target ?? AXWindow.focused(), !window.isFullScreen, let current = window.frame else {
            NSSound.beep()
            return
        }
        let displays = Display.all
        func overlap(_ d: Display) -> CGFloat {
            let i = d.full.intersection(current)
            return i.isNull ? 0 : i.width * i.height
        }
        guard let index = displays.indices.max(by: { overlap(displays[$0]) < overlap(displays[$1]) }) else { return }
        var area = displays[index].usable

        let record = validRecord(window, current)
        let step = target == nil && record?.action == action ? record!.step + 1 : 0

        let new: CGRect
        switch action {
        case .restore:
            guard let record else { return NSSound.beep() }
            window.setFrame(record.original, in: displays[index].usable)
            records[window] = nil
            return
        case .nextDisplay, .previousDisplay:
            guard displays.count > 1 else { return NSSound.beep() }
            let offset = action == .nextDisplay ? 1 : displays.count - 1
            let destination = displays[(index + offset) % displays.count].usable
            new = Layout.move(current, from: area, to: destination)
            area = destination
        default:
            guard let r = Layout.frame(for: action, window: current, area: area, step: step,
                                       gap: Settings.shared.gap) else { return }
            new = r
        }

        apply(new, to: window, in: area, current: current, original: record?.original, action: action, step: step)
    }

    private func apply(_ new: CGRect, to window: AXWindow, in area: CGRect, current: CGRect,
                       original: CGRect?, action: WindowAction?, step: Int = 0) {
        window.setFrame(new, in: area)
        if records.count > 300 { records.removeAll() }  // janelas já fechadas
        records[window] = Record(original: original ?? current, applied: window.frame ?? new, action: action, step: step)
    }

    /// Se a janela não está onde a deixamos, o usuário a moveu: recomeça o histórico.
    private func validRecord(_ window: AXWindow, _ current: CGRect) -> Record? {
        records[window].flatMap { near($0.applied, current) ? $0 : nil }
    }

    private func near(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 3 && abs(a.minY - b.minY) < 3 && abs(a.width - b.width) < 3 && abs(a.height - b.height) < 3
    }
}
