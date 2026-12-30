// Janela "Qual conta abrir?": um cartão por conta, agrupado por app. Clicar abre
// a conta pelo abrir-conta.sh e a janela continua aberta.

import AppKit

// Janela que fecha com Esc
final class JanelaComEsc: NSWindow {
    override func cancelOperation(_ sender: Any?) { performClose(sender) }
}

final class CartaoConta: NSView {
    private(set) var conta: Conta
    var aoAtivar: ((Conta) -> Void)?
    private let icone = NSImageView()
    private let titulo = NSTextField(labelWithString: "")
    private let email = NSTextField(labelWithString: "")
    private let estado = NSTextField(labelWithString: "")
    private var sobre = false { didSet { needsDisplay = true } }
    private var pressionado = false { didSet { needsDisplay = true } }
    private var abrindo = false

    init(_ conta: Conta, plataforma: Plataforma?) {
        self.conta = conta
        super.init(frame: .zero)
        focusRingType = .exterior
        icone.imageScaling = .scaleProportionallyUpOrDown
        titulo.font = .systemFont(ofSize: 13, weight: .semibold)
        email.font = .systemFont(ofSize: 12)
        estado.font = .systemFont(ofSize: 11, weight: .medium)
        for t in [titulo, email, estado] {
            t.lineBreakMode = .byTruncatingTail
            t.cell?.truncatesLastVisibleLine = true
            addSubview(t)
        }
        addSubview(icone)
        configurar(conta, plataforma: plataforma, abrindo: false)
    }
    required init?(coder: NSCoder) { fatalError() }

    func configurar(_ c: Conta, plataforma: Plataforma?, abrindo: Bool) {
        conta = c
        self.abrindo = abrindo
        icone.image = Icones.conta(c, plataforma)
        titulo.stringValue = c.titulo
        email.stringValue = c.email.isEmpty ? "sem e-mail cadastrado" : c.email
        email.textColor = c.email.isEmpty ? .tertiaryLabelColor : .secondaryLabelColor
        estado.stringValue = abrindo ? "Abrindo…" : c.texto_estado
        switch (abrindo, c.estado) {
        case (true, _), (_, "aberta"), (_, "segundo-plano"): estado.textColor = .secondaryLabelColor
        case (_, "sem-login"): estado.textColor = .systemOrange
        case (_, "nao-instalado"): estado.textColor = .systemRed
        default: estado.textColor = .controlAccentColor
        }
        let apagado = c.estado == "aberta" && !abrindo
        titulo.textColor = apagado ? .secondaryLabelColor : .labelColor
        icone.alphaValue = apagado ? 0.5 : 1
        setAccessibilityLabel("\(c.titulo), \(email.stringValue), \(estado.stringValue)")
        needsDisplay = true
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10).fill() }

    override func layout() {
        super.layout()
        let lado: CGFloat = 44, x0: CGFloat = 14
        icone.frame = NSRect(x: x0, y: (bounds.height - lado) / 2, width: lado, height: lado)
        let x = x0 + lado + 12, w = max(0, bounds.width - x - 12)
        titulo.frame = NSRect(x: x, y: 12, width: w, height: 17)
        email.frame = NSRect(x: x, y: 31, width: w, height: 16)
        estado.frame = NSRect(x: x, y: 49, width: w, height: 15)
    }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 0.5, dy: 0.5)
        let forma = NSBezierPath(roundedRect: r, xRadius: 10, yRadius: 10)
        if conta.estado == "aberta" && !abrindo { NSColor.quaternaryLabelColor.setFill() }
        else { NSColor.controlBackgroundColor.setFill() }
        forma.fill()
        if pressionado { NSColor.labelColor.withAlphaComponent(0.10).setFill(); forma.fill() }
        else if sobre { NSColor.labelColor.withAlphaComponent(0.05).setFill(); forma.fill() }
        NSColor.separatorColor.setStroke()
        forma.lineWidth = 1
        forma.stroke()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { sobre = true }
    override func mouseExited(with event: NSEvent) { sobre = false }
    override func hitTest(_ p: NSPoint) -> NSView? { frame.contains(p) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        pressionado = true
        window?.makeFirstResponder(self)
        // acompanha até soltar: soltar fora do cartão não abre
        while let e = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
            let dentro = bounds.contains(convert(e.locationInWindow, from: nil))
            if e.type == .leftMouseUp {
                pressionado = false
                if dentro { ativar() }
                return
            }
            pressionado = dentro
        }
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76, 49: ativar()                                   // Return, Enter, espaço
        case 123, 126: window?.selectPreviousKeyView(self)          // esquerda, cima
        case 124, 125: window?.selectNextKeyView(self)              // direita, baixo
        default: super.keyDown(with: event)
        }
    }

    private func ativar() { aoAtivar?(conta) }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityPerformPress() -> Bool { ativar(); return true }
    // o leitor de tela lê o cartão inteiro como um botão, sem os textos soltos
    override func accessibilityChildren() -> [Any]? { [] }
}

