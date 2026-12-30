// Ícones: o arquivo que o pacote gera para a conta (icns ou SVG) e a imagem da
// plataforma. Onde o sistema não lê SVG (macOS antes do 13), o mesmo desenho do
// SVG é feito aqui, com a cor e as iniciais que contas.sh informa.

import AppKit

enum Icones {
    private static var cache = [String: NSImage]()

    static func arquivo(_ caminho: String) -> NSImage? {
        guard !caminho.isEmpty else { return nil }
        if let i = cache[caminho] { return i }
        guard let i = NSImage(contentsOfFile: caminho), i.isValid, i.size.width > 0 else { return nil }
        cache[caminho] = i
        return i
    }

    static func conta(_ c: Conta, _ p: Plataforma?) -> NSImage {
        if let i = arquivo(c.icone) { return i }
        let chave = "desenho\u{1F}" + c.chave
        if let i = cache[chave] { return i }
        let i = desenhar(p, selo: (c.selo_cor, c.iniciais))
        cache[chave] = i
        return i
    }

    static func plataforma(_ p: Plataforma) -> NSImage {
        if let i = arquivo(p.imagem) { return i }
        let chave = "plataforma\u{1F}" + p.id
        if let i = cache[chave] { return i }
        let i = desenhar(p, selo: nil)
        cache[chave] = i
        return i
    }

    // Coordenadas do SVG de comum.sh (256 x 256, y para baixo)
    private static func desenhar(_ p: Plataforma?, selo: (String, String)?) -> NSImage {
        NSImage(size: NSSize(width: 256, height: 256), flipped: true) { _ in
            if let p = p, let base = arquivo(p.imagem) {
                base.draw(in: NSRect(x: 0, y: 0, width: 256, height: 256))
            } else {
                let fundo = NSRect(x: 8, y: 8, width: 200, height: 200)
                cor(p?.cor ?? "#888888").setFill()
                NSBezierPath(roundedRect: fundo, xRadius: 44, yRadius: 44).fill()
                texto(p?.sigla ?? "", em: fundo, tamanho: 72)
            }
            if let (c, ini) = selo {
                let r = NSRect(x: 192 - 63, y: 192 - 63, width: 126, height: 126)
                cor(c).setFill()
                NSBezierPath(ovalIn: r).fill()
                texto(ini, em: r, tamanho: 46)
            }
            return true
        }
    }

    private static func texto(_ s: String, em r: NSRect, tamanho: CGFloat) {
        let a: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: tamanho), .foregroundColor: NSColor.white]
        let t = NSAttributedString(string: s, attributes: a)
        let m = t.size()
        t.draw(at: NSPoint(x: r.midX - m.width / 2, y: r.midY - m.height / 2))
    }

    static func cor(_ hex: String) -> NSColor {
        var h = hex.trimmingCharacters(in: .whitespaces)
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, let v = UInt32(h, radix: 16) else { return .systemGray }
        return NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                       blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}
