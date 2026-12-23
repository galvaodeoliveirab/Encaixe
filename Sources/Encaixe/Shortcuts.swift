import AppKit
import Carbon.HIToolbox
import EncaixeCore

struct Shortcut: Codable, Hashable {
    var keyCode: Int
    var modifierBits: UInt

    var modifiers: NSEvent.ModifierFlags { .init(rawValue: modifierBits) }

    init(_ keyCode: Int, _ modifiers: NSEvent.ModifierFlags) {
        self.keyCode = keyCode
        modifierBits = modifiers.intersection([.control, .option, .shift, .command]).rawValue
    }

    var carbonModifiers: UInt32 {
        var m = 0
        if modifiers.contains(.control) { m |= controlKey }
        if modifiers.contains(.option) { m |= optionKey }
        if modifiers.contains(.shift) { m |= shiftKey }
        if modifiers.contains(.command) { m |= cmdKey }
        return UInt32(m)
    }

    /// Símbolo para exibição e caractere usado como atalho do NSMenuItem.
    private static let special: [Int: (String, String)] = [
        kVK_LeftArrow: ("←", "\u{F702}"), kVK_RightArrow: ("→", "\u{F703}"),
        kVK_UpArrow: ("↑", "\u{F700}"), kVK_DownArrow: ("↓", "\u{F701}"),
        kVK_Return: ("↩", "\r"), kVK_Delete: ("⌫", "\u{8}"), kVK_Space: ("Espaço", " "),
        kVK_Tab: ("⇥", "\t"), kVK_ForwardDelete: ("⌦", "\u{F728}"),
        kVK_Home: ("↖", "\u{F729}"), kVK_End: ("↘", "\u{F72B}"),
        kVK_PageUp: ("⇞", "\u{F72C}"), kVK_PageDown: ("⇟", "\u{F72D}"),
        kVK_F1: ("F1", "\u{F704}"), kVK_F2: ("F2", "\u{F705}"), kVK_F3: ("F3", "\u{F706}"),
        kVK_F4: ("F4", "\u{F707}"), kVK_F5: ("F5", "\u{F708}"), kVK_F6: ("F6", "\u{F709}"),
        kVK_F7: ("F7", "\u{F70A}"), kVK_F8: ("F8", "\u{F70B}"), kVK_F9: ("F9", "\u{F70C}"),
        kVK_F10: ("F10", "\u{F70D}"), kVK_F11: ("F11", "\u{F70E}"), kVK_F12: ("F12", "\u{F70F}"),
    ]

    var menuKey: String { Self.special[keyCode]?.1 ?? character }

    var display: String {
        var s = ""
        if modifiers.contains(.control) { s += "⌃" }
        if modifiers.contains(.option) { s += "⌥" }
        if modifiers.contains(.shift) { s += "⇧" }
        if modifiers.contains(.command) { s += "⌘" }
        return s + (Self.special[keyCode]?.0 ?? character.uppercased())
    }

    /// Caractere da tecla no layout de teclado atual (ABNT2, US etc.).
    private var character: String {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "?" }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var dead: UInt32 = 0, length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        data.withUnsafeBytes { buffer in
            _ = UCKeyTranslate(buffer.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(keyCode),
                               UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                               OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &length, &chars)
        }
        return length > 0 ? String(utf16CodeUnits: chars, count: length) : "?"
    }

    static let defaults: [WindowAction: Shortcut] = {
        let co: NSEvent.ModifierFlags = [.control, .option]
        let coc: NSEvent.ModifierFlags = [.control, .option, .command]
        return [
            .leftHalf: .init(kVK_LeftArrow, co), .rightHalf: .init(kVK_RightArrow, co),
            .topHalf: .init(kVK_UpArrow, co), .bottomHalf: .init(kVK_DownArrow, co),
            .topLeft: .init(kVK_ANSI_U, co), .topRight: .init(kVK_ANSI_I, co),
            .bottomLeft: .init(kVK_ANSI_J, co), .bottomRight: .init(kVK_ANSI_K, co),
            .firstThird: .init(kVK_ANSI_D, co), .centerThird: .init(kVK_ANSI_F, co),
            .lastThird: .init(kVK_ANSI_G, co), .firstTwoThirds: .init(kVK_ANSI_E, co),
            .lastTwoThirds: .init(kVK_ANSI_T, co),
            .maximize: .init(kVK_Return, co), .center: .init(kVK_ANSI_C, co),
            .larger: .init(kVK_ANSI_Equal, co), .smaller: .init(kVK_ANSI_Minus, co),
            .restore: .init(kVK_Delete, co),
            .previousDisplay: .init(kVK_LeftArrow, coc), .nextDisplay: .init(kVK_RightArrow, coc),
        ]
    }()
}

/// Atalhos globais via Carbon, que não exige permissão para monitorar o teclado.
final class HotKeyCenter {
    var onAction: (WindowAction) -> Void = { _ in }
    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let center = Unmanaged<HotKeyCenter>.fromOpaque(context!).takeUnretainedValue()
            center.onAction(WindowAction.allCases[Int(id.id)])
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    /// Substitui todos os atalhos e retorna as ações que não puderam ser registradas.
    @discardableResult
    func register(_ shortcuts: [WindowAction: Shortcut]) -> Set<WindowAction> {
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
        var failed: Set<WindowAction> = []
        for (i, action) in WindowAction.allCases.enumerated() {
            guard let s = shortcuts[action] else { continue }
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x454E_4358, id: UInt32(i))  // "ENCX"
            let status = RegisterEventHotKey(UInt32(s.keyCode), s.carbonModifiers, id, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { refs.append(ref) } else { failed.insert(action) }
        }
        return failed
    }
}