// Área rolável com os grupos; a disposição acompanha a largura
final class GradeContas: NSView {
    override var isFlipped: Bool { true }
    var itens: [(NSView, Bool)] = []    // (vista, é cabeçalho)

    func dispor(largura: CGFloat) {
        let margem: CGFloat = 20, vao: CGFloat = 12, minimo: CGFloat = 260, altura: CGFloat = 74
        let util = max(minimo, largura - 2 * margem)
        let colunas = max(1, min(3, Int((util + vao) / (minimo + vao))))
        let w = (util - CGFloat(colunas - 1) * vao) / CGFloat(colunas)
        var y: CGFloat = 16, coluna = 0
        for (v, cabecalho) in itens {
            if cabecalho {
                if coluna > 0 { y += altura + vao; coluna = 0 }
                if y > 16 { y += 8 }
                v.frame = NSRect(x: margem, y: y, width: util, height: 22)
                y += 22 + 8
            } else {
                v.frame = NSRect(x: margem + CGFloat(coluna) * (w + vao), y: y, width: w, height: altura)
                coluna += 1
                if coluna == colunas { coluna = 0; y += altura + vao }
            }
        }
        if coluna > 0 { y += altura + vao }
        setFrameSize(NSSize(width: largura, height: y + 8))
    }
}

