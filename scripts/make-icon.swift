// Gera Resources/AppIcon.icns. Uso: swift scripts/make-icon.swift (na raiz do projeto)
import AppKit

func color(_ hex: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func render(_ px: Int) -> Data {
    let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let k = CGFloat(px) / 1024
    c.scaleBy(x: k, y: k)
    func path(_ r: CGRect, _ radius: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil) }
    func fill(_ p: CGPath, _ top: Int, _ bottom: Int) {
        let b = p.boundingBox
        c.saveGState(); c.addPath(p); c.clip()
        c.drawLinearGradient(CGGradient(colorsSpace: space, colors: [color(top), color(bottom)] as CFArray, locations: nil)!,
                             start: CGPoint(x: b.midX, y: b.maxY), end: CGPoint(x: b.midX, y: b.minY), options: [])
        c.restoreGState()
    }
    // Sombras do CoreGraphics ignoram a escala do contexto, por isso o * k.
    func shadow(_ p: CGPath, dy: CGFloat, blur: CGFloat, alpha: CGFloat) {
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -dy * k), blur: blur * k, color: color(0x001040, alpha))
        c.setFillColor(color(0x1A4FE0)); c.addPath(p); c.fillPath()
        c.restoreGState()
    }
    let base = path(CGRect(x: 100, y: 100, width: 824, height: 824), 186)
    shadow(base, dy: 12, blur: 26, alpha: 0.35)
    fill(base, 0x4BA3FF, 0x1B3FD6)

    // Uma janela grande à esquerda e duas encaixadas à direita.
    let big = path(CGRect(x: 232, y: 262, width: 268, height: 500), 48)
    let top = path(CGRect(x: 536, y: 530, width: 256, height: 232), 48)
    let low = path(CGRect(x: 536, y: 262, width: 256, height: 232), 48)
    shadow(big, dy: 10, blur: 28, alpha: 0.3)
    fill(big, 0xFFFFFF, 0xE3EEFF)
    c.setFillColor(color(0xFFFFFF, 0.42))
    c.addPath(top); c.fillPath()
    c.addPath(low); c.fillPath()
    let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let set = fm.temporaryDirectory.appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try fm.createDirectory(at: set, withIntermediateDirectories: true)
for s in [16, 32, 128, 256, 512] {
    try render(s).write(to: set.appendingPathComponent("icon_\(s)x\(s).png"))
    try render(s * 2).write(to: set.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
try render(1024).write(to: URL(fileURLWithPath: "Resources/AppIcon.png"))
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", "Resources/AppIcon.icns"]
try p.run(); p.waitUntilExit()
try? fm.removeItem(at: set)
exit(p.terminationStatus)
