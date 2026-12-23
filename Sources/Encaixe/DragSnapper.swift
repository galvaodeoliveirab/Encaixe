import AppKit
import EncaixeCore

/// Encaixa janelas arrastadas: nas zonas do mosaico escolhido ou, sem mosaico, nas bordas da tela.
final class DragSnapper {
    private let manager: WindowManager
    private let settings = Settings.shared
    private let overlay = ZonesOverlay()
    private var monitor: Any?
    private var drag: (window: AXWindow, detector: DragDetector)?
    private var target: (frame: CGRect, area: CGRect)?
    private var lastCheck: TimeInterval = 0

    init(manager: WindowManager) { self.manager = manager }

    func setEnabled(_ on: Bool) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        reset()
        guard on else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .flagsChanged]) { [weak self] in self?.handle($0) }
    }

    private func handle(_ event: NSEvent) {
        let m = NSEvent.mouseLocation
        let point = CGPoint(x: m.x, y: Display.primaryHeight - m.y)
        switch event.type {
        case .leftMouseDown:
            reset()
            guard AXIsProcessTrusted(), let w = AXWindow.at(point), let f = w.frame, !w.isFullScreen else { return }
            drag = (w, DragDetector(start: f))
        case .leftMouseDragged:
            detectMove(at: event.timestamp)
            updateTarget(point, shift: event.modifierFlags.contains(.shift))
        case .flagsChanged:
            updateTarget(point, shift: event.modifierFlags.contains(.shift))
        case .leftMouseUp:
            if let target, let window = drag?.window {
                // Espera o macOS terminar o arraste antes de mudar o frame.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [manager] in
                    manager.place(window, at: target.frame, in: target.area)
                }
            }
            reset()
        default: break
        }
    }

    /// Lê o frame no máximo 20 vezes por segundo, só até saber se a janela está sendo movida.
    private func detectMove(at time: TimeInterval) {
        guard let d = drag, d.detector.state == .undecided, time - lastCheck > 0.05 else { return }
        lastCheck = time
        if let now = d.window.frame { drag?.detector.update(now) }
    }

    private func updateTarget(_ point: CGPoint, shift: Bool) {
        guard let drag, drag.detector.state == .moving else { return }
        // ⇧ inverte o comportamento escolhido nos ajustes.
        guard shift == settings.snapNeedsShift,
              let display = Display.all.first(where: { $0.full.insetBy(dx: -1, dy: -1).contains(point) }) else { return hide() }
        let area = display.usable
        if let mosaic = settings.mosaic {
            let frames = mosaic.frames(in: area, gap: settings.gap)
            let index = mosaic.zoneIndex(at: point, in: area)
            target = (frames[index], area)
            overlay.show(frames, highlighted: index, area: area)
        } else if let action = Layout.snapAction(at: point, screen: display.full),
                  let frame = Layout.frame(for: action, window: .zero, area: area, gap: settings.gap) {
            target = (frame, area)
            overlay.show([frame], highlighted: 0, area: area)
        } else {
            hide()
        }
    }

    private func hide() {
        target = nil
        overlay.hide()
    }

    private func reset() {
        hide()
        drag = nil
    }
}

/// Prévia transparente das zonas por cima da tela, sem interferir no mouse.
final class ZonesOverlay {
    private let view = ZonesView()
    private lazy var panel: NSPanel = {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.canHide = false
        p.ignoresMouseEvents = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        p.contentView = view
        return p
    }()

    /// `frames` e `area` em coordenadas de Acessibilidade.
    func show(_ frames: [CGRect], highlighted: Int, area: CGRect) {
        let local = frames.map { $0.offsetBy(dx: -area.minX, dy: -area.minY) }
        let screenFrame = Layout.flip(area, primaryHeight: Display.primaryHeight)
        if panel.frame != screenFrame { panel.setFrame(screenFrame, display: false) }
        view.update(local, highlighted: highlighted)
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func hide() {
        if panel.isVisible { panel.orderOut(nil) }
    }
}

final class ZonesView: NSView {
    private var zones: [CGRect] = []
    private var highlighted = 0

    override var isFlipped: Bool { true }

    func update(_ zones: [CGRect], highlighted: Int) {
        guard zones != self.zones || highlighted != self.highlighted else { return }
        self.zones = zones
        self.highlighted = highlighted
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        for (i, zone) in zones.enumerated() {
            let on = i == highlighted
            let path = NSBezierPath(roundedRect: zone.insetBy(dx: 5, dy: 5), xRadius: 12, yRadius: 12)
            path.lineWidth = on ? 3 : 1.5
            NSColor.controlAccentColor.withAlphaComponent(on ? 0.38 : 0.12).setFill()
            path.fill()
            NSColor.controlAccentColor.withAlphaComponent(on ? 1 : 0.55).setStroke()
            path.stroke()
        }
    }
}