final class CabecalhoGrupo: NSView {
    init(_ p: Plataforma) {
        super.init(frame: .zero)
        let img = NSImageView(image: Icones.plataforma(p))
        img.imageScaling = .scaleProportionallyUpOrDown
        let rotulo = NSTextField(labelWithString: p.rotulo)
        rotulo.font = .systemFont(ofSize: 13, weight: .semibold)
        rotulo.setAccessibilityRole(.staticText)
        img.translatesAutoresizingMaskIntoConstraints = false
        rotulo.translatesAutoresizingMaskIntoConstraints = false
        addSubview(img); addSubview(rotulo)
        NSLayoutConstraint.activate([
            img.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            img.centerYAnchor.constraint(equalTo: centerYAnchor),
            img.widthAnchor.constraint(equalToConstant: 18), img.heightAnchor.constraint(equalToConstant: 18),
            rotulo.leadingAnchor.constraint(equalTo: img.trailingAnchor, constant: 8),
            rotulo.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
}

final class EscolhaController: NSWindowController, NSWindowDelegate {
    private let modelo: Modelo
    private let aoGerenciar: () -> Void
    private let grade = GradeContas()
    private let rolagem = NSScrollView()
    private let contagem = NSTextField(labelWithString: "")
    private let vazio = NSTextField(wrappingLabelWithString: "")
    private var cartoes = [String: CartaoConta]()
    private var abrindo = [String: Date]()
    private var assinatura = ""

    init(modelo: Modelo, aoGerenciar: @escaping () -> Void) {
        self.modelo = modelo
        self.aoGerenciar = aoGerenciar
        let janela = JanelaComEsc(contentRect: NSRect(x: 0, y: 0, width: 640, height: 600),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        janela.title = "TechHub"
        janela.contentMinSize = NSSize(width: 380, height: 320)
        janela.setFrameAutosaveName("TechHubEscolha")
        janela.autorecalculatesKeyViewLoop = true
        super.init(window: janela)
        janela.delegate = self
        montar()
        NotificationCenter.default.addObserver(self, selector: #selector(listaMudou), name: Modelo.mudou, object: modelo)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func montar() {
        guard let conteudo = window?.contentView else { return }
        let titulo = NSTextField(labelWithString: "Qual conta abrir?")
        titulo.font = .systemFont(ofSize: 20, weight: .semibold)
        let sub = NSTextField(wrappingLabelWithString: "Clique em quantas quiser: esta janela continua aberta. As em cinza já estão na tela.")
        sub.textColor = .secondaryLabelColor
        sub.font = .systemFont(ofSize: 13)

        rolagem.documentView = grade
        rolagem.hasVerticalScroller = true
        rolagem.autohidesScrollers = true
        rolagem.drawsBackground = false
        rolagem.contentView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(redispor), name: NSView.frameDidChangeNotification, object: rolagem.contentView)

        vazio.alignment = .center
        vazio.textColor = .secondaryLabelColor
        vazio.isHidden = true

        let linha = NSBox(); linha.boxType = .separator
        contagem.textColor = .secondaryLabelColor
        contagem.font = .systemFont(ofSize: 12)
        let gerenciar = NSButton(title: "Gerenciar contas…", target: self, action: #selector(gerenciar(_:)))
        gerenciar.bezelStyle = .rounded

        for v in [titulo, sub, rolagem, vazio, linha, contagem, gerenciar] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            conteudo.addSubview(v)
        }
        NSLayoutConstraint.activate([
            titulo.topAnchor.constraint(equalTo: conteudo.topAnchor, constant: 18),
            titulo.leadingAnchor.constraint(equalTo: conteudo.leadingAnchor, constant: 20),
            titulo.trailingAnchor.constraint(lessThanOrEqualTo: conteudo.trailingAnchor, constant: -20),
            sub.topAnchor.constraint(equalTo: titulo.bottomAnchor, constant: 4),
            sub.leadingAnchor.constraint(equalTo: titulo.leadingAnchor),
            sub.trailingAnchor.constraint(equalTo: conteudo.trailingAnchor, constant: -20),
            rolagem.topAnchor.constraint(equalTo: sub.bottomAnchor, constant: 6),
            rolagem.leadingAnchor.constraint(equalTo: conteudo.leadingAnchor),
            rolagem.trailingAnchor.constraint(equalTo: conteudo.trailingAnchor),
            rolagem.bottomAnchor.constraint(equalTo: linha.topAnchor),
            vazio.centerYAnchor.constraint(equalTo: rolagem.centerYAnchor),
            vazio.leadingAnchor.constraint(equalTo: conteudo.leadingAnchor, constant: 40),
            vazio.trailingAnchor.constraint(equalTo: conteudo.trailingAnchor, constant: -40),
            linha.leadingAnchor.constraint(equalTo: conteudo.leadingAnchor),
            linha.trailingAnchor.constraint(equalTo: conteudo.trailingAnchor),
            linha.bottomAnchor.constraint(equalTo: gerenciar.topAnchor, constant: -12),
            gerenciar.trailingAnchor.constraint(equalTo: conteudo.trailingAnchor, constant: -20),
            gerenciar.bottomAnchor.constraint(equalTo: conteudo.bottomAnchor, constant: -14),
            contagem.centerYAnchor.constraint(equalTo: gerenciar.centerYAnchor),
            contagem.trailingAnchor.constraint(equalTo: gerenciar.leadingAnchor, constant: -14),
            contagem.leadingAnchor.constraint(greaterThanOrEqualTo: conteudo.leadingAnchor, constant: 20),
        ])
    }

    @objc private func gerenciar(_ sender: Any?) { aoGerenciar() }

    @objc private func listaMudou() { recarregar() }

    func recarregar() {
        guard let lista = modelo.lista else { return }
        let agora = Date()
        abrindo = abrindo.filter { chave, quando in
            agora.timeIntervalSince(quando) < 12 && lista.contas.first { $0.chave == chave }?.estado != "aberta"
        }
        let n = lista.contas.count
        contagem.stringValue = n == 1 ? "1 conta" : "\(n) contas"
        if lista.lista_invalida {
            vazio.stringValue = lista.aviso_lista
        } else {
            vazio.stringValue = "Nenhuma conta cadastrada. Cadastre as contas que você usa em Gerenciar contas."
        }
        vazio.isHidden = n > 0 && !lista.lista_invalida

        // Mesmas contas na mesma ordem: só atualiza os cartões, sem perder o foco
        let nova = lista.contas.map { $0.chave }.joined(separator: "\u{1E}")
        if nova == assinatura {
            for c in lista.contas { cartoes[c.chave]?.configurar(c, plataforma: lista.plataforma(c.plataforma), abrindo: abrindo[c.chave] != nil) }
            return
        }
        assinatura = nova
        let foco = (window?.firstResponder as? CartaoConta)?.conta.chave
        grade.subviews.forEach { $0.removeFromSuperview() }
        grade.itens = []
        cartoes = [:]
        for (p, contas) in lista.grupos {
            let cab = CabecalhoGrupo(p)
            grade.addSubview(cab); grade.itens.append((cab, true))
            for c in contas {
                let cartao = CartaoConta(c, plataforma: p)
                cartao.configurar(c, plataforma: p, abrindo: abrindo[c.chave] != nil)
                cartao.aoAtivar = { [weak self] in self?.abrir($0) }
                grade.addSubview(cartao); grade.itens.append((cartao, false))
                cartoes[c.chave] = cartao
            }
        }
        redispor()
        window?.recalculateKeyViewLoop()
        if let foco = foco, let c = cartoes[foco] { window?.makeFirstResponder(c) }
    }

    @objc private func redispor() { grade.dispor(largura: rolagem.contentView.bounds.width) }

    private func abrir(_ c: Conta) {
        modelo.scripts.abrirConta(c)
        abrindo[c.chave] = Date()
        if let lista = modelo.lista { cartoes[c.chave]?.configurar(c, plataforma: lista.plataforma(c.plataforma), abrindo: true) }
        for atraso in [2.0, 6.0, 12.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + atraso) { [weak self] in
                self?.modelo.atualizar()
                if atraso > 12 { self?.recarregar() }
            }
        }
    }

    // Altura inicial: o conteúdo inteiro, até três quartos da tela
    func ajustarAltura() {
        guard let janela = window, let tela = janela.screen ?? NSScreen.main else { return }
        redispor()
        let extra = janela.frame.height - rolagem.frame.height
        let alvo = min(tela.visibleFrame.height * 0.75, max(360, grade.frame.height + extra))
        var f = janela.frame
        f.origin.y += f.height - alvo
        f.size.height = alvo
        janela.setFrame(f, display: true)
    }
}
