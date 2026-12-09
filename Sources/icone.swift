// Gera o ícone da app (PNG 1024): swift Sources/icone.swift <saida.png>
import AppKit

let lado: CGFloat = 1024
let img = NSImage(size: NSSize(width: lado, height: lado))
img.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext
let margem: CGFloat = 100
let caixa = NSRect(x: margem, y: margem, width: lado - 2 * margem, height: lado - 2 * margem)
let forma = NSBezierPath(roundedRect: caixa, xRadius: 185, yRadius: 185)
ctx.saveGState()
let sombra = NSShadow(); sombra.shadowBlurRadius = 30; sombra.shadowOffset = NSSize(width: 0, height: -12)
sombra.shadowColor = NSColor.black.withAlphaComponent(0.35); sombra.set()
NSColor.black.setFill(); forma.fill()
ctx.restoreGState()
forma.addClip()
NSGradient(colors: [NSColor(red: 0.20, green: 0.22, blue: 0.62, alpha: 1), NSColor(red: 0.43, green: 0.30, blue: 0.86, alpha: 1), NSColor(red: 0.10, green: 0.62, blue: 0.62, alpha: 1)])!
    .draw(in: caixa, angle: -55)

func simbolo(_ nome: String, _ tamanho: CGFloat, _ peso: NSFont.Weight, _ cor: NSColor, centro: NSPoint) {
    guard let s = NSImage(systemSymbolName: nome, accessibilityDescription: nil)?
        .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: tamanho, weight: peso)) else { return }
    let t = s.size
    let pintado = NSImage(size: t); pintado.lockFocus()
    s.draw(in: NSRect(origin: .zero, size: t)); cor.set(); NSRect(origin: .zero, size: t).fill(using: .sourceAtop)
    pintado.unlockFocus()
    pintado.draw(in: NSRect(x: centro.x - t.width / 2, y: centro.y - t.height / 2, width: t.width, height: t.height))
}
simbolo("folder.fill", 430, .semibold, NSColor(white: 1, alpha: 0.96), centro: NSPoint(x: 500, y: 470))
simbolo("sparkle", 200, .bold, NSColor(red: 0.43, green: 0.30, blue: 0.86, alpha: 1), centro: NSPoint(x: 505, y: 445))
simbolo("sparkle", 120, .bold, NSColor(white: 1, alpha: 0.95), centro: NSPoint(x: 735, y: 720))
img.unlockFocus()

let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
