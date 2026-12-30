// Janela "Gerenciar contas": a lista agrupada por app e as ações do cadastro.
// Cada ação chama o subcomando de contas.sh; confirmações e avisos usam os
// textos que o script devolve.

import AppKit

// Etiqueta pequena com fundo da cor do texto, para login, app padrão e aberta
final class Etiqueta: NSView {
    private let texto: String
    private let cor: NSColor
    init(_ texto: String, cor: NSColor) {
        self.texto = texto; self.cor = cor
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(texto)
    }
    required init?(coder: NSCoder) { fatalError() }
    private var atributos: [NSAttributedString.Key: Any] { [.font: NSFont.systemFont(ofSize: 11, weight: .medium), .foregroundColor: cor] }
    override var intrinsicContentSize: NSSize {
        let s = (texto as NSString).size(withAttributes: atributos)
        return NSSize(width: ceil(s.width) + 14, height: 18)
    }
    override func draw(_ dirtyRect: NSRect) {
        cor.withAlphaComponent(0.15).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9).fill()
        let s = (texto as NSString).size(withAttributes: atributos)
        (texto as NSString).draw(at: NSPoint(x: (bounds.width - s.width) / 2, y: (bounds.height - s.height) / 2), withAttributes: atributos)
    }
}

final class CelulaConta: NSTableCellView {
    private let icone = NSImageView()
    private let nome = NSTextField(labelWithString: "")
    private let email = NSTextField(labelWithString: "")
    private let etiquetas = NSStackView()

