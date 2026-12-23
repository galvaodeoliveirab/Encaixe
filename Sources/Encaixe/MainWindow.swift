import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Combine
import EncaixeCore
import SwiftUI

/// O app não tem menu principal, então a própria janela trata o ⌘W.
private final class MainWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class MainWindowController: NSObject, NSWindowDelegate {
    private let requestAccess: () -> Void
    private var window: NSWindow?

    init(requestAccess: @escaping () -> Void) { self.requestAccess = requestAccess }

    func show() {
        Settings.shared.refresh()
        if window == nil {
            let w = MainWindow(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable],
                               backing: .buffered, defer: false)
            let host = NSHostingView(rootView: MainView(requestAccess: requestAccess))
            w.title = "Encaixe"
            w.isReleasedWhenClosed = false
            w.contentView = host
            w.setContentSize(host.fittingSize)
            w.delegate = self
            w.center()
            window = w
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// O app segue em segundo plano; a janela é recriada quando for aberta de novo.
    func windowWillClose(_ notification: Notification) {
        Settings.shared.recording = nil
        window = nil
        Focus.giveBack()
    }
}

struct MainView: View {
    enum Tab: String, CaseIterable { case mosaics = "Mosaicos", shortcuts = "Atalhos", settings = "Ajustes" }

    let requestAccess: () -> Void
    @State var tab = Tab.mosaics
    @State private var trusted = AXIsProcessTrusted()
    @ObservedObject private var settings = Settings.shared
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 16) {
            Picker("", selection: $tab) {
                ForEach(Tab.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 320)

            if !trusted {
                notice("O Encaixe precisa da permissão de Acessibilidade para mover janelas.", button: "Permitir…", action: requestAccess)
            }
            if settings.systemTiling && settings.dragSnap {
                notice("O macOS também está encaixando janelas ao arrastar.", button: "Desativar no macOS", action: settings.disableSystemTiling)
            }

            Group {
                switch tab {
                case .mosaics: MosaicsView()
                case .shortcuts: ShortcutsView()
                case .settings: PreferencesView()
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)

            HStack {
                Text("Fechar esta janela não encerra o Encaixe.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Sair do Encaixe") { NSApp.terminate(nil) }
            }
        }
        .padding(20)
        .frame(width: 620, height: 640)
        .onReceive(tick) { _ in
            let now = AXIsProcessTrusted()
            if now != trusted { trusted = now }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in settings.refresh() }
    }

    private func notice(_ text: String, button: String, action: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(button, action: action)
        }
        .padding(12)
        .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct MosaicsView: View {
    @ObservedObject private var settings = Settings.shared
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(hint).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: columns, spacing: 12) {
                tile(nil)
                ForEach(Mosaic.all) { tile($0) }
            }
        }
    }

    private var hint: String {
        if !settings.dragSnap { return "O encaixe ao arrastar está desligado. Escolha um mosaico para ligá-lo." }
        if settings.mosaic == nil {
            return "Sem mosaico, arraste uma janela até uma borda ou canto da tela para encaixá-la. Os atalhos sempre funcionam."
        }
        return settings.snapNeedsShift
            ? "Segure ⇧ enquanto arrasta uma janela e solte sobre a área desejada. Os atalhos continuam funcionando."
            : "Arraste uma janela e solte sobre a área desejada. Segure ⇧ para mover sem encaixar. Os atalhos continuam funcionando."
    }

    private func tile(_ mosaic: Mosaic?) -> some View {
        let selected = settings.mosaicID == mosaic?.id
        let name = mosaic?.name ?? "Sem mosaico"
        return Button { settings.choose(mosaic) } label: {
            VStack(spacing: 8) {
                GeometryReader { g in
                    let area = CGRect(origin: .zero, size: g.size)
                    let zones = mosaic?.frames(in: area, gap: 3) ?? [area.insetBy(dx: 3, dy: 3)]
                    ForEach(zones.indices, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(selected ? Color.accentColor : Color.secondary.opacity(0.45))
                            .opacity(mosaic == nil ? 0.35 : 1)
                            .frame(width: zones[i].width, height: zones[i].height)
                            .offset(x: zones[i].minX, y: zones[i].minY)
                    }
                    if mosaic == nil {
                        Image(systemName: "nosign").foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(height: 62)
                Text(name).font(.caption).multilineTextAlignment(.center)
                    .frame(height: 28, alignment: .top)
            }
            .padding(10)
            .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct PreferencesView: View {
    @ObservedObject private var settings = Settings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            toggle("Mostrar na barra de menus",
                   "Sem o ícone, o Encaixe continua em segundo plano e tudo funciona. Para voltar aqui, abra o Encaixe pelos Aplicativos.",
                   $settings.showInMenuBar)
            Divider()
            toggle("Iniciar com o Mac", "Abre em segundo plano, sem mostrar esta janela.",
                   Binding(get: { settings.opensAtLogin }, set: { settings.setOpensAtLogin($0) }))
            Divider()
            toggle("Encaixar ao arrastar", "Usa as áreas do mosaico escolhido ou, sem mosaico, as bordas da tela.", $settings.dragSnap)
            toggle("Encaixar só com ⇧ pressionado",
                   "Desligado, toda janela arrastada encaixa, e segurar ⇧ deixa movê-la livremente.", $settings.snapNeedsShift)
                .disabled(!settings.dragSnap)
            Divider()
            Stepper("Espaço entre janelas: \(Int(settings.gap)) px", value: $settings.gap, in: 0...40, step: 2)
        }
        .padding(14)
        .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func toggle(_ title: String, _ detail: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
    }
}

private struct ShortcutsView: View {
    @ObservedObject private var settings = Settings.shared
    @State private var keyMonitor: Any?

    var body: some View {
        Form {
            ForEach(WindowAction.groups.indices, id: \.self) { i in
                Section { ForEach(WindowAction.groups[i], id: \.self, content: row) }
            }
            Button("Restaurar atalhos padrão") {
                stop()
                settings.shortcuts = Shortcut.defaults
            }
        }
        .formStyle(.grouped)
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func row(_ action: WindowAction) -> some View {
        HStack {
            Text(action.title)
            Spacer()
            if settings.failed.contains(action) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    .help("Este atalho já está em uso por outro app")
            }
            Button {
                settings.recording == action ? stop() : record(action)
            } label: {
                Text(settings.recording == action ? "Digite o atalho…" : settings.shortcuts[action]?.display ?? "Nenhum")
                    .frame(minWidth: 110)
            }
            .help("Clique para alterar")
            Button { settings.shortcuts[action] = nil } label: { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .accessibilityLabel("Remover atalho de \(action.title)")
                .disabled(settings.shortcuts[action] == nil)
        }
    }

    private func record(_ action: WindowAction) {
        stop()
        settings.recording = action
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let shortcut = Shortcut(Int(event.keyCode), event.modifierFlags)
            if Int(event.keyCode) == kVK_Escape {
                stop()
            } else if shortcut.modifiers.isDisjoint(with: [.control, .option, .command]) {
                NSSound.beep()  // sem modificador, o atalho bloquearia a digitação normal
            } else {
                settings.assign(shortcut, to: action)
                stop()
            }
            return nil
        }
    }

    private func stop() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if settings.recording != nil { settings.recording = nil }
    }
}
