// Dados das janelas: tudo vem dos scripts do pacote (contas.sh e abrir-conta.sh).
// Nenhuma regra mora aqui; nomes e e-mails vão como argumento, nunca dentro de um comando.

import AppKit

struct Plataforma: Decodable {
    let id: String
    let rotulo: String
    let cor: String
    let sigla: String
    let imagem: String
}

struct Conta: Decodable, Equatable {
    let plataforma: String
    let rotulo: String
    let nome: String
    let email: String
    let principal: Bool
    let estado: String        // nao-instalado, aberta, segundo-plano, sem-login, pronta
    let texto_estado: String
    let login: String         // "1", "0" ou vazio (o app não tem login lido pela ferramenta)
    let abertura: String      // aberta, segundo plano ou vazio
    let instalado: Bool
    let pode_trazer: Bool
    let icone: String
    let selo_cor: String
    let iniciais: String

    var chave: String { plataforma + "\u{1F}" + nome }
    var titulo: String { rotulo + " " + nome }
}

struct Lista: Decodable, Equatable {
    let versao: String
    let lista_invalida: Bool
    let aviso_lista: String
    let atalhos_por_conta: Bool
    let icone_janela: String
    let plataformas: [Plataforma]
    let contas: [Conta]

    static func == (a: Lista, b: Lista) -> Bool {
        a.contas == b.contas && a.atalhos_por_conta == b.atalhos_por_conta && a.lista_invalida == b.lista_invalida
    }
    func plataforma(_ id: String) -> Plataforma? { plataformas.first { $0.id == id } }

    // Contas agrupadas na ordem das plataformas do pacote
    var grupos: [(Plataforma, [Conta])] {
        plataformas.compactMap { p in
            let cs = contas.filter { $0.plataforma == p.id }
            return cs.isEmpty ? nil : (p, cs)
        }
    }
}

struct Resposta: Decodable {
    let tipo: String
    let titulo: String
    let texto: String
    let sim: String
    let nao: String
    let aviso: String?
    let nome: String?
    let perfis: [String]?
}

final class Scripts {
    let pasta: String
    private var lancados = Set<Process>()

    init(pasta: String) { self.pasta = pasta }

    // Roda um script e devolve código e saída, na fila principal
    func executar(_ script: String, _ args: [String], _ fim: @escaping (Int32, Data) -> Void) {
        let caminho = (pasta as NSString).appendingPathComponent(script)
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/bash")
            p.arguments = [caminho] + args
            p.standardInput = FileHandle.nullDevice
            let saida = Pipe()
            p.standardOutput = saida
            do { try p.run() } catch {
                DispatchQueue.main.async { fim(127, Data()) }
                return
            }
            let dados = saida.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            DispatchQueue.main.async { fim(p.terminationStatus, dados) }
        }
    }

    // contas.sh <subcomando> ...; a resposta vem em JSON
    func contas(_ args: [String], _ fim: @escaping (Int32, Resposta?) -> Void) {
        executar("contas.sh", args) { codigo, dados in
            fim(codigo, try? JSONDecoder().decode(Resposta.self, from: dados))
        }
    }

    // Abre a conta como os atalhos fazem; não espera o app
    func abrirConta(_ conta: Conta) { lancar("abrir-conta.sh", [conta.nome, conta.plataforma]) }

    func lancar(_ script: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [(pasta as NSString).appendingPathComponent(script)] + args
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        p.terminationHandler = { [weak self] fim in
            DispatchQueue.main.async { self?.lancados.remove(fim) }
        }
        if (try? p.run()) != nil { lancados.insert(p) }
    }
}

// Lista atual, lida de novo de tempos em tempos e depois de cada ação
final class Modelo {
    static let mudou = Notification.Name("TechHubListaMudou")
    let scripts: Scripts
    private(set) var lista: Lista?
    private var lendo = false
    private var deNovo = false

    init(scripts: Scripts) { self.scripts = scripts }

    func atualizar(_ fim: ((Bool) -> Void)? = nil) {
        if lendo { deNovo = true; fim?(lista != nil); return }
        lendo = true
        scripts.executar("contas.sh", ["listar"]) { [weak self] _, dados in
            guard let self = self else { return }
            self.lendo = false
            let nova = try? JSONDecoder().decode(Lista.self, from: dados)
            if let nova = nova, nova != self.lista || self.lista == nil {
                self.lista = nova
                NotificationCenter.default.post(name: Modelo.mudou, object: self)
            }
            fim?(nova != nil)
            if self.deNovo { self.deNovo = false; self.atualizar() }
        }
    }
}

// Alertas em folha, com os textos que os scripts escrevem
enum Aviso {
    static func mostrar(_ r: Resposta, em janela: NSWindow?, destrutivo: Bool = false, _ fim: ((Bool) -> Void)? = nil) {
        guard !r.tipo.isEmpty else { fim?(false); return }
        let a = NSAlert()
        a.messageText = r.titulo
        a.informativeText = r.texto
        switch r.tipo {
        case "erro": a.alertStyle = .critical
        case "aviso": a.alertStyle = .warning
        default: a.alertStyle = .informational
        }
        if r.tipo == "pergunta" {
            let sim = a.addButton(withTitle: r.sim.isEmpty ? "OK" : r.sim)
            if destrutivo { sim.hasDestructiveAction = true }
            a.addButton(withTitle: r.nao.isEmpty ? "Cancelar" : r.nao).keyEquivalent = "\u{1b}"
        } else {
            a.addButton(withTitle: "OK")
        }
        let tratar: (NSApplication.ModalResponse) -> Void = { fim?($0 == .alertFirstButtonReturn) }
        if let janela = janela, janela.isVisible { a.beginSheetModal(for: janela, completionHandler: tratar) }
        else { tratar(a.runModal()) }
    }

    static func falha(_ texto: String, em janela: NSWindow?) {
        mostrar(Resposta(tipo: "erro", titulo: "Não foi possível concluir", texto: texto, sim: "", nao: "", aviso: nil, nome: nil, perfis: nil), em: janela)
    }
}