    override init(frame: NSRect) {
        super.init(frame: frame)
        icone.imageScaling = .scaleProportionallyUpOrDown
        nome.font = .systemFont(ofSize: 13, weight: .semibold)
        email.font = .systemFont(ofSize: 11)
        for t in [nome, email] { t.lineBreakMode = .byTruncatingTail }
        etiquetas.orientation = .horizontal
        etiquetas.spacing = 6
        let textos = NSStackView(views: [nome, email])
        textos.orientation = .vertical
        textos.alignment = .leading
        textos.spacing = 1
        for v in [icone, textos, etiquetas] as [NSView] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        textos.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        etiquetas.setContentCompressionResistancePriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            icone.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            icone.centerYAnchor.constraint(equalTo: centerYAnchor),
            icone.widthAnchor.constraint(equalToConstant: 32), icone.heightAnchor.constraint(equalToConstant: 32),
            textos.leadingAnchor.constraint(equalTo: icone.trailingAnchor, constant: 10),
            textos.centerYAnchor.constraint(equalTo: centerYAnchor),
            etiquetas.leadingAnchor.constraint(greaterThanOrEqualTo: textos.trailingAnchor, constant: 10),
            etiquetas.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            etiquetas.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    func configurar(_ c: Conta, _ p: Plataforma?) {
        icone.image = Icones.conta(c, p)
        nome.stringValue = c.titulo
        email.stringValue = c.email.isEmpty ? "sem e-mail cadastrado" : c.email
        email.textColor = c.email.isEmpty ? .tertiaryLabelColor : .secondaryLabelColor
        etiquetas.arrangedSubviews.forEach { $0.removeFromSuperview() }
        var lista = [Etiqueta]()
        if !c.instalado { lista.append(Etiqueta("\(c.rotulo) não instalado", cor: .systemRed)) }
        if c.login == "1" { lista.append(Etiqueta("Com login", cor: .systemGreen)) }
        if c.login == "0" { lista.append(Etiqueta("Sem login", cor: .systemOrange)) }
        if c.principal { lista.append(Etiqueta("App padrão", cor: .secondaryLabelColor)) }
        if c.abertura == "aberta" { lista.append(Etiqueta("Aberta", cor: .controlAccentColor)) }
        if c.abertura == "segundo plano" { lista.append(Etiqueta("Sem janela", cor: .secondaryLabelColor)) }
        lista.forEach { etiquetas.addArrangedSubview($0) }
        let estados = lista.map { $0.accessibilityLabel() ?? "" }.joined(separator: ", ")
        setAccessibilityLabel("\(c.titulo), \(email.stringValue)\(estados.isEmpty ? "" : ", " + estados)")
    }
}

final class CelulaGrupo: NSTableCellView {
    private let img = NSImageView()
    private let rotulo = NSTextField(labelWithString: "")
    override init(frame: NSRect) {
        super.init(frame: frame)
        img.imageScaling = .scaleProportionallyUpOrDown
        rotulo.font = .systemFont(ofSize: 12, weight: .semibold)
        rotulo.textColor = .secondaryLabelColor
        for v in [img, rotulo] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        NSLayoutConstraint.activate([
            img.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            img.centerYAnchor.constraint(equalTo: centerYAnchor),
            img.widthAnchor.constraint(equalToConstant: 16), img.heightAnchor.constraint(equalToConstant: 16),
            rotulo.leadingAnchor.constraint(equalTo: img.trailingAnchor, constant: 6),
            rotulo.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
    func configurar(_ p: Plataforma) { img.image = Icones.plataforma(p); rotulo.stringValue = p.rotulo }
}

// Formulário em folha: app, nome e e-mail ao incluir; só o e-mail ao editar
final class Formulario: NSWindowController {
    enum Tipo { case incluir([Plataforma]), editarEmail(Conta) }
    private let tipo: Tipo
    private let app = NSPopUpButton()
    private let nome = NSTextField()
    private let email = NSTextField()
    private let nota = NSTextField(wrappingLabelWithString: "")
    private let erro = NSTextField(wrappingLabelWithString: "")
    private let confirmar: NSButton
    private let girando = NSProgressIndicator()
    var aoConfirmar: ((String, String, String, @escaping (String?) -> Void) -> Void)?
    var aoFechar: (() -> Void)?

    init(_ tipo: Tipo) {
        self.tipo = tipo
        let janela = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
        let rotuloBotao: String
        switch tipo { case .incluir: rotuloBotao = "Incluir"; case .editarEmail: rotuloBotao = "Salvar" }
        confirmar = NSButton(title: rotuloBotao, target: nil, action: nil)
        super.init(window: janela)
        montar()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func rotulo(_ s: String) -> NSTextField {
        let t = NSTextField(labelWithString: s); t.alignment = .right; return t
    }

    private func montar() {
        guard let conteudo = window?.contentView else { return }
        let titulo = NSTextField(labelWithString: "")
        titulo.font = .systemFont(ofSize: 13, weight: .semibold)
        email.placeholderString = "opcional"
        nota.textColor = .secondaryLabelColor
        nota.font = .systemFont(ofSize: 11)
        erro.textColor = .systemRed
        erro.font = .systemFont(ofSize: 11)
        erro.isHidden = true
        for c in [nome, email] { c.lineBreakMode = .byTruncatingTail; c.cell?.usesSingleLineMode = true }

        var linhas: [[NSView]] = []
        switch tipo {
        case .incluir(let plataformas):
            titulo.stringValue = "Incluir conta"
            for p in plataformas { app.addItem(withTitle: p.rotulo); app.lastItem?.representedObject = p.id }
            app.target = self; app.action = #selector(trocouApp)
            linhas = [[rotulo("App:"), app], [rotulo("Nome:"), nome], [rotulo("E-mail:"), email]]
        case .editarEmail(let c):
            titulo.stringValue = "E-mail de \(c.titulo)"
            email.stringValue = c.email
            email.placeholderString = "vazio: sem e-mail"
            linhas = [[rotulo("E-mail:"), email]]
        }
        let grade = NSGridView(views: linhas)
        grade.rowSpacing = 10
        grade.columnSpacing = 8
        grade.column(at: 0).xPlacement = .trailing
        grade.rowAlignment = .firstBaseline
        for i in 0..<grade.numberOfRows { grade.cell(atColumnIndex: 1, rowIndex: i).xPlacement = .fill }

        let cancelar = NSButton(title: "Cancelar", target: self, action: #selector(cancelar(_:)))
        cancelar.keyEquivalent = "\u{1b}"
        confirmar.target = self; confirmar.action = #selector(confirmarAcao(_:))
        confirmar.keyEquivalent = "\r"
        girando.style = .spinning; girando.controlSize = .small; girando.isDisplayedWhenStopped = false
        let botoes = NSStackView(views: [girando, cancelar, confirmar])
        botoes.spacing = 10

        for v in [titulo, grade, nota, erro, botoes] as [NSView] { v.translatesAutoresizingMaskIntoConstraints = false; conteudo.addSubview(v) }
        NSLayoutConstraint.activate([
            titulo.topAnchor.constraint(equalTo: conteudo.topAnchor, constant: 18),
            titulo.leadingAnchor.constraint(equalTo: conteudo.leadingAnchor, constant: 20),
            grade.topAnchor.constraint(equalTo: titulo.bottomAnchor, constant: 14),
            grade.leadingAnchor.constraint(equalTo: conteudo.leadingAnchor, constant: 20),
            grade.trailingAnchor.constraint(equalTo: conteudo.trailingAnchor, constant: -20),
            nota.topAnchor.constraint(equalTo: grade.bottomAnchor, constant: 10),
            nota.leadingAnchor.constraint(equalTo: conteudo.leadingAnchor, constant: 20),
            nota.trailingAnchor.constraint(equalTo: conteudo.trailingAnchor, constant: -20),
            erro.topAnchor.constraint(equalTo: nota.bottomAnchor, constant: 6),
            erro.leadingAnchor.constraint(equalTo: nota.leadingAnchor),
            erro.trailingAnchor.constraint(equalTo: nota.trailingAnchor),
            botoes.topAnchor.constraint(equalTo: erro.bottomAnchor, constant: 16),
            botoes.trailingAnchor.constraint(equalTo: conteudo.trailingAnchor, constant: -20),
            botoes.bottomAnchor.constraint(equalTo: conteudo.bottomAnchor, constant: -18),
            nome.widthAnchor.constraint(greaterThanOrEqualToConstant: 260),
            email.widthAnchor.constraint(greaterThanOrEqualToConstant: 260),
        ])
        trocouApp()
    }

    @objc private func trocouApp() {
        guard case .incluir = tipo else { nota.stringValue = "O e-mail serve para lembrar qual conta é qual e, no login, ele já vem copiado."; return }
        let id = app.selectedItem?.representedObject as? String ?? ""
        let codex = id == "codex"
        nome.isEnabled = !codex; email.isEnabled = !codex
        if codex {
            nome.stringValue = ""; email.stringValue = ""
            nota.stringValue = "A conta do Codex recebe o nome do e-mail do login. Ao incluir, a ferramenta mostra o código de login, já copiado, e abre a página no navegador."
        } else {
            nota.stringValue = "A conta aparece como \"\(app.titleOfSelectedItem ?? "") <Nome>\". O nome usa letras, números, espaço, ponto, hífen e sublinhado."
        }
        erro.isHidden = true
    }

    func abrir(sobre pai: NSWindow) {
        guard let janela = window else { return }
        pai.beginSheet(janela)
        janela.makeFirstResponder(nome.isEnabled && { if case .incluir = tipo { return true }; return false }() ? nome : email)
    }

    @objc private func cancelar(_ sender: Any?) { fechar() }

    private func fechar() {
        guard let janela = window else { return }
        janela.sheetParent?.endSheet(janela)
        aoFechar?()
    }

    @objc private func confirmarAcao(_ sender: Any?) {
        let id = app.selectedItem?.representedObject as? String ?? ""
        confirmar.isEnabled = false; girando.startAnimation(nil)
        aoConfirmar?(id, nome.stringValue, email.stringValue.trimmingCharacters(in: .whitespaces)) { [weak self] problema in
            guard let self = self else { return }
            self.confirmar.isEnabled = true; self.girando.stopAnimation(nil)
            if let problema = problema {
                self.erro.stringValue = problema
                self.erro.isHidden = false
            } else {
                self.fechar()
            }
        }
    }
}

final class GerenciarController: NSWindowController, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate, NSMenuItemValidation {
    private enum Linha { case grupo(Plataforma), conta(Conta) }
    private let modelo: Modelo
    var aoDesinstalar: (() -> Void)?
    private let tabela = NSTableView()
    private var linhas = [Linha]()
    private let abrirBotao = NSButton(title: "Abrir", target: nil, action: nil)
    private let loginBotao = NSButton(title: "Fazer login", target: nil, action: nil)
    private let emailBotao = NSButton(title: "Editar e-mail…", target: nil, action: nil)
    private let trazerBotao = NSButton(title: "Trazer conversas…", target: nil, action: nil)
    private let menos = NSButton()
    private let geral = NSPopUpButton(frame: .zero, pullsDown: true)
    private let girando = NSProgressIndicator()
    private var formulario: Formulario?
    private var ocupado = 0 { didSet { ocupado > 0 ? girando.startAnimation(nil) : girando.stopAnimation(nil) } }

    init(modelo: Modelo) {
        self.modelo = modelo
        let janela = JanelaComEsc(contentRect: NSRect(x: 0, y: 0, width: 720, height: 520),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        janela.title = "Gerenciar contas"
        janela.contentMinSize = NSSize(width: 560, height: 360)
        janela.setFrameAutosaveName("TechHubGerenciar")
        super.init(window: janela)
        janela.delegate = self
        montar()
        NotificationCenter.default.addObserver(self, selector: #selector(listaMudou), name: Modelo.mudou, object: modelo)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func montar() {
        guard let conteudo = window?.contentView else { return }
        let titulo = NSTextField(labelWithString: "Suas contas")
        titulo.font = .systemFont(ofSize: 20, weight: .semibold)
        let sub = NSTextField(wrappingLabelWithString: "Claude, Codex, Antigravity, VS Code, Cursor, Windsurf e ChatGPT, várias contas de cada. O atalho TechHub mostra estas contas para você escolher qual abrir.")
        sub.textColor = .secondaryLabelColor

        let coluna = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("conta"))
        tabela.addTableColumn(coluna)
        tabela.headerView = nil
        tabela.style = .plain
        tabela.rowSizeStyle = .custom
        tabela.floatsGroupRows = false
        tabela.allowsEmptySelection = true
        tabela.dataSource = self
        tabela.delegate = self
        tabela.target = self
        tabela.doubleAction = #selector(abrirConta(_:))
        tabela.setAccessibilityLabel("Contas")
        let menu = NSMenu(); menu.delegate = self
        for (t, a) in [("Abrir", #selector(abrirConta(_:))), ("Fazer login", #selector(fazerLogin(_:))), ("Editar e-mail…", #selector(editarEmail(_:))),
                       ("Trazer conversas…", #selector(trazerConversas(_:))), ("", nil), ("Remover da lista…", #selector(removerConta(_:)))] as [(String, Selector?)] {
            if let a = a { menu.addItem(withTitle: t, action: a, keyEquivalent: "").target = self } else { menu.addItem(.separator()) }
        }
        tabela.menu = menu
        let rolagem = NSScrollView()
        rolagem.documentView = tabela
        rolagem.hasVerticalScroller = true
        rolagem.autohidesScrollers = true
        rolagem.borderType = .bezelBorder

        // + e − como nas listas do sistema; as ações gerais no menu de engrenagem
        let mais = NSButton(image: NSImage(named: NSImage.addTemplateName)!, target: self, action: #selector(incluirConta(_:)))
        mais.toolTip = "Incluir conta"; mais.setAccessibilityLabel("Incluir conta")
        menos.image = NSImage(named: NSImage.removeTemplateName)
        menos.target = self; menos.action = #selector(removerConta(_:))
        menos.toolTip = "Remover da lista"; menos.setAccessibilityLabel("Remover da lista")
        for b in [mais, menos] { b.bezelStyle = .smallSquare; b.widthAnchor.constraint(equalToConstant: 28).isActive = true }
        geral.bezelStyle = .smallSquare
        geral.addItem(withTitle: "")
        geral.item(at: 0)?.image = NSImage(named: NSImage.actionTemplateName)
        (geral.cell as? NSPopUpButtonCell)?.arrowPosition = .arrowAtBottom
        geral.setAccessibilityLabel("Mais ações")
        geral.toolTip = "Importar, exportar, atalhos e desinstalar"
        for (t, a) in [("Importar lista…", #selector(importarLista(_:))), ("Exportar lista…", #selector(exportarLista(_:))), ("", nil),
                       ("Atalho para cada conta", #selector(alternarAtalhos(_:))), ("", nil), ("Desinstalar o TechHub…", #selector(desinstalar(_:)))] as [(String, Selector?)] {
            if let a = a { geral.menu?.addItem(withTitle: t, action: a, keyEquivalent: "").target = self } else { geral.menu?.addItem(.separator()) }
        }
        geral.widthAnchor.constraint(equalToConstant: 44).isActive = true

        abrirBotao.target = self; abrirBotao.action = #selector(abrirConta(_:))
        loginBotao.target = self; loginBotao.action = #selector(fazerLogin(_:))
        emailBotao.target = self; emailBotao.action = #selector(editarEmail(_:))
        trazerBotao.target = self; trazerBotao.action = #selector(trazerConversas(_:))
        for b in [abrirBotao, loginBotao, emailBotao, trazerBotao] { b.bezelStyle = .rounded }
        girando.style = .spinning; girando.controlSize = .small; girando.isDisplayedWhenStopped = false

        let esquerda = NSStackView(views: [mais, menos, geral])
        esquerda.spacing = 0
        let direita = NSStackView(views: [girando, trazerBotao, emailBotao, loginBotao, abrirBotao])
        direita.spacing = 8

        for v in [titulo, sub, rolagem, esquerda, direita] as [NSView] { v.translatesAutoresizingMaskIntoConstraints = false; conteudo.addSubview(v) }
        NSLayoutConstraint.activate([
            titulo.topAnchor.constraint(equalTo: conteudo.topAnchor, constant: 18),
            titulo.leadingAnchor.constraint(equalTo: conteudo.leadingAnchor, constant: 20),
            sub.topAnchor.constraint(equalTo: titulo.bottomAnchor, constant: 4),
            sub.leadingAnchor.constraint(equalTo: titulo.leadingAnchor),
            sub.trailingAnchor.constraint(equalTo: conteudo.trailingAnchor, constant: -20),
            rolagem.topAnchor.constraint(equalTo: sub.bottomAnchor, constant: 10),
            rolagem.leadingAnchor.constraint(equalTo: conteudo.leadingAnchor, constant: 20),
            rolagem.trailingAnchor.constraint(equalTo: conteudo.trailingAnchor, constant: -20),
            esquerda.topAnchor.constraint(equalTo: rolagem.bottomAnchor, constant: -1),
            esquerda.leadingAnchor.constraint(equalTo: conteudo.leadingAnchor, constant: 20),
            direita.topAnchor.constraint(equalTo: rolagem.bottomAnchor, constant: 12),
            direita.trailingAnchor.constraint(equalTo: conteudo.trailingAnchor, constant: -20),
            direita.leadingAnchor.constraint(greaterThanOrEqualTo: esquerda.trailingAnchor, constant: 16),
            direita.bottomAnchor.constraint(equalTo: conteudo.bottomAnchor, constant: -16),
        ])
        atualizarBotoes()
    }

    // Altura inicial: a lista inteira, até três quartos da tela
    func ajustarAltura() {
        guard let janela = window, let tela = janela.screen ?? NSScreen.main, let rolagem = tabela.enclosingScrollView else { return }
        conteudoLayout()
        var alturaLista: CGFloat = 0
        for r in 0..<linhas.count { alturaLista += tableView(tabela, heightOfRow: r) + tabela.intercellSpacing.height }
        let extra = janela.frame.height - rolagem.frame.height
        let alvo = min(tela.visibleFrame.height * 0.75, max(400, alturaLista + extra + 20))
        var f = janela.frame
        f.origin.y += f.height - alvo
        f.size.height = alvo
        janela.setFrame(f, display: true)
    }
    private func conteudoLayout() { window?.contentView?.layoutSubtreeIfNeeded() }

    // MARK: lista

    @objc private func listaMudou() { recarregar() }

    func recarregar() {
        guard let lista = modelo.lista else { return }
        let antes = contaSelecionada?.chave
        linhas = []
        for (p, contas) in lista.grupos {
            linhas.append(.grupo(p))
            linhas += contas.map { .conta($0) }
        }
        tabela.reloadData()
        if let antes = antes, let i = linhas.firstIndex(where: { if case .conta(let c) = $0 { return c.chave == antes }; return false }) {
            tabela.selectRowIndexes([i], byExtendingSelection: false)
        }
        atualizarBotoes()
        (geral.menu?.items.first { $0.action == #selector(alternarAtalhos(_:)) })?.state = lista.atalhos_por_conta ? .on : .off
    }

    func numberOfRows(in tableView: NSTableView) -> Int { linhas.count }
    func tableView(_ t: NSTableView, isGroupRow row: Int) -> Bool { if case .grupo = linhas[row] { return true }; return false }
    func tableView(_ t: NSTableView, shouldSelectRow row: Int) -> Bool { !self.tableView(t, isGroupRow: row) }
    func tableView(_ t: NSTableView, heightOfRow row: Int) -> CGFloat { self.tableView(t, isGroupRow: row) ? 26 : 46 }
    func tableViewSelectionDidChange(_ n: Notification) { atualizarBotoes() }

    func tableView(_ t: NSTableView, viewFor coluna: NSTableColumn?, row: Int) -> NSView? {
        switch linhas[row] {
        case .grupo(let p):
            let id = NSUserInterfaceItemIdentifier("grupo")
            let v = t.makeView(withIdentifier: id, owner: nil) as? CelulaGrupo ?? CelulaGrupo(frame: .zero)
            v.identifier = id; v.configurar(p); return v
        case .conta(let c):
            let id = NSUserInterfaceItemIdentifier("conta")
            let v = t.makeView(withIdentifier: id, owner: nil) as? CelulaConta ?? CelulaConta(frame: .zero)
            v.identifier = id; v.configurar(c, modelo.lista?.plataforma(c.plataforma)); return v
        }
    }

    // A conta do clique direito, se houver; senão a selecionada
    private var contaSelecionada: Conta? {
        let r = tabela.clickedRow >= 0 ? tabela.clickedRow : tabela.selectedRow
        guard r >= 0, r < linhas.count, case .conta(let c) = linhas[r] else { return nil }
        return c
    }

    private func pode(_ acao: Selector, _ c: Conta?) -> Bool {
        switch acao {
        case #selector(abrirConta(_:)), #selector(fazerLogin(_:)), #selector(editarEmail(_:)), #selector(removerConta(_:)): return c != nil
        case #selector(trazerConversas(_:)): return c?.pode_trazer ?? false
        default: return true
        }
    }

    private func atualizarBotoes() {
        let c = contaSelecionada
        abrirBotao.isEnabled = pode(#selector(abrirConta(_:)), c)
        loginBotao.isEnabled = pode(#selector(fazerLogin(_:)), c)
        emailBotao.isEnabled = pode(#selector(editarEmail(_:)), c)
        trazerBotao.isEnabled = pode(#selector(trazerConversas(_:)), c)
        menos.isEnabled = pode(#selector(removerConta(_:)), c)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard let acao = item.action else { return true }
        if acao == #selector(alternarAtalhos(_:)) { item.state = (modelo.lista?.atalhos_por_conta ?? false) ? .on : .off }
        return pode(acao, contaSelecionada)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 51 || event.keyCode == 117, contaSelecionada != nil { removerConta(nil) }  // Delete
        else { super.keyDown(with: event) }
    }

    // MARK: ações

    // Roda contas.sh, mostra a resposta e relê a lista
    private func rodar(_ args: [String], destrutivo: Bool = false, _ depois: ((Int32, Resposta?) -> Void)? = nil) {
        ocupado += 1
        modelo.scripts.contas(args) { [weak self] codigo, r in
            guard let self = self else { return }
            self.ocupado -= 1
            self.modelo.atualizar()
            if let depois = depois { depois(codigo, r); return }
            if let r = r { Aviso.mostrar(r, em: self.window, destrutivo: destrutivo) }
            else if codigo != 0 { Aviso.falha("A ação não terminou (código \(codigo)). Veja registros/configurar.log na pasta da ferramenta.", em: self.window) }
        }
    }

    // Pergunta com o texto do script e, se confirmar, executa
    private func confirmarEntao(_ pergunta: [String], destrutivo: Bool = false, _ executar: @escaping () -> Void) {
        rodar(pergunta) { [weak self] codigo, r in
            guard let self = self, let r = r else { return }
            if codigo != 0 || r.tipo != "pergunta" { Aviso.mostrar(r, em: self.window); return }
            Aviso.mostrar(r, em: self.window, destrutivo: destrutivo) { sim in if sim { executar() } }
        }
    }

    @objc func abrirConta(_ sender: Any?) {
        guard let c = contaSelecionada else { return }
        modelo.scripts.abrirConta(c)
        for atraso in [2.0, 6.0] { DispatchQueue.main.asyncAfter(deadline: .now() + atraso) { [weak self] in self?.modelo.atualizar() } }
    }

    @objc func fazerLogin(_ sender: Any?) {
        guard let c = contaSelecionada else { return }
        rodar(["login", c.plataforma, c.nome])
    }

    @objc func incluirConta(_ sender: Any?) {
        guard let janela = window, let lista = modelo.lista, formulario == nil else { return }
        let f = Formulario(.incluir(lista.plataformas))
        f.aoConfirmar = { [weak self] plat, nome, email, fim in
            guard let self = self else { return }
            self.modelo.scripts.contas(["validar", plat, nome, email]) { codigo, r in
                if codigo != 0 { fim(r?.texto ?? "Não foi possível conferir a conta."); return }
                self.modelo.scripts.contas(["incluir", plat, nome, email]) { codigo, r in
                    if codigo != 0 { fim(r?.texto ?? "A conta não foi incluída."); return }
                    fim(nil)
                    self.modelo.atualizar()
                    guard let r = r, r.tipo == "pergunta" else { return }
                    Aviso.mostrar(r, em: self.window) { sim in
                        guard sim, let nome = r.nome else { return }
                        self.modelo.scripts.lancar("abrir-conta.sh", [nome, plat])
                    }
                }
            }
        }
        f.aoFechar = { [weak self] in self?.formulario = nil }
        formulario = f
        f.abrir(sobre: janela)
    }

    @objc func editarEmail(_ sender: Any?) {
        guard let janela = window, let c = contaSelecionada, formulario == nil else { return }
        let f = Formulario(.editarEmail(c))
        f.aoConfirmar = { [weak self] _, _, email, fim in
            self?.modelo.scripts.contas(["editar-email", c.plataforma, c.nome, email]) { codigo, r in
                fim(codigo == 0 ? nil : (r?.texto ?? "O e-mail não foi gravado."))
                self?.modelo.atualizar()
            }
        }
        f.aoFechar = { [weak self] in self?.formulario = nil }
        formulario = f
        f.abrir(sobre: janela)
    }

    @objc func removerConta(_ sender: Any?) {
        guard let c = contaSelecionada else { return }
        confirmarEntao(["confirmar", "remover", c.plataforma, c.nome], destrutivo: true) { [weak self] in
            self?.rodar(["remover", c.plataforma, c.nome])
        }
    }

    @objc func trazerConversas(_ sender: Any?) {
        guard let c = contaSelecionada else { return }
        confirmarEntao(["confirmar", "trazer", c.plataforma, c.nome]) { [weak self] in
            self?.rodar(["trazer", c.plataforma, c.nome])
        }
    }

    @objc func importarLista(_ sender: Any?) {
        guard let janela = window else { return }
        let p = NSOpenPanel()
        p.message = "Importar lista de contas"
        p.allowedFileTypes = ["json"]
        p.beginSheetModal(for: janela) { [weak self] r in
            guard r == .OK, let url = p.url else { return }
            self?.rodar(["importar", url.path])
        }
    }

    @objc func exportarLista(_ sender: Any?) {
        guard let janela = window else { return }
        let p = NSSavePanel()
        p.message = "Exportar lista de contas"
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd"
        p.nameFieldStringValue = "contas-techhub-\(f.string(from: Date())).json"
        p.allowedFileTypes = ["json"]
        p.beginSheetModal(for: janela) { [weak self] r in
            guard r == .OK, let url = p.url else { return }
            self?.rodar(["exportar", url.path])
        }
    }

    @objc func alternarAtalhos(_ sender: Any?) {
        let ligados = modelo.lista?.atalhos_por_conta ?? false
        confirmarEntao(["confirmar", "atalhos"]) { [weak self] in
            self?.rodar(["atalhos", ligados ? "desligar" : "ligar"])
        }
    }

    @objc func desinstalar(_ sender: Any?) {
        confirmarEntao(["confirmar", "desinstalar"], destrutivo: true) { [weak self] in
            self?.rodar(["desinstalar"]) { _, r in
                guard let self = self else { return }
                let fim: (Bool) -> Void = { _ in self.aoDesinstalar?() }
                if let r = r { Aviso.mostrar(r, em: self.window, fim) } else { fim(true) }
            }
        }
    }

    // Perfis do Claude que já estão no computador, oferecidos uma vez
    func oferecerPerfis() {
        modelo.scripts.contas(["perfis"]) { [weak self] _, r in
            guard let self = self, let r = r, r.tipo == "pergunta", let perfis = r.perfis, !perfis.isEmpty else { return }
            Aviso.mostrar(r, em: self.window) { sim in if sim { self.rodar(["incluir-perfis"] + perfis) } }
        }
    }
}
