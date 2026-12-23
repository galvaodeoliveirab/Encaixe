import AppKit

/// Fechar a janela deixa o Encaixe ativo mesmo sem nada na tela, e os atalhos não teriam
/// uma janela para mover. Isto devolve o foco ao app que estava em uso.
enum Focus {
    private static var previous: NSRunningApplication?

    static func startTracking() {
        remember(NSWorkspace.shared.frontmostApplication)
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
            remember(note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
        }
    }

    private static func remember(_ app: NSRunningApplication?) {
        if let app, app != .current { previous = app }
    }

    /// Espera a janela terminar de fechar.
    static func giveBack() {
        DispatchQueue.main.async {
            guard NSApp.isActive, let previous, !previous.isTerminated else { return }
            NSApp.yieldActivation(to: previous)
            previous.activate(from: .current)
        }
    }
}
