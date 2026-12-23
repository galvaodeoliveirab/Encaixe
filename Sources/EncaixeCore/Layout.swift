import CoreGraphics

public enum WindowAction: String, CaseIterable, Codable {
    case leftHalf, rightHalf, topHalf, bottomHalf
    case topLeft, topRight, bottomLeft, bottomRight
    case firstThird, centerThird, lastThird, firstTwoThirds, lastTwoThirds
    case maximize, center, larger, smaller, restore
    case previousDisplay, nextDisplay

    public var title: String {
        switch self {
        case .leftHalf: return "Metade esquerda"
        case .rightHalf: return "Metade direita"
        case .topHalf: return "Metade superior"
        case .bottomHalf: return "Metade inferior"
        case .topLeft: return "Canto superior esquerdo"
        case .topRight: return "Canto superior direito"
        case .bottomLeft: return "Canto inferior esquerdo"
        case .bottomRight: return "Canto inferior direito"
        case .firstThird: return "Primeiro terço"
        case .centerThird: return "Terço central"
        case .lastThird: return "Último terço"
        case .firstTwoThirds: return "Primeiros dois terços"
        case .lastTwoThirds: return "Últimos dois terços"
        case .maximize: return "Maximizar"
        case .center: return "Centralizar"
        case .larger: return "Aumentar"
        case .smaller: return "Diminuir"
        case .restore: return "Restaurar"
        case .previousDisplay: return "Tela anterior"
        case .nextDisplay: return "Próxima tela"
        }
    }

    /// Ações agrupadas como aparecem no menu e nos ajustes.
    public static let groups: [[WindowAction]] = [
        [.leftHalf, .rightHalf, .topHalf, .bottomHalf],
        [.topLeft, .topRight, .bottomLeft, .bottomRight],
        [.firstThird, .centerThird, .lastThird, .firstTwoThirds, .lastTwoThirds],
        [.maximize, .center, .larger, .smaller, .restore],
        [.previousDisplay, .nextDisplay],
    ]
}

/// Geometria pura. Todas as coordenadas têm origem no canto superior esquerdo
/// da tela principal, com y crescendo para baixo (o sistema da API de Acessibilidade).
public enum Layout {
    /// Repetir uma metade alterna entre estas proporções.
    static let cycle: [CGFloat] = [1.0 / 2, 2.0 / 3, 1.0 / 3]
    static let resizeStep: CGFloat = 60
    static let minimumSize = CGSize(width: 240, height: 160)

    /// Converte entre as coordenadas do AppKit (origem embaixo) e as da Acessibilidade.
    public static func flip(_ r: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    /// Novo frame na área útil `area`. Retorna nil para ações que dependem de
    /// outras informações (restaurar e trocar de tela).
    public static func frame(for action: WindowAction, window: CGRect, area: CGRect,
                             step: Int = 0, gap: CGFloat = 0) -> CGRect? {
        let f = cycle[step % cycle.count]
        let third: CGFloat = 1.0 / 3
        // x, y, largura e altura como frações da área.
        let unit: CGRect
        switch action {
        case .leftHalf: unit = CGRect(x: 0, y: 0, width: f, height: 1)
        case .rightHalf: unit = CGRect(x: 1 - f, y: 0, width: f, height: 1)
        case .topHalf: unit = CGRect(x: 0, y: 0, width: 1, height: f)
        case .bottomHalf: unit = CGRect(x: 0, y: 1 - f, width: 1, height: f)
        case .topLeft: unit = CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        case .topRight: unit = CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
        case .bottomLeft: unit = CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5)
        case .bottomRight: unit = CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        case .firstThird: unit = CGRect(x: 0, y: 0, width: third, height: 1)
        case .centerThird: unit = CGRect(x: third, y: 0, width: third, height: 1)
        case .lastThird: unit = CGRect(x: 2 * third, y: 0, width: third, height: 1)
        case .firstTwoThirds: unit = CGRect(x: 0, y: 0, width: 2 * third, height: 1)
        case .lastTwoThirds: unit = CGRect(x: third, y: 0, width: 2 * third, height: 1)
        case .maximize: unit = CGRect(x: 0, y: 0, width: 1, height: 1)
        case .center:
            let size = CGSize(width: min(window.width, area.width), height: min(window.height, area.height))
            return CGRect(x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded(),
                          width: size.width, height: size.height)
        case .larger: return resized(window, by: resizeStep, in: area)
        case .smaller: return resized(window, by: -resizeStep, in: area)
        case .restore, .previousDisplay, .nextDisplay: return nil
        }
        return place(unit, in: area, gap: gap)
    }

