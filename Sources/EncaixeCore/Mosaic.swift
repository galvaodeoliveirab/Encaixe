import CoreGraphics

/// Divisão pronta da tela. As zonas são frações da área útil, com y para baixo,
/// e juntas cobrem a tela inteira sem sobreposição.
public struct Mosaic: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let zones: [CGRect]

    /// Cada coluna tem uma largura relativa e um número de linhas iguais.
    private init(_ id: String, _ name: String, columns: [(width: CGFloat, rows: Int)]) {
        let total = columns.reduce(0) { $0 + $1.width }
        var x: CGFloat = 0
        var zones: [CGRect] = []
        for c in columns {
            let h = 1 / CGFloat(c.rows)
            for r in 0..<c.rows {
                zones.append(CGRect(x: x / total, y: CGFloat(r) * h, width: c.width / total, height: h))
            }
            x += c.width
        }
        self.id = id
        self.name = name
        self.zones = zones
    }

    public static let all: [Mosaic] = [
        Mosaic("halves", "Duas metades", columns: [(1, 1), (1, 1)]),
        Mosaic("half-stack", "Metade e duas à direita", columns: [(1, 1), (1, 2)]),
        Mosaic("stack-half", "Duas à esquerda e metade", columns: [(1, 2), (1, 1)]),
        Mosaic("quarters", "Quatro cantos", columns: [(1, 2), (1, 2)]),
        Mosaic("wide-narrow", "Larga e estreita", columns: [(2, 1), (1, 1)]),
        Mosaic("narrow-wide", "Estreita e larga", columns: [(1, 1), (2, 1)]),
        Mosaic("wide-stack", "Larga e duas à direita", columns: [(2, 1), (1, 2)]),
        Mosaic("thirds", "Três colunas", columns: [(1, 1), (1, 1), (1, 1)]),
        Mosaic("center", "Centro largo", columns: [(1, 1), (2, 1), (1, 1)]),
        Mosaic("center-stacks", "Centro e quatro nos lados", columns: [(1, 2), (2, 1), (1, 2)]),
        Mosaic("columns4", "Quatro colunas", columns: [(1, 1), (1, 1), (1, 1), (1, 1)]),
    ]

    public static func named(_ id: String?) -> Mosaic? { all.first { $0.id == id } }

    /// Zona sob o ponteiro. Fora da área útil (barra de menus, Dock), vale a zona mais próxima.
    public func zoneIndex(at p: CGPoint, in area: CGRect) -> Int {
        let u = CGPoint(x: min(max((p.x - area.minX) / area.width, 0), 1),
                        y: min(max((p.y - area.minY) / area.height, 0), 1))
        func distance(_ z: CGRect) -> CGFloat { hypot(max(z.minX - u.x, 0, u.x - z.maxX), max(z.minY - u.y, 0, u.y - z.maxY)) }
        return zones.indices.min { distance(zones[$0]) < distance(zones[$1]) }!
    }

    /// Posição final de cada zona na tela.
    public func frames(in area: CGRect, gap: CGFloat) -> [CGRect] {
        zones.map { Layout.place($0, in: area, gap: gap) }
    }
}

/// Decide, a partir dos frames lidos durante um arraste, se a janela está sendo movida.
/// Selecionar texto não muda o frame, e redimensionar muda o tamanho.
public struct DragDetector {
    public enum State { case undecided, moving, notMoving }
    public private(set) var state = State.undecided
    private let start: CGRect
    private var unchanged = 0

    /// Distância mínima, para um clique tremido na barra de título não encaixar a janela.
    static let threshold: CGFloat = 12
    static let maxUnchanged = 20

    public init(start: CGRect) { self.start = start }

    public mutating func update(_ now: CGRect) {
        guard state == .undecided else { return }
        if abs(now.width - start.width) > 1 || abs(now.height - start.height) > 1 {
            state = .notMoving
        } else if hypot(now.minX - start.minX, now.minY - start.minY) >= Self.threshold {
            state = .moving
        } else if now.origin == start.origin {
            unchanged += 1
            if unchanged >= Self.maxUnchanged { state = .notMoving }
        }
    }
}
