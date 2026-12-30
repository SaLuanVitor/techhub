// TechHub, janelas do macOS. Chamado pelos scripts:
//   "TechHub" escolher|gerenciar <pasta dos scripts>
// Código 3 quando não consegue ler a lista ao abrir: o script cai na lista do osascript.

import AppKit

final class Aplicativo: NSObject, NSApplicationDelegate {
    private let modo: String
    private let modelo: Modelo
    private var escolha: EscolhaController?
    private var gerenciar: GerenciarController?
    private var relogio: Timer?

    init(modo: String, scripts: String) {
        self.modo = modo
        self.modelo = Modelo(scripts: Scripts(pasta: scripts))
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        montarMenu()
        // -CMCAparencia claro|escuro força a aparência (para conferir as duas sem mudar o sistema)
        switch UserDefaults.standard.string(forKey: "CMCAparencia") {
        case "escuro": NSApp.appearance = NSAppearance(named: .darkAqua)
        case "claro": NSApp.appearance = NSAppearance(named: .aqua)
        default: break
        }
        modelo.atualizar { [weak self] leu in
            guard let self = self else { return }
            guard leu, let lista = self.modelo.lista else {
                FileHandle.standardError.write("Não foi possível ler a lista de contas pelo contas.sh\n".data(using: .utf8)!)
                exit(3)
            }
            if let icone = Icones.arquivo(lista.icone_janela) { NSApp.applicationIconImage = icone }
            if self.modo == "gerenciar" { self.mostrarGerenciar(oferecer: false) } else { self.mostrarEscolha() }
            if #available(macOS 14, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
            // a situação das contas muda fora daqui (apps abertos e fechados): relê de tempos em tempos
            self.relogio = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
                guard let self = self, NSApp.windows.contains(where: { $0.isVisible && !$0.isMiniaturized }) else { return }
                self.modelo.atualizar()
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }
    func applicationDidBecomeActive(_ n: Notification) { if modelo.lista != nil { modelo.atualizar() } }

    @objc func mostrarEscolha(_ sender: Any? = nil) {
        if escolha == nil {
            escolha = EscolhaController(modelo: modelo) { [weak self] in self?.mostrarGerenciar(oferecer: true) }
            escolha?.recarregar()
            escolha?.window?.center()
            escolha?.ajustarAltura()
        }
        escolha?.showWindow(nil)
        // sem cartão em foco ao abrir: o Tab leva ao primeiro
        escolha?.window?.makeFirstResponder(nil)
    }

    @objc func abrirGerenciar(_ sender: Any?) { mostrarGerenciar(oferecer: true) }

    private func mostrarGerenciar(oferecer: Bool) {
        if gerenciar == nil {
            let g = GerenciarController(modelo: modelo)
            g.aoDesinstalar = { NSApp.terminate(nil) }
            g.recarregar()
            g.window?.center()
            g.ajustarAltura()
            gerenciar = g
            // aberta pelo gerenciador.sh, a oferta já foi feita antes
            if oferecer { g.oferecerPerfis() }
        }
        gerenciar?.showWindow(nil)
    }

    private func montarMenu() {
        let principal = NSMenu()
        func menu(_ titulo: String, _ itens: [NSMenuItem]) -> NSMenu {
            let m = NSMenu(title: titulo)
            itens.forEach(m.addItem)
            let item = NSMenuItem(title: titulo, action: nil, keyEquivalent: "")
            item.submenu = m
            principal.addItem(item)
            return m
        }
        func item(_ t: String, _ a: Selector?, _ k: String = "", _ mods: NSEvent.ModifierFlags = .command, alvo: AnyObject? = nil) -> NSMenuItem {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: k)
            i.keyEquivalentModifierMask = mods
            i.target = alvo
            return i
        }
        let nome = "TechHub"
        _ = menu(nome, [
            item("Escolher conta", #selector(mostrarEscolha(_:)), "1", alvo: self),
            item("Gerenciar contas…", #selector(abrirGerenciar(_:)), ",", alvo: self),
            .separator(),
            item("Ocultar \(nome)", #selector(NSApplication.hide(_:)), "h"),
            item("Ocultar Outros", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("Mostrar Tudo", #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            item("Encerrar \(nome)", #selector(NSApplication.terminate(_:)), "q"),
        ])
        _ = menu("Editar", [
            item("Desfazer", Selector(("undo:")), "z"),
            item("Refazer", Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item("Recortar", #selector(NSText.cut(_:)), "x"),
            item("Copiar", #selector(NSText.copy(_:)), "c"),
            item("Colar", #selector(NSText.paste(_:)), "v"),
            item("Selecionar Tudo", #selector(NSText.selectAll(_:)), "a"),
        ])
        // as ações de conta valem na janela de gerenciar (ela responde a elas)
        _ = menu("Conta", [
            item("Incluir conta…", #selector(GerenciarController.incluirConta(_:)), "n"),
            item("Abrir", #selector(GerenciarController.abrirConta(_:)), "o"),
            item("Fazer login", #selector(GerenciarController.fazerLogin(_:)), "l"),
            item("Editar e-mail…", #selector(GerenciarController.editarEmail(_:)), "e"),
            item("Trazer conversas…", #selector(GerenciarController.trazerConversas(_:)), "t"),
            item("Remover da lista…", #selector(GerenciarController.removerConta(_:)), "\u{8}"),
            .separator(),
            item("Importar lista…", #selector(GerenciarController.importarLista(_:)), "i", [.command, .shift]),
            item("Exportar lista…", #selector(GerenciarController.exportarLista(_:)), "e", [.command, .shift]),
            item("Atalho para cada conta", #selector(GerenciarController.alternarAtalhos(_:))),
            .separator(),
            item("Desinstalar o TechHub…", #selector(GerenciarController.desinstalar(_:))),
        ])
        let janela = menu("Janela", [
            item("Fechar", #selector(NSWindow.performClose(_:)), "w"),
            item("Minimizar", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoom", #selector(NSWindow.performZoom(_:))),
            .separator(),
            item("Trazer Todas para a Frente", #selector(NSApplication.arrangeInFront(_:))),
        ])
        NSApp.mainMenu = principal
        NSApp.windowsMenu = janela
    }
}

let args = CommandLine.arguments
guard args.count >= 3, ["escolher", "gerenciar"].contains(args[1]) else {
    FileHandle.standardError.write("Uso: \"TechHub\" escolher|gerenciar <pasta dos scripts>\n".data(using: .utf8)!)
    exit(2)
}
let app = NSApplication.shared
let delegado = Aplicativo(modo: args[1], scripts: args[2])
app.delegate = delegado
app.setActivationPolicy(.regular)
app.run()