    /// Mantém a posição e o tamanho relativos ao passar de uma tela para outra.
    public static func move(_ window: CGRect, from: CGRect, to: CGRect) -> CGRect {
        let sx = to.width / from.width, sy = to.height / from.height
        let r = CGRect(x: to.minX + (window.minX - from.minX) * sx, y: to.minY + (window.minY - from.minY) * sy,
                       width: min(window.width * sx, to.width), height: min(window.height * sy, to.height))
        return clamp(rounded(r), in: to)
    }

    /// Empurra o retângulo para dentro da área sem mudar o tamanho.
    public static func clamp(_ r: CGRect, in area: CGRect) -> CGRect {
        CGRect(x: max(area.minX, min(r.minX, area.maxX - r.width)),
               y: max(area.minY, min(r.minY, area.maxY - r.height)),
               width: r.width, height: r.height)
    }

    /// Ação para uma janela arrastada até `point`, ou nil longe das bordas de `screen`.
    public static func snapAction(at point: CGPoint, screen: CGRect,
                                  edge: CGFloat = 6, corner: CGFloat = 120) -> WindowAction? {
        let left = point.x - screen.minX, right = screen.maxX - point.x
        let top = point.y - screen.minY, bottom = screen.maxY - point.y
        guard min(left, right, top, bottom) <= edge else { return nil }

        if left <= corner && top <= corner { return .topLeft }
        if right <= corner && top <= corner { return .topRight }
        if left <= corner && bottom <= corner { return .bottomLeft }
        if right <= corner && bottom <= corner { return .bottomRight }
        if left <= edge { return .leftHalf }
        if right <= edge { return .rightHalf }
        if top <= edge { return .maximize }
        switch left / screen.width {
        case ..<(1.0 / 3): return .firstThird
        case ..<(2.0 / 3): return .centerThird
        default: return .lastThird
        }
    }

    static func place(_ unit: CGRect, in area: CGRect, gap: CGFloat) -> CGRect {
        // Metade do espaço em cada lado resulta em um espaço igual nas bordas e entre janelas.
        let a = area.insetBy(dx: gap / 2, dy: gap / 2)
        let r = CGRect(x: a.minX + unit.minX * a.width, y: a.minY + unit.minY * a.height,
                       width: unit.width * a.width, height: unit.height * a.height)
        return rounded(r.insetBy(dx: gap / 2, dy: gap / 2))
    }

    /// Arredonda as bordas (não o tamanho) para janelas vizinhas não deixarem frestas.
    private static func rounded(_ r: CGRect) -> CGRect {
        let x = r.minX.rounded(), y = r.minY.rounded()
        return CGRect(x: x, y: y, width: r.maxX.rounded() - x, height: r.maxY.rounded() - y)
    }

    private static func resized(_ w: CGRect, by delta: CGFloat, in area: CGRect) -> CGRect {
        let width = min(area.width, max(min(minimumSize.width, w.width), w.width + delta))
        let height = min(area.height, max(min(minimumSize.height, w.height), w.height + delta))
        return clamp(CGRect(x: (w.midX - width / 2).rounded(), y: (w.midY - height / 2).rounded(),
                            width: width, height: height), in: area)
    }
}
