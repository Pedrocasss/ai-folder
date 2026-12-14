// AI Folder — escolher, por pasta, que agente de IA abre (Claude Code, Codex, Gemini CLI), com que conta e com que modelo.
// Janela com navegador de pastas + painel na barra de menu. Os porteiros em ~/.ai-folder/bin leem os ficheiros que esta app escreve.
import SwiftUI
import AppKit
import Combine
import ServiceManagement

// MARK: - Idioma (português se o Mac estiver em português; senão inglês)

let emPortugues = (ProcessInfo.processInfo.environment["AI_FOLDER_LANG"] ?? Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("pt")
/// Texto na língua do Mac: o código está em português; o inglês vem da tabela.
func t(_ pt: String) -> String { emPortugues ? pt : (traducoes[pt] ?? pt) }

// MARK: - Agentes

/// AI_FOLDER_HOME: usar outra pasta pessoal (testes e imagens sem tocar na configuração verdadeira).
let homeTeste = ProcessInfo.processInfo.environment["AI_FOLDER_HOME"]
let home = homeTeste ?? NSHomeDirectory()
/// AI_FOLDER_ECRA (testes e imagens): abre já num ecrã — definicoes, novo-agente, pasta:<caminho> ou perfil:<id>.
let ecraInicial = ProcessInfo.processInfo.environment["AI_FOLDER_ECRA"] ?? ""
let base = home + "/.ai-folder"

struct Agente: Identifiable, Codable, Hashable {
    var id: String                   // nome do comando
    var nome: String
    var simbolo: String
    var cor: String
    var variavelConta: String        // variável que aponta para a pasta do perfil ("" = uma só conta)
    var pastaPrincipal: String       // a configuração «de sempre» desse agente (perfil principal)
    var partilhar: [String]          // o que se liga da principal para os perfis novos (relativo à pasta do perfil)
    var modoModelo: String           // "env" (variável), "flag" (opção do comando) ou "" (não se escolhe)
    var chaveModelo: String          // nome da variável ou da opção
    var valorModelo: String          // valor, com %s no lugar do modelo
    var modelos: [String]            // atalhos; qualquer outro id escreve-se à mão
    var exemploModelo: String
    var login: String                // comando de login (depois do binário; %@ = o binário)
    var notaLogin: String            // quando não há comando de login
    var instalar: String             // onde se instala
    var proprio: Bool                // acrescentado pelo utilizador
    var continuar: [String] = []     // argumentos que retomam a última conversa desta pasta ([] = o agente não deixa)

    var umaConta: Bool { variavelConta.isEmpty }

    init(id: String, nome: String, simbolo: String, cor: String, variavelConta: String, pastaPrincipal: String, partilhar: [String],
         modoModelo: String, chaveModelo: String, valorModelo: String, modelos: [String], exemploModelo: String,
         login: String, notaLogin: String, instalar: String, proprio: Bool, continuar: [String] = []) {
        self.id = id; self.nome = nome; self.simbolo = simbolo; self.cor = cor; self.variavelConta = variavelConta; self.pastaPrincipal = pastaPrincipal
        self.partilhar = partilhar; self.modoModelo = modoModelo; self.chaveModelo = chaveModelo; self.valorModelo = valorModelo; self.modelos = modelos
        self.exemploModelo = exemploModelo; self.login = login; self.notaLogin = notaLogin; self.instalar = instalar; self.proprio = proprio
        self.continuar = continuar
    }
    /// Tolerante: um campo que falte (config de outra versão) fica com o valor por omissão, em vez de a config inteira deixar de se ler.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func s(_ k: CodingKeys, _ p: String = "") -> String { (try? c.decodeIfPresent(String.self, forKey: k)) ?? nil ?? p }
        id = s(.id); nome = s(.nome); simbolo = s(.simbolo, "terminal.fill"); cor = s(.cor, "#8E8E93")
        variavelConta = s(.variavelConta); pastaPrincipal = s(.pastaPrincipal)
        partilhar = ((try? c.decodeIfPresent([String].self, forKey: .partilhar)) ?? nil) ?? []
        modoModelo = s(.modoModelo); chaveModelo = s(.chaveModelo); valorModelo = s(.valorModelo, "%s")
        modelos = ((try? c.decodeIfPresent([String].self, forKey: .modelos)) ?? nil) ?? []
        exemploModelo = s(.exemploModelo); login = s(.login); notaLogin = s(.notaLogin); instalar = s(.instalar)
        continuar = ((try? c.decodeIfPresent([String].self, forKey: .continuar)) ?? nil) ?? []
        proprio = true   // o que vem da configuração é sempre do utilizador
    }
    var escolheModelo: Bool { !modoModelo.isEmpty && !chaveModelo.isEmpty }
}

let agentesBase: [Agente] = [
    .init(id: "claude", nome: "Claude Code", simbolo: "asterisk", cor: "#D97757", variavelConta: "CLAUDE_CONFIG_DIR", pastaPrincipal: home + "/.claude",
          partilhar: ["CLAUDE.md", "settings.json", "skills", "plugins", "agents", "commands", "output-styles"],
          modoModelo: "env", chaveModelo: "ANTHROPIC_MODEL", valorModelo: "%s",
          modelos: ["opus", "sonnet", "haiku"], exemploModelo: "claude-opus-4-1", login: "auth logout >/dev/null 2>&1; %@ auth login", notaLogin: "",
          instalar: "https://docs.claude.com/en/docs/claude-code", proprio: false, continuar: ["--continue"]),
    .init(id: "codex", nome: "Codex", simbolo: "chevron.left.forwardslash.chevron.right", cor: "#10A37F", variavelConta: "CODEX_HOME", pastaPrincipal: home + "/.codex",
          partilhar: ["config.toml", "AGENTS.md", "prompts"], modoModelo: "flag", chaveModelo: "-c", valorModelo: "model=\"%s\"",
          modelos: [], exemploModelo: "gpt-5.5", login: "logout >/dev/null 2>&1; %@ login", notaLogin: "",
          instalar: "https://developers.openai.com/codex/cli", proprio: false, continuar: ["resume", "--last"]),
    .init(id: "gemini", nome: "Gemini CLI", simbolo: "sparkle", cor: "#4285F4", variavelConta: "GEMINI_CLI_HOME", pastaPrincipal: home,
          partilhar: [".gemini/settings.json", ".gemini/GEMINI.md", ".gemini/extensions"], modoModelo: "env", chaveModelo: "GEMINI_MODEL", valorModelo: "%s",
          modelos: [], exemploModelo: "gemini-2.5-pro", login: "", notaLogin: "No Gemini CLI, a sessão inicia-se ao abrir; para trocar de conta usa /auth.",
          instalar: "https://geminicli.com", proprio: false, continuar: ["--resume", "latest"]),
    .init(id: "grok", nome: "Grok Build", simbolo: "bolt.fill", cor: "#6B7280", variavelConta: "GROK_HOME", pastaPrincipal: home + "/.grok",
          partilhar: ["config.toml"], modoModelo: "env", chaveModelo: "GROK_DEFAULT_MODEL", valorModelo: "%s",
          modelos: [], exemploModelo: "grok-build", login: "login", notaLogin: "",
          instalar: "https://docs.x.ai/build/overview", proprio: false, continuar: ["--continue"]),
    .init(id: "muse", nome: "Muse Code", simbolo: "wand.and.stars", cor: "#0866FF", variavelConta: "", pastaPrincipal: "",
          partilhar: [], modoModelo: "flag", chaveModelo: "--model", valorModelo: "%s",
          modelos: ["muse-spark-1.3", "muse-spark-1.2", "muse-ember-1.1"], exemploModelo: "muse-spark-1.3", login: "",
          notaLogin: "No Muse Code, a sessão inicia-se ao abrir; para trocar de conta usa /login.",
          instalar: "https://dev.meta.ai/docs/muse-code/", proprio: false),
]
/// Os agentes acrescentados pelo utilizador (vêm da configuração; a Loja mantém isto atualizado).
var agentesProprios: [Agente] = []
var agentes: [Agente] { agentesBase + agentesProprios }
let idsBase = Set(agentesBase.map(\.id))
/// Os agentes próprios que se podem usar: id válido, sem repetir um de origem nem outro próprio.
func limparProprios(_ l: [Agente]) -> [Agente] {
    var vistos = idsBase
    return l.filter { a in idAgenteValido(a.id) && vistos.insert(a.id).inserted }.map { var a = $0; a.proprio = true; return a }
}
let agenteDesconhecido = Agente(id: "?", nome: "?", simbolo: "questionmark", cor: "#8E8E93", variavelConta: "", pastaPrincipal: "", partilhar: [],
                                modoModelo: "", chaveModelo: "", valorModelo: "%s", modelos: [], exemploModelo: "", login: "", notaLogin: "", instalar: "", proprio: true)
func agente(_ id: String) -> Agente { agentes.first { $0.id == id } ?? agenteDesconhecido }

/// Comandos que um agente novo (ou o atalho) não pode tapar.
let reservados: Set<String> = ["ai-folder-run", "open-login", "ls", "cd", "cp", "mv", "rm", "git", "sh", "zsh", "bash", "open", "sudo", "node", "npm", "npx", "python", "python3", "brew", "swift", "ssh", "make"]
func comandoDoSistema(_ a: String) -> Bool { ["/bin", "/usr/bin", "/sbin", "/usr/sbin"].contains { FileManager.default.fileExists(atPath: $0 + "/" + a) } }
func idAgenteValido(_ a: String) -> Bool { a.range(of: "^[a-z][a-z0-9._-]{0,29}$", options: .regularExpression) != nil && !reservados.contains(a) && !comandoDoSistema(a) }
func variavelValida(_ v: String) -> Bool { v.range(of: "^[A-Za-z_][A-Za-z0-9_]{0,63}$", options: .regularExpression) != nil }

/// Onde está o binário verdadeiro (fora de ~/.ai-folder/bin), ou nil se não está instalado.
func binario(_ id: String) -> String? {
    let caminhos = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        + [home + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", home + "/.npm-global/bin", home + "/.bun/bin"]
    for d in caminhos where d != base + "/bin" && d != NSHomeDirectory() + "/.ai-folder/bin" {
        let f = d + "/" + id
        if FileManager.default.isExecutableFile(atPath: f) { return f }
    }
    return nil
}

// MARK: - Dados

struct Perfil: Codable, Identifiable, Hashable {
    var id: String
    var nome: String
    var cor: String
    var agente: String
    var pastaConfig: String
    var modelo: String
    var navegador: String
}
/// Regra de uma pasta para um agente: perfil e/ou modelo ("" = herdar).
struct RegraPasta: Codable, Hashable { var pasta: String; var agente: String; var perfil: String; var modelo: String }
/// Que agente abre o atalho nesta pasta.
struct AgentePasta: Codable, Hashable { var pasta: String; var agente: String }
struct Config: Codable {
    var perfis: [Perfil]
    var regras: [RegraPasta]
    var agentesPasta: [AgentePasta]
    var raizes: [String]
    var padroes: [String: String]    // agente → perfil por omissão
    var agentePadrao: String
    var atalho: String
    var agentesProprios: [Agente]?   // opcional: as configurações antigas não o têm
}
/// ligada: nil = o AI Folder não sabe ver a sessão deste agente.
struct Sessao { var ligada: Bool?; var texto: String }

let configPath = base + "/config.json"
let ignorar: Set<String> = ["node_modules", "dist", "build", ".git", "venv", ".venv", "__pycache__", "Pods", "DerivedData", "target", "vendor", ".next"]
let paleta = ["#5B5BD6", "#1A9B6B", "#E5484D", "#F76B15", "#0090FF", "#D6409F", "#8E4EC6", "#12A594"]
let navegadores: [(id: String, nome: String)] = [("copiar", "Copiar o link"), ("Google Chrome", "Chrome"), ("Safari", "Safari"), ("Firefox", "Firefox")]

func padraoConfig() -> Config {
    let fm = FileManager.default
    let raizes = ["/Developer", "/Projects", "/Desktop"].map { home + $0 }.filter { fm.fileExists(atPath: $0) }
    var perfis: [Perfil] = []; var padroes: [String: String] = [:]
    for (i, a) in agentesBase.enumerated() where a.id == "claude" || binario(a.id) != nil {
        perfis.append(perfilPrincipal(a, cor: paleta[i % paleta.count]))
        padroes[a.id] = "principal-\(a.id)"
    }
    return Config(perfis: perfis, regras: [], agentesPasta: [], raizes: raizes.isEmpty ? [home] : [raizes[0]], padroes: padroes, agentePadrao: "claude", atalho: "ai", agentesProprios: [])
}
func perfilPrincipal(_ a: Agente, cor: String) -> Perfil {
    Perfil(id: "principal-\(a.id)", nome: t("Principal"), cor: cor, agente: a.id, pastaConfig: a.pastaPrincipal, modelo: "", navegador: "copiar")
}

func lerConfig() -> Config {
    guard let d = FileManager.default.contents(atPath: configPath) else { return padraoConfig() }
    if let c = try? JSONDecoder().decode(Config.self, from: d) { return c }
    // não se lê (versão antiga ou ficheiro estragado): guarda uma cópia antes de recomeçar, para nunca se perder a configuração
    let copia = configPath + ".ilegivel-" + String(Int(Date().timeIntervalSince1970))
    try? FileManager.default.copyItem(atPath: configPath, toPath: copia)
    NSLog("AI Folder: configuração ilegível guardada em %@", copia)
    return padraoConfig()
}

/// Grava a configuração e os ficheiros simples que os porteiros leem; (re)cria o atalho.
func gravarConfig(_ c: Config, atalhoAntigo: String? = nil) {
    let fm = FileManager.default
    try? fm.createDirectory(atPath: base + "/bin", withIntermediateDirectories: true)
    let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    if let d = try? enc.encode(c) { try? d.write(to: URL(fileURLWithPath: configPath), options: .atomic) }
    let l = { (s: String) in s.replacingOccurrences(of: "|", with: "").replacingOccurrences(of: "\n", with: "") }
    let linhas: (String, [[String]]) -> Void = { nome, ls in
        try? (ls.map { $0.map(l).joined(separator: "|") }.joined(separator: "\n") + "\n").write(toFile: base + "/" + nome, atomically: true, encoding: .utf8)
    }
    linhas("profiles", c.perfis.map { [$0.id, $0.agente, $0.pastaConfig, $0.modelo] })
    linhas("folders", c.regras.map { [$0.pasta, $0.agente, $0.perfil, $0.modelo] })
    linhas("agents", c.agentesPasta.map { [$0.pasta, $0.agente] })
    linhas("defaults", c.padroes.sorted { $0.key < $1.key }.map { [$0.key, $0.value] } + [["agente", c.agentePadrao]])
    let todos = agentesBase + limparProprios(c.agentesProprios ?? [])
    linhas("agentdefs", todos.map { [$0.id, $0.variavelConta, $0.pastaPrincipal, $0.modoModelo, $0.chaveModelo, $0.valorModelo] })
    // um lançador por agente (o mesmo nome do comando verdadeiro, à frente no PATH); os de agentes apagados saem
    let marca = "# Lançador do AI Folder"
    for a in todos {
        let f = base + "/bin/" + a.id
        let txt = "#!/bin/sh\n\(marca)\nexec \"$HOME/.ai-folder/bin/ai-folder-run\" \(a.id) \"$@\"\n"
        if (try? String(contentsOfFile: f, encoding: .utf8)) != txt { try? txt.write(toFile: f, atomically: true, encoding: .utf8); chmod(f, 0o755) }
    }
    let ids = Set(todos.map(\.id))
    for f in (try? fm.contentsOfDirectory(atPath: base + "/bin")) ?? [] where !ids.contains(f) {
        if let txt = try? String(contentsOfFile: base + "/bin/" + f, encoding: .utf8), txt.contains(marca) { try? fm.removeItem(atPath: base + "/bin/" + f) }
    }
    if let a = atalhoAntigo, a != c.atalho, atalhoValido(a), fm.fileExists(atPath: base + "/bin/" + a) { try? fm.removeItem(atPath: base + "/bin/" + a) }
    if atalhoValido(c.atalho) {
        let f = base + "/bin/" + c.atalho
        try? "#!/bin/sh\n# Atalho do AI Folder: abre o agente definido para a pasta atual.\nexec \"$HOME/.ai-folder/bin/ai-folder-run\" --agente \"$@\"\n".write(toFile: f, atomically: true, encoding: .utf8)
        chmod(f, 0o755)
    }
}
func atalhoValido(_ a: String) -> Bool {
    a.range(of: "^[a-z][a-z0-9-]{0,19}$", options: .regularExpression) != nil && !reservados.contains(a) && !agentes.contains { $0.id == a }
}
/// Já existe outro comando com este nome no PATH (ex.: `code` do VS Code)?
func atalhoEmConflito(_ a: String) -> String? {
    for d in (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init) + ["/usr/local/bin", "/opt/homebrew/bin"] where d != base + "/bin" {
        if FileManager.default.isExecutableFile(atPath: d + "/" + a) { return d + "/" + a }
    }
    return nil
}

func lerJSON(_ f: String) -> [String: Any]? {
    guard let d = FileManager.default.contents(atPath: f) else { return nil }
    return try? JSONSerialization.jsonObject(with: d) as? [String: Any]
}
func lerSessao(_ p: Perfil) -> Sessao {
    let fm = FileManager.default
    switch p.agente {
    case "claude":
        let f = p.pastaConfig == home + "/.claude" ? home + "/.claude.json" : p.pastaConfig + "/.claude.json"
        if let e = (lerJSON(f)?["oauthAccount"] as? [String: Any])?["emailAddress"] as? String { return Sessao(ligada: true, texto: e) }
    case "codex":
        if fm.fileExists(atPath: p.pastaConfig + "/auth.json") { return Sessao(ligada: true, texto: t("Sessão iniciada")) }
    case "gemini":
        let g = p.pastaConfig + "/.gemini"
        if let e = lerJSON(g + "/google_accounts.json")?["active"] as? String, !e.isEmpty { return Sessao(ligada: true, texto: e) }
        if fm.fileExists(atPath: g + "/oauth_creds.json") { return Sessao(ligada: true, texto: t("Sessão iniciada")) }
    default:
        // outros agentes: um ficheiro de credenciais conhecido diz que há sessão; sem ele não se sabe (pode estar no porta-chaves)
        let pasta = p.pastaConfig.isEmpty ? agente(p.agente).pastaPrincipal : p.pastaConfig
        if !pasta.isEmpty, ["auth.json", "credentials.json", "auth", "oauth_creds.json"].contains(where: { fm.fileExists(atPath: pasta + "/" + $0) }) {
            return Sessao(ligada: true, texto: t("Sessão iniciada"))
        }
        return Sessao(ligada: nil, texto: t("Sessão gerida pelo agente"))
    }
    return Sessao(ligada: false, texto: t("Sem sessão iniciada"))
}

func subpastas(_ url: URL) -> [URL] {
    guard let itens = try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey], options: [.skipsHiddenFiles]) else { return [] }
    return itens.filter { u in
        let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return v?.isDirectory == true && v?.isPackage != true && !ignorar.contains(u.lastPathComponent)
    }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
}

func aspas(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
func nomeCurto(_ p: String) -> String { p == home ? t("Pasta pessoal") : (p as NSString).lastPathComponent }
func caminhoBonito(_ p: String) -> String { p.hasPrefix(home) ? "~" + p.dropFirst(home.count) : p }
func nomeModelo(_ m: String) -> String { m.isEmpty ? t("Por omissão") : (["opus": "Opus", "sonnet": "Sonnet", "haiku": "Haiku"][m] ?? m) }

func abrirTerminal(_ comando: String) {
    let f = NSTemporaryDirectory() + "ai-folder-\(UUID().uuidString).command"
    try? "#!/bin/zsh -l\nrm -f \(aspas(f))\nclear\n\(comando)\n".write(toFile: f, atomically: true, encoding: .utf8)
    chmod(f, 0o700)
    NSWorkspace.shared.open([URL(fileURLWithPath: f)], withApplicationAt: URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app"), configuration: NSWorkspace.OpenConfiguration())
}

// MARK: - Telemóvel (sessões tmux que um painel remoto, como o Collie, mostra no telemóvel)

/// Uma sessão aberta pelo AI Folder para o telemóvel: uma sessão tmux marcada com a pasta e o agente.
struct SessaoRemota: Identifiable, Hashable { let id: String; let pasta: String; let agente: String }
struct EstadoRemoto: Equatable { var tmux: String?; var collie: String?; var collieAtivo = false; var url: String? }

/// Nos testes (AI_FOLDER_HOME) usa outro servidor tmux, para não aparecer nada no telemóvel verdadeiro.
let tmuxSocket: [String] = homeTeste != nil ? ["-L", "aifolder-teste"] : []

/// Corre um programa curto e devolve o código de saída e o que escreveu (com limite de tempo).
func correr(_ bin: String, _ args: [String], espera: Double = 3) -> (Int32, String) {
    let p = Process(); p.executableURL = URL(fileURLWithPath: bin); p.arguments = args
    let saida = Pipe(); p.standardOutput = saida; p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return (-1, "") }
    var dados = Data()
    let leitura = DispatchQueue(label: "ai-folder.correr")
    let fim = DispatchSemaphore(value: 0)
    leitura.async { dados = saida.fileHandleForReading.readDataToEndOfFile(); fim.signal() }
    if fim.wait(timeout: .now() + espera) == .timedOut { p.terminate(); return (-2, "") }
    p.waitUntilExit()
    return (p.terminationStatus, String(decoding: dados, as: UTF8.self))
}

/// Nome da sessão: legível (pasta e agente) e único (hash estável do caminho completo e do agente).
func nomeSessao(_ pasta: String, _ agente: String) -> String {
    var h: UInt32 = 2166136261   // FNV-1a: o mesmo valor em todas as execuções (o hashValue do Swift muda)
    for b in (pasta + "|" + agente).utf8 { h = (h ^ UInt32(b)) &* 16777619 }
    let limpar = { (x: String, n: Int) in String(x.lowercased().map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" }.prefix(n)) }
    return "ai-" + limpar((pasta as NSString).lastPathComponent, 24) + "-" + limpar(agente, 12) + "-" + String(format: "%06x", h & 0xFFFFFF)
}

// MARK: - Estado

final class Loja: ObservableObject {
    @Published var config: Config { didSet { agentesProprios = limparProprios(config.agentesProprios ?? []) } }
    @Published var sessoes: [String: Sessao] = [:]
    @Published var instalados: [String: Bool] = [:]
    @Published var remotas: [SessaoRemota] = []
    @Published var remoto = EstadoRemoto()
    private var ultimoRemoto = Date.distantPast
    /// Uma só fila, em série: os comandos do tmux não bloqueiam a interface e os resultados chegam pela ordem certa.
    private let filaRemoto = DispatchQueue(label: "ai-folder.remoto", qos: .userInitiated)

    init() {
        var c = lerConfig()
        agentesProprios = limparProprios(c.agentesProprios ?? [])
        // um atalho antigo com o nome de um agente (ex.: grok) ficava tapado pelo lançador do agente: volta a «ai»
        if !atalhoValido(c.atalho) && agentes.contains(where: { $0.id == c.atalho }) { c.atalho = "ai" }
        config = c
        gravarConfig(config); atualizar()
    }

    var perfis: [Perfil] { config.perfis }
    func perfis(de a: String) -> [Perfil] { config.perfis.filter { $0.agente == a } }
    func perfil(_ id: String) -> Perfil? { config.perfis.first { $0.id == id } }
    func padrao(_ a: String) -> Perfil? { config.padroes[a].flatMap { perfil($0) } ?? perfis(de: a).first }

    func atualizar() {
        var s: [String: Sessao] = [:]
        for p in config.perfis { s[p.id] = lerSessao(p) }
        sessoes = s
        instalados = Dictionary(agentes.map { ($0.id, binario($0.id) != nil) }, uniquingKeysWith: { a, _ in a })
        atualizarRemoto()
    }

    /// Sessões do telemóvel (sempre) e estado do Collie e do Tailscale (de 20 em 20 s, ou já, se `forcar`).
    func atualizarRemoto(forcar: Bool = false) {
        if modoFotos { return }   // as imagens usam um estado inventado: nada desta máquina
        let completo = forcar || Date().timeIntervalSince(ultimoRemoto) > 20
        if completo { ultimoRemoto = Date() }
        let anterior = remoto
        filaRemoto.async {
            var e = anterior
            e.tmux = binario("tmux")
            var lista: [SessaoRemota] = []
            if let tmux = e.tmux {
                let (codigo, txt) = correr(tmux, tmuxSocket + ["list-sessions", "-F", "#{session_name}\t#{@aifolder_pasta}\t#{@aifolder_agente}"], espera: 2)
                if codigo == 0 {
                    for l in txt.split(separator: "\n") {
                        let c = l.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
                        if c.count == 3, !c[1].isEmpty { lista.append(SessaoRemota(id: c[0], pasta: c[1], agente: c[2])) }
                    }
                }
            }
            if completo {
                e.collie = binario("collie")
                let (codigo, http) = e.collie == nil ? (-1, "") : correr("/usr/bin/curl", ["-s", "-o", "/dev/null", "-w", "%{http_code}", "--max-time", "1", "http://127.0.0.1:8787/"])
                e.collieAtivo = codigo == 0 && !http.isEmpty && http != "000"
                e.url = nil
                if let ts = binario("tailscale"), case let (0, txt) = correr(ts, ["status", "--json"]),
                   let j = try? JSONSerialization.jsonObject(with: Data(txt.utf8)) as? [String: Any],
                   (j["BackendState"] as? String) == "Running",
                   let dns = (j["Self"] as? [String: Any])?["DNSName"] as? String, !dns.isEmpty {
                    e.url = "https://" + (dns.hasSuffix(".") ? String(dns.dropLast()) : dns)
                }
            }
            let final = e
            DispatchQueue.main.async {
                if self.remotas != lista { self.remotas = lista }
                var r = final
                if !completo { r.collie = self.remoto.collie; r.collieAtivo = self.remoto.collieAtivo; r.url = self.remoto.url }
                if self.remoto != r { self.remoto = r }
            }
        }
    }
    func remota(_ pasta: String, _ agente: String? = nil) -> SessaoRemota? {
        remotas.first { $0.pasta == pasta && (agente == nil || $0.agente == agente) }
    }
    /// Abre o agente (ou o da pasta) numa sessão tmux em segundo plano, com o perfil e o modelo da pasta: o painel do telemóvel mostra-a.
    /// `continuar`: retoma a última conversa do agente nesta pasta (com a conta da pasta), em vez de começar uma nova.
    func abrirNoTelemovel(_ a: String?, em pasta: String, continuar: Bool = false) {
        let ag = a ?? agenteEfetivo(pasta).agente
        let extra = continuar ? agente(ag).continuar.map(aspas).joined(separator: " ") : ""
        let nome = nomeSessao(pasta, ag)
        filaRemoto.async {
            guard let tmux = binario("tmux") else { return }
            guard correr(tmux, tmuxSocket + ["has-session", "-t", "=" + nome]).0 != 0 else { return }
            // shell interativa de login (o mesmo PATH que no Terminal); o `cd` garante a pasta certa mesmo que o tmux
            // leia o -c como formato (um «#» no nome); quando o agente sai, a sessão fecha
            let cmd = "cd -- \(aspas(pasta)) || exit 1; exec \(aspas(base + "/bin/ai-folder-run")) \(aspas(ag)) \(extra)"
            // uma só chamada: criar e marcar não se podem separar (a marca nunca vai parar a outra sessão)
            _ = correr(tmux, tmuxSocket + ["new-session", "-d", "-s", nome, "-c", pasta.replacingOccurrences(of: "#", with: "##"), "/bin/zsh", "-ilc", cmd,
                                           ";", "set-option", "-t", "=" + nome + ":", "@aifolder_pasta", pasta,
                                           ";", "set-option", "-t", "=" + nome + ":", "@aifolder_agente", ag])
        }
        atualizarRemoto()
    }
    func pararNoTelemovel(_ s: SessaoRemota) {
        filaRemoto.async { if let tmux = binario("tmux") { _ = correr(tmux, tmuxSocket + ["kill-session", "-t", "=" + s.id]) } }
        atualizarRemoto()
    }
    func gravar(atalhoAntigo: String? = nil) { gravarConfig(config, atalhoAntigo: atalhoAntigo); atualizar() }

    func regra(_ pasta: String, _ a: String) -> RegraPasta? { config.regras.first { $0.pasta == pasta && $0.agente == a } }
    func agenteProprio(_ pasta: String) -> String? { config.agentesPasta.first { $0.pasta == pasta }?.agente }
    func temRegras(_ pasta: String) -> Bool { agenteProprio(pasta) != nil || config.regras.contains { $0.pasta == pasta } }

    /// O agente que o atalho abre nesta pasta, e de onde vem (nil = agente por omissão).
    func agenteEfetivo(_ pasta: String) -> (agente: String, origem: String?) {
        let m = config.agentesPasta.filter { (pasta + "/").hasPrefix($0.pasta + "/") }.max { $0.pasta.count < $1.pasta.count }
        return (m?.agente ?? config.agentePadrao, m?.pasta)
    }
    /// Perfil e modelo efetivos de um agente numa pasta, e de onde vêm. A mesma regra dos porteiros.
    func efetivo(_ pasta: String, _ a: String) -> (perfil: Perfil?, origemPerfil: String?, modelo: String, origemModelo: String?) {
        var pP: RegraPasta?; var pM: RegraPasta?
        for r in config.regras where r.agente == a && (pasta + "/").hasPrefix(r.pasta + "/") {
            if !r.perfil.isEmpty, r.pasta.count > (pP?.pasta.count ?? -1) { pP = r }
            if !r.modelo.isEmpty, r.pasta.count > (pM?.pasta.count ?? -1) { pM = r }
        }
        let perfil = pP.flatMap { perfil($0.perfil) } ?? padrao(a)
        if let m = pM, m.pasta.count >= (pP?.pasta.count ?? 0) { return (perfil, pP?.pasta, m.modelo, m.pasta) }
        return (perfil, pP?.pasta, perfil?.modelo ?? "", nil)
    }

    func definirRegra(_ pasta: String, _ a: String, perfil: String? = nil, modelo: String? = nil) {
        var r = regra(pasta, a) ?? RegraPasta(pasta: pasta, agente: a, perfil: "", modelo: "")
        if let perfil { r.perfil = perfil }
        if let modelo { r.modelo = modelo }
        config.regras.removeAll { $0.pasta == pasta && $0.agente == a }
        if !r.perfil.isEmpty || !r.modelo.isEmpty { config.regras.append(r) }
        gravar()
    }
    func definirAgente(_ pasta: String, _ a: String?) {
        config.agentesPasta.removeAll { $0.pasta == pasta }
        if let a { config.agentesPasta.append(AgentePasta(pasta: pasta, agente: a)) }
        gravar()
    }
    func alterarPerfil(_ p: Perfil) { if let i = config.perfis.firstIndex(where: { $0.id == p.id }) { config.perfis[i] = p; gravar() } }

    /// Pode ter mais um perfil? (os agentes de uma só conta ficam com o principal)
    func podeNovoPerfil(_ a: String) -> Bool { perfis(de: a).isEmpty || !agente(a).umaConta }
    func novoPerfil(_ a: String) -> Perfil {
        let ag = agente(a)
        let n = config.perfis.count
        if perfis(de: a).isEmpty {   // o primeiro perfil de um agente é a configuração de sempre dele
            var p = perfilPrincipal(ag, cor: paleta[n % paleta.count])
            if perfil(p.id) != nil { p.id += "-" + String(UUID().uuidString.prefix(4)).lowercased() }
            config.perfis.append(p)
            if config.padroes[a] == nil || perfil(config.padroes[a]!) == nil { config.padroes[a] = p.id }
            gravar()
            return p
        }
        let id = String(UUID().uuidString.prefix(8)).lowercased()
        let dir = base + "/perfis/" + id
        let fm = FileManager.default
        try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for f in ag.partilhar where fm.fileExists(atPath: ag.pastaPrincipal + "/" + f) {   // regras, definições e extensões iguais às do perfil principal
            let destino = dir + "/" + f
            try? fm.createDirectory(atPath: (destino as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            try? fm.createSymbolicLink(atPath: destino, withDestinationPath: ag.pastaPrincipal + "/" + f)
        }
        let p = Perfil(id: id, nome: "\(t("Conta")) \(perfis(de: a).count + 1)", cor: paleta[n % paleta.count], agente: a, pastaConfig: dir, modelo: "", navegador: "copiar")
        config.perfis.append(p)
        if config.padroes[a] == nil { config.padroes[a] = id }
        gravar()
        return p
    }
    func apagarPerfil(_ id: String) {
        guard let p = perfil(id) else { return }
        config.perfis.removeAll { $0.id == id }
        config.regras = config.regras.compactMap { r in
            guard r.perfil == id else { return r }
            return r.modelo.isEmpty ? nil : RegraPasta(pasta: r.pasta, agente: r.agente, perfil: "", modelo: r.modelo)
        }
        if config.padroes[p.agente] == id { config.padroes[p.agente] = perfis(de: p.agente).first?.id }
        gravar()
    }
    /// Acrescenta ou altera um agente próprio. Devolve um erro para mostrar, ou nil.
    func guardarAgente(_ a: Agente, antigo: String?) -> String? {
        var lista = config.agentesProprios ?? []
        if a.id != antigo {
            if !idAgenteValido(a.id) { return t("O comando tem de ser em minúsculas (letras, números, . _ -) e não pode ser um comando do sistema.") }
            if agentes.contains(where: { $0.id == a.id }) { return t("Já existe um agente com este comando.") }
            if a.id == config.atalho { return t("É o nome do atalho; escolhe outro.") }
        }
        if a.nome.trimmingCharacters(in: .whitespaces).isEmpty { return t("Falta o nome.") }
        if !a.variavelConta.isEmpty && !variavelValida(a.variavelConta) { return t("A variável da conta só pode ter letras, números e _.") }
        if !a.variavelConta.isEmpty && a.pastaPrincipal.isEmpty { return t("Com uma variável de conta, indica também a pasta de configuração de sempre.") }
        if a.modoModelo == "env" && !variavelValida(a.chaveModelo) { return t("A variável do modelo só pode ter letras, números e _.") }
        if a.modoModelo == "flag" && !a.chaveModelo.hasPrefix("-") { return t("A opção do modelo começa por - (ex.: --model).") }
        if let antigo, let i = lista.firstIndex(where: { $0.id == antigo }) {
            let pastaAntiga = lista[i].pastaPrincipal
            lista[i] = a
            if pastaAntiga != a.pastaPrincipal {   // o perfil principal acompanha a pasta de sempre
                for j in config.perfis.indices where config.perfis[j].agente == antigo && config.perfis[j].pastaConfig == pastaAntiga { config.perfis[j].pastaConfig = a.pastaPrincipal }
            }
            if antigo != a.id {   // mudou o comando: leva os perfis e as regras atrás
                for j in config.perfis.indices where config.perfis[j].agente == antigo { config.perfis[j].agente = a.id }
                for j in config.regras.indices where config.regras[j].agente == antigo { config.regras[j].agente = a.id }
                for j in config.agentesPasta.indices where config.agentesPasta[j].agente == antigo { config.agentesPasta[j].agente = a.id }
                if let p = config.padroes.removeValue(forKey: antigo) { config.padroes[a.id] = p }
                if config.agentePadrao == antigo { config.agentePadrao = a.id }
            }
        } else { lista.append(a) }
        config.agentesProprios = lista
        if perfis(de: a.id).isEmpty { _ = novoPerfil(a.id) } else { gravar() }
        return nil
    }
    /// Tira um agente próprio, os perfis e as regras dele. As pastas de configuração ficam.
    func apagarAgente(_ id: String) {
        guard !idsBase.contains(id) else { config.agentesProprios = (config.agentesProprios ?? []).filter { $0.id != id }; gravar(); return }
        config.agentesProprios = (config.agentesProprios ?? []).filter { $0.id != id }
        config.perfis.removeAll { $0.agente == id }
        config.regras.removeAll { $0.agente == id }
        config.agentesPasta.removeAll { $0.agente == id }
        config.padroes.removeValue(forKey: id)
        if config.agentePadrao == id { config.agentePadrao = "claude" }
        gravar()
    }
    func adicionarRaiz(_ p: String) { if !config.raizes.contains(p) { config.raizes.append(p); gravar() } }
    func removerRaiz(_ p: String) { config.raizes.removeAll { $0 == p }; gravar() }

    /// Abre o Terminal na pasta com o porteiro: o mesmo que escrever o comando lá.
    func abrir(_ a: String?, em pasta: String) {
        let cmd = a.map { base + "/bin/" + $0 } ?? base + "/bin/ai-folder-run"
        abrirTerminal("cd \(aspas(pasta)) && \(aspas(cmd))\(a == nil ? " --agente" : "")")
    }
    func login(_ p: Perfil) {
        let ag = agente(p.agente)
        guard let bin = binario(ag.id) else { return }
        var env = "export BROWSER=\(aspas(base + "/bin/open-login")) AI_FOLDER_BROWSER=\(aspas(p.navegador)); "
        if variavelValida(ag.variavelConta) {
            env += p.pastaConfig == ag.pastaPrincipal || p.pastaConfig.isEmpty ? "unset \(ag.variavelConta); " : "export \(ag.variavelConta)=\(aspas(p.pastaConfig)); "
        }
        let titulo = "echo \(aspas(ag.nome + " · " + p.nome)); "
        let nota = ag.notaLogin.isEmpty ? "\(t("A sessão inicia-se ao abrir o")) \(ag.nome)." : t(ag.notaLogin)
        let cmd = ag.login.isEmpty
            ? "echo \(aspas(nota)); \(aspas(bin))"
            : "\(aspas(bin)) " + ag.login.replacingOccurrences(of: "%@", with: aspas(bin))
        abrirTerminal("cd ~ && \(env)\(titulo)\(cmd)")
    }
}

// MARK: - Aparência

extension Color {
    init(hex: String) {
        let v = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x5B5BD6
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
func iniciais(_ nome: String) -> String {
    let partes = nome.split(separator: " ").filter { !$0.isEmpty }
    if partes.count >= 2 { return (String(partes[0].prefix(1)) + String(partes[1].prefix(1))).uppercased() }
    return String(nome.prefix(2)).uppercased()
}

struct Avatar: View {
    let perfil: Perfil; var tamanho: CGFloat = 28
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack {
                Circle().fill(LinearGradient(colors: [Color(hex: perfil.cor), Color(hex: perfil.cor).opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Text(iniciais(perfil.nome)).font(.system(size: tamanho * 0.36, weight: .bold, design: .rounded)).foregroundStyle(.white)
            }.frame(width: tamanho, height: tamanho)
            IconeAgente(id: perfil.agente, tamanho: max(12, tamanho * 0.42)).offset(x: 3, y: 3)
        }
    }
}
struct IconeAgente: View {
    let id: String; var tamanho: CGFloat = 22
    var body: some View {
        let a = agente(id)
        ZStack {
            RoundedRectangle(cornerRadius: tamanho * 0.28).fill(Color(hex: a.cor))
            Image(systemName: a.simbolo).font(.system(size: tamanho * 0.55, weight: .bold)).foregroundStyle(.white)
        }
        .frame(width: tamanho, height: tamanho)
        .overlay(RoundedRectangle(cornerRadius: tamanho * 0.28).strokeBorder(Color(nsColor: .windowBackgroundColor), lineWidth: tamanho > 16 ? 0 : 1.5))
    }
}
struct Etiqueta: View {
    let texto: String; let cor: Color; var suave = false
    var body: some View {
        Text(texto).font(.caption2.weight(.semibold)).lineLimit(1)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .foregroundStyle(suave ? cor : .white)
            .background(Capsule().fill(suave ? cor.opacity(0.14) : cor))
            .fixedSize()
    }
}
struct EstadoPerfil: View {
    @EnvironmentObject var loja: Loja
    let perfil: Perfil
    var body: some View {
        let s = loja.sessoes[perfil.id]
        let instalado = loja.instalados[perfil.agente] == true
        HStack(spacing: 5) {
            Circle().fill(!instalado || s == nil ? Color.secondary : (s?.ligada == true ? Color.green : s?.ligada == false ? Color.orange : Color.blue.opacity(0.6))).frame(width: 7, height: 7)
            Text(instalado ? (s?.texto ?? "") : t("Não instalado")).lineLimit(1).truncationMode(.middle)
        }.font(.caption).foregroundStyle(.secondary)
    }
}
struct Cartao<C: View>: View {
    let titulo: String; var subtitulo: String? = nil; @ViewBuilder var conteudo: C
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(titulo).font(.headline)
                if let s = subtitulo { Text(s).font(.caption).foregroundStyle(.secondary) }
            }
            conteudo
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.08)))
    }
}
// MARK: - Sistema de design (tamanhos, raios e estilos iguais em toda a app)

enum DS {
    static let raio: CGFloat = 9
    static let alturaBotao: CGFloat = 34
    static let alturaBotaoPequeno: CGFloat = 26
    static let alturaOpcao: CGFloat = 50
    static let espaco: CGFloat = 8
}

/// Botões: primário (cor do perfil/agente), secundário, perigo. Mesma altura, mesmo raio, mesmo tipo de letra.
struct EstiloBotao: ButtonStyle {
    enum Tipo { case primario(Color), secundario, perigo }
    var tipo: Tipo = .secundario
    var pequeno = false
    func makeBody(configuration: Configuration) -> some View { CorpoBotao(configuration: configuration, tipo: tipo, pequeno: pequeno) }
}
private struct CorpoBotao: View {
    let configuration: ButtonStyleConfiguration; let tipo: EstiloBotao.Tipo; let pequeno: Bool
    @Environment(\.isEnabled) private var ativo
    @State private var por = false
    var body: some View {
        let (fundo, texto, borda): (Color, Color, Color) = {
            switch tipo {
            case .primario(let c): return (c.opacity(por ? 0.88 : 1), .white, .clear)
            case .secundario: return (Color.primary.opacity(por ? 0.10 : 0.06), .primary, Color.primary.opacity(0.08))
            case .perigo: return (Color.red.opacity(por ? 0.16 : 0.10), .red, Color.red.opacity(0.25))
            }
        }()
        configuration.label
            .font(pequeno ? .caption.weight(.semibold) : .callout.weight(.semibold))
            .labelStyle(.titleAndIcon).lineLimit(1)
            .padding(.horizontal, pequeno ? 10 : 14)
            .frame(height: pequeno ? DS.alturaBotaoPequeno : DS.alturaBotao)
            .foregroundStyle(texto)
            .background(RoundedRectangle(cornerRadius: pequeno ? 7 : DS.raio).fill(fundo))
            .overlay(RoundedRectangle(cornerRadius: pequeno ? 7 : DS.raio).strokeBorder(borda))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(ativo ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: DS.raio))
            .onHover { por = $0 }
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Campos de texto com a mesma altura e raio dos botões.
struct Campo: ViewModifier {
    func body(content: Content) -> some View {
        content.textFieldStyle(.plain)
            .padding(.horizontal, 10).frame(height: DS.alturaBotao)
            .background(RoundedRectangle(cornerRadius: DS.raio).fill(Color(nsColor: .textBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: DS.raio).strokeBorder(Color.primary.opacity(0.14)))
    }
}
extension View { func campo() -> some View { modifier(Campo()) } }

/// Opção de um grupo (como um controlo segmentado grande): todas com a mesma largura e altura, com ou sem subtítulo.
struct Ficha: View {
    let titulo: String; var subtitulo: String? = nil; let marcado: Bool; var desativado = false; let acao: () -> Void
    @State private var por = false
    var body: some View {
        Button(action: acao) {
            HStack(spacing: 8) {
                Image(systemName: marcado ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(marcado ? Color.accentColor : Color.secondary.opacity(0.45))
                VStack(alignment: .leading, spacing: 1) {
                    Text(titulo).font(.callout.weight(.semibold)).lineLimit(1).truncationMode(.tail)
                    if let sub = subtitulo { Text(sub).font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail) }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: DS.alturaOpcao, maxHeight: DS.alturaOpcao)
            .background(RoundedRectangle(cornerRadius: DS.raio).fill(marcado ? Color.accentColor.opacity(0.12) : Color.primary.opacity(por ? 0.06 : 0.025)))
            .overlay(RoundedRectangle(cornerRadius: DS.raio).strokeBorder(marcado ? Color.accentColor.opacity(0.7) : Color.primary.opacity(0.10), lineWidth: marcado ? 1.5 : 1))
            .contentShape(RoundedRectangle(cornerRadius: DS.raio))
            .opacity(desativado ? 0.45 : 1)
            .onHover { por = $0 }
        }.buttonStyle(.plain).disabled(desativado)
    }
}

/// Grupo de opções: grelha com colunas iguais (passa à linha seguinte quando não cabem).
struct GrupoOpcoes<C: View>: View {
    var minimo: CGFloat = 140
    @ViewBuilder var conteudo: C
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimo), spacing: DS.espaco)], spacing: DS.espaco) { conteudo }
    }
}

/// Atalhos de modelo + campo para qualquer id.
struct EscolhaModelo: View {
    let agenteId: String
    let atual: String
    let herdado: String?   // nil = sem opção «herdar» (é o modelo do próprio perfil)
    let definir: (String) -> Void
    @State private var outro = ""
    var body: some View {
        let ag = agente(agenteId)
        if !ag.escolheModelo {
            Text("\(t("O AI Folder não escolhe o modelo do")) \(ag.nome); \(t("escolhe-o dentro do agente."))").font(.callout).foregroundStyle(.secondary)
        } else {
        VStack(alignment: .leading, spacing: 10) {
            GrupoOpcoes(minimo: 120) {
                if let h = herdado { Ficha(titulo: t("Herdar"), subtitulo: h, marcado: atual.isEmpty) { definir("") } }
                else { Ficha(titulo: t("Por omissão"), subtitulo: ag.nome, marcado: atual.isEmpty) { definir("") } }
                ForEach(ag.modelos, id: \.self) { m in Ficha(titulo: nomeModelo(m), marcado: atual == m) { definir(m) } }
            }
            HStack {
                TextField("\(t("Outro modelo")) (\(t("ex.:")) \(ag.exemploModelo))", text: $outro)
                    .campo().onSubmit { if !outro.isEmpty { definir(outro); outro = "" } }
                Button(t("Usar")) { definir(outro); outro = "" }.buttonStyle(EstiloBotao()).disabled(outro.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if !atual.isEmpty && !ag.modelos.contains(atual) {
                Label("\(t("Em uso")): \(atual)", systemImage: "cpu").font(.caption).foregroundStyle(.secondary)
            }
        }
        }
    }
}

// MARK: - Árvore de pastas

final class No: Identifiable, Hashable {
    let url: URL
    var id: String { url.path }
    private var cache: [No]??
    init(_ u: URL) { url = u }
    var filhos: [No]? {
        if let c = cache { return c }
        let l = subpastas(url).map(No.init)
        let r: [No]? = l.isEmpty ? nil : l
        cache = .some(r); return r
    }
    static func == (a: No, b: No) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum Sel: Hashable { case perfil(String), pasta(String), definicoes }

struct LinhaPasta: View {
    @EnvironmentObject var loja: Loja
    let pasta: String
    var body: some View {
        let propria = loja.temRegras(pasta)
        let ag = loja.agenteEfetivo(pasta).agente
        let e = loja.efetivo(pasta, ag)
        HStack(spacing: 8) {
            Image(systemName: propria ? "folder.fill" : "folder").foregroundStyle(propria ? Color(hex: e.perfil?.cor ?? agente(ag).cor) : .secondary)
            Text(nomeCurto(pasta)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 6)
            if propria {
                if loja.agenteProprio(pasta) != nil { IconeAgente(id: ag, tamanho: 16) }
                if let p = e.perfil, loja.regra(pasta, ag)?.perfil.isEmpty == false { Etiqueta(texto: p.nome, cor: Color(hex: p.cor)) }
                if let m = loja.regra(pasta, ag)?.modelo, !m.isEmpty { Etiqueta(texto: nomeModelo(m), cor: .secondary, suave: true) }
            }
        }
    }
}

// MARK: - Janela principal

struct Principal: View {
    @EnvironmentObject var loja: Loja
    @State private var sel: Sel?
    init(inicial: Sel? = nil) { _sel = State(initialValue: inicial) }
    @State private var versao = 0
    let relogio = Timer.publish(every: 4, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationSplitView {
            List(selection: $sel) {
                Section {
                    Label(t("Definições"), systemImage: "gearshape").tag(Sel.definicoes)
                }
                Section {
                    ForEach(agentes) { a in
                        ForEach(loja.perfis(de: a.id)) { p in
                            HStack(spacing: 10) {
                                Avatar(perfil: p, tamanho: 26)
                                VStack(alignment: .leading, spacing: 1) {
                                    HStack(spacing: 6) {
                                        Text(p.nome).font(.body.weight(.medium)).lineLimit(1)
                                        Text(a.nome).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    EstadoPerfil(perfil: p)
                                }
                            }.padding(.vertical, 3).tag(Sel.perfil(p.id))
                        }
                    }
                } header: {
                    HStack {
                        Text(t("Perfis"))
                        Spacer()
                        Menu {
                            ForEach(agentes) { a in
                                let extra = !loja.podeNovoPerfil(a.id) ? " (\(t("uma só conta")))" : loja.instalados[a.id] == true ? "" : " (\(t("não instalado")))"
                                Button("\(t("Perfil")) \(a.nome)\(extra)") { sel = .perfil(loja.novoPerfil(a.id).id) }.disabled(!loja.podeNovoPerfil(a.id))
                            }
                        } label: { Image(systemName: "plus.circle") }
                            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(t("Novo perfil"))
                    }
                }
                ForEach(loja.config.raizes, id: \.self) { raiz in
                    Section {
                        OutlineGroup([No(URL(fileURLWithPath: raiz))], children: \.filhos) { no in
                            LinhaPasta(pasta: no.id).tag(Sel.pasta(no.id))
                        }
                    } header: {
                        HStack {
                            Text(caminhoBonito(raiz))
                            Spacer()
                            if loja.config.raizes.count > 1 {
                                Button { loja.removerRaiz(raiz) } label: { Image(systemName: "minus.circle") }
                                    .buttonStyle(.borderless).help(t("Deixar de mostrar esta pasta"))
                            }
                        }
                    }
                }
                .id(versao)
            }
            .listStyle(.sidebar)
            .modifier(FundoFotos(cor: Color(nsColor: .controlBackgroundColor)))
            .navigationSplitViewColumnWidth(min: 280, ideal: 320, max: 460)
            .toolbar {
                ToolbarItem { Button { escolherRaiz() } label: { Label(t("Adicionar pasta"), systemImage: "folder.badge.plus") }.help(t("Mostrar outra pasta no navegador")) }
                ToolbarItem { Button { versao += 1; loja.atualizar() } label: { Label(t("Atualizar"), systemImage: "arrow.clockwise") }.help(t("Voltar a ler as pastas e as sessões")) }
            }
        } detail: {
            switch sel {
            case .perfil(let id)?: if let p = loja.perfil(id) { DetalhePerfil(perfil: p, sel: $sel).id(id) } else { BoasVindas() }
            case .pasta(let p)?: DetalhePasta(pasta: p, sel: $sel)
            case .definicoes?: Definicoes()
            case nil: BoasVindas()
            }
        }
        .onReceive(relogio) { _ in loja.atualizar() }
        .onAppear {
            if ecraInicial == "definicoes" || ecraInicial == "novo-agente" { sel = .definicoes }
            else if ecraInicial.hasPrefix("pasta:") { sel = .pasta(String(ecraInicial.dropFirst(6))) }
            else if ecraInicial.hasPrefix("perfil:") { sel = .perfil(String(ecraInicial.dropFirst(7))) }
        }
    }

    func escolherRaiz() {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.prompt = t("Mostrar")
        if p.runModal() == .OK, let u = p.url { loja.adicionarRaiz(u.resolvingSymlinksInPath().path) }
    }
}

struct BoasVindas: View {
    @EnvironmentObject var loja: Loja
    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
            Text("AI Folder").font(.largeTitle.weight(.semibold))
            Text(t("Escolhe uma pasta à esquerda: que agente abre, com que conta e com que modelo."))
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Text("\(t("No terminal, escreve")) `\(loja.config.atalho)` \(t("(ou o comando de um agente, como claude ou codex) e entra o agente certo."))")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
        }.padding(40).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct DetalhePasta: View {
    @EnvironmentObject var loja: Loja
    let pasta: String
    @Binding var sel: Sel?

    var body: some View {
        let mae = (pasta as NSString).deletingLastPathComponent
        let ag = loja.agenteEfetivo(pasta)
        let agMae = loja.agenteEfetivo(mae)
        let eAg = loja.efetivo(pasta, ag.agente)
        let cor = Color(hex: eAg.perfil?.cor ?? agente(ag.agente).cor)
        let filhas = Array(Set(loja.config.regras.map(\.pasta) + loja.config.agentesPasta.map(\.pasta))).filter { $0.hasPrefix(pasta + "/") }.sorted()
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    Image(systemName: "folder.fill").font(.system(size: 40)).foregroundStyle(cor)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(nomeCurto(pasta)).font(.title.weight(.semibold)).lineLimit(1)
                        Text(caminhoBonito(pasta)).font(.callout.monospaced()).foregroundStyle(.secondary).textSelection(.enabled).lineLimit(2).truncationMode(.middle)
                    }
                }
                HStack(spacing: 10) {
                    Button { loja.abrir(nil, em: pasta) } label: {
                        Label("\(t("Abrir")) \(agente(ag.agente).nome)", systemImage: "terminal.fill").padding(.horizontal, 4)
                    }.buttonStyle(EstiloBotao(tipo: .primario(cor))).disabled(loja.instalados[ag.agente] != true)
                    Button { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: pasta)]) } label: { Label(t("Mostrar no Finder"), systemImage: "folder") }
                        .buttonStyle(EstiloBotao())
                    BotaoTelemovel(pasta: pasta, agenteId: ag.agente, pequeno: false, soNovo: true)
                    Spacer()
                    Text("`\(loja.config.atalho)`").font(.callout.monospaced()).foregroundStyle(.secondary).help(t("O atalho no terminal abre este agente"))
                }

                Cartao(titulo: t("Agente"), subtitulo: "\(t("O que abre com")) «\(loja.config.atalho)» \(t("nesta pasta e nas subpastas."))") {
                    GrupoOpcoes {
                        Ficha(titulo: t("Herdar"), subtitulo: agente(agMae.agente).nome, marcado: loja.agenteProprio(pasta) == nil) { loja.definirAgente(pasta, nil) }
                        ForEach(agentes) { a in
                            Ficha(titulo: a.nome, subtitulo: loja.instalados[a.id] == true ? nil : t("não instalado"), marcado: loja.agenteProprio(pasta) == a.id) { loja.definirAgente(pasta, a.id) }
                        }
                    }
                }

                ForEach(agentes.filter { !loja.perfis(de: $0.id).isEmpty }) { a in
                    CartaoAgentePasta(pasta: pasta, agenteId: a.id, principal: a.id == ag.agente)
                }

                if !filhas.isEmpty {
                    Cartao(titulo: t("Subpastas com regra própria")) {
                        ForEach(filhas, id: \.self) { f in
                            Button { sel = .pasta(f) } label: {
                                HStack {
                                    let fa = loja.agenteEfetivo(f).agente
                                    let fp = loja.efetivo(f, fa)
                                    Image(systemName: "folder.fill").foregroundStyle(Color(hex: fp.perfil?.cor ?? agente(fa).cor))
                                    Text(f.replacingOccurrences(of: pasta + "/", with: "")).lineLimit(1).truncationMode(.middle)
                                    Spacer()
                                    IconeAgente(id: fa, tamanho: 16)
                                    if let p = fp.perfil { Etiqueta(texto: p.nome, cor: Color(hex: p.cor)) }
                                    if !fp.modelo.isEmpty { Etiqueta(texto: nomeModelo(fp.modelo), cor: .secondary, suave: true) }
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }.padding(28).frame(maxWidth: 780, alignment: .leading)
        }
        .navigationTitle(nomeCurto(pasta))
    }
}

/// «No telemóvel» / «Parar no telemóvel» para um agente numa pasta.
struct BotaoTelemovel: View {
    @EnvironmentObject var loja: Loja
    let pasta: String; let agenteId: String; let pequeno: Bool
    var soNovo = false
    var body: some View {
        if let s = loja.remota(pasta, agenteId) {
            Button { loja.pararNoTelemovel(s) } label: { Label(t("Parar no telemóvel"), systemImage: "iphone.slash") }
                .buttonStyle(EstiloBotao(tipo: .perigo, pequeno: pequeno)).help(t("Fecha a sessão que o telemóvel está a ver."))
        } else {
            let pronto = loja.remoto.tmux != nil && loja.instalados[agenteId] == true
            Button { loja.abrirNoTelemovel(agenteId, em: pasta) } label: { Label(t("No telemóvel"), systemImage: "iphone") }
                .buttonStyle(EstiloBotao(pequeno: pequeno)).disabled(!pronto)
                .help(loja.remoto.tmux == nil ? t("Falta o tmux (brew install tmux).") : t("Abre o agente numa sessão nova, em segundo plano, que o painel do telemóvel mostra."))
            if !soNovo && !agente(agenteId).continuar.isEmpty {
                Button { loja.abrirNoTelemovel(agenteId, em: pasta, continuar: true) } label: { Label(t("Continuar no telemóvel"), systemImage: "arrow.uturn.forward") }
                    .buttonStyle(EstiloBotao(pequeno: pequeno)).disabled(!pronto)
                    .help(t("Retoma a última conversa deste agente nesta pasta, com a mesma conta. Fecha-a primeiro no Mac, para não ficarem duas sessões na mesma conversa."))
            }
        }
    }
}

/// Definições → Telemóvel: o que está pronto para ver as sessões no telemóvel.
struct CartaoTelemovel: View {
    @EnvironmentObject var loja: Loja
    var body: some View {
        let r = loja.remoto
        Cartao(titulo: t("Telemóvel"), subtitulo: t("Vê e comanda no telemóvel as sessões abertas com «No telemóvel», de todas as contas. O AI Folder abre-as no tmux; um painel como o Collie mostra-as, pela tua rede privada Tailscale.")) {
            linha(t("tmux"), r.tmux.map(caminhoBonito), t("brew install tmux"))
            linha("Collie", r.collie == nil ? nil : (r.collieAtivo ? t("a correr") : t("instalado, parado (collie start)")), t("ver o guia"), ok: r.collieAtivo)
            linha("Tailscale", r.url, t("instala e liga o Tailscale"))
            HStack(spacing: DS.espaco) {
                if let u = r.url, let url = URL(string: u) {
                    Button { NSWorkspace.shared.open(url) } label: { Label(t("Abrir o painel"), systemImage: "safari") }.buttonStyle(EstiloBotao(pequeno: true))
                }
                Button { NSWorkspace.shared.open(URL(string: "https://github.com/Pedrocasss/ai-folder/blob/main/docs/remote/README.md")!) } label: { Label(t("Guia"), systemImage: "book") }
                    .buttonStyle(EstiloBotao(pequeno: true))
            }
            if !loja.remotas.isEmpty {
                Text("\(loja.remotas.count) \(loja.remotas.count == 1 ? t("sessão no telemóvel") : t("sessões no telemóvel"))").font(.caption).foregroundStyle(.secondary)
            }
        }
        .onAppear { loja.atualizarRemoto(forcar: true) }
    }
    func linha(_ nome: String, _ valor: String?, _ falta: String, ok: Bool? = nil) -> some View {
        HStack(spacing: 8) {
            Circle().fill(valor == nil ? Color.orange : (ok == false ? Color.orange : Color.green)).frame(width: 7, height: 7)
            Text(nome).font(.body.weight(.medium)).frame(width: 90, alignment: .leading)
            Text(valor ?? falta).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
        }
    }
}

struct CartaoAgentePasta: View {
    @EnvironmentObject var loja: Loja
    let pasta: String; let agenteId: String; let principal: Bool
    var body: some View {
        let a = agente(agenteId)
        let r = loja.regra(pasta, agenteId)
        let e = loja.efetivo(pasta, agenteId)
        let mae = loja.efetivo((pasta as NSString).deletingLastPathComponent, agenteId)
        let perfisA = loja.perfis(de: agenteId)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                IconeAgente(id: agenteId, tamanho: 24)
                Text(a.nome).font(.headline)
                if principal { Etiqueta(texto: t("abre com o atalho"), cor: Color(hex: a.cor), suave: true) }
                Spacer()
                if let p = e.perfil { Etiqueta(texto: p.nome, cor: Color(hex: p.cor)) }
                Etiqueta(texto: nomeModelo(e.modelo), cor: .secondary, suave: true)
            }
            Text(t("Conta")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            GrupoOpcoes {
                Ficha(titulo: t("Herdar"), subtitulo: mae.perfil?.nome, marcado: (r?.perfil ?? "").isEmpty) { loja.definirRegra(pasta, agenteId, perfil: "") }
                ForEach(perfisA) { p in
                    Ficha(titulo: p.nome, subtitulo: loja.sessoes[p.id]?.ligada == false ? t("sem sessão") : nil, marcado: r?.perfil == p.id) { loja.definirRegra(pasta, agenteId, perfil: p.id) }
                }
            }
            Text(t("Modelo")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            let herdado = (r?.perfil ?? "").isEmpty ? mae.modelo : (e.perfil?.modelo ?? "")
            EscolhaModelo(agenteId: agenteId, atual: r?.modelo ?? "", herdado: nomeModelo(herdado)) { m in loja.definirRegra(pasta, agenteId, modelo: m) }
            HStack(spacing: DS.espaco) {
                Button { loja.abrir(agenteId, em: pasta) } label: { Label("\(t("Abrir")) \(a.nome) \(t("aqui"))", systemImage: "terminal") }
                    .buttonStyle(EstiloBotao(pequeno: true)).disabled(loja.instalados[agenteId] != true)
                BotaoTelemovel(pasta: pasta, agenteId: agenteId, pequeno: true)
            }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(principal ? Color(hex: a.cor).opacity(0.6) : Color.primary.opacity(0.08), lineWidth: principal ? 1.5 : 1))
    }
}

struct DetalhePerfil: View {
    @EnvironmentObject var loja: Loja
    @State var perfil: Perfil
    @Binding var sel: Sel?
    @State private var confirmarApagar = false

    var body: some View {
        let a = agente(perfil.agente)
        let s = loja.sessoes[perfil.id]
        let instalado = loja.instalados[a.id] == true
        let pastas = loja.config.regras.filter { $0.perfil == perfil.id }.sorted { $0.pasta < $1.pasta }
        let cor = Color(hex: perfil.cor)
        let ePadrao = loja.config.padroes[a.id] == perfil.id
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 16) {
                    Avatar(perfil: perfil, tamanho: 64)
                    VStack(alignment: .leading, spacing: 6) {
                        TextField(t("Nome do perfil"), text: $perfil.nome).font(.title.weight(.semibold)).textFieldStyle(.plain).onSubmit { loja.alterarPerfil(perfil) }
                        HStack(spacing: 8) {
                            Text(a.nome).font(.callout).foregroundStyle(.secondary)
                            EstadoPerfil(perfil: perfil)
                        }
                    }
                }
                HStack(spacing: 6) {
                    ForEach(paleta, id: \.self) { h in
                        Button { perfil.cor = h; loja.alterarPerfil(perfil) } label: {
                            Circle().fill(Color(hex: h)).frame(width: 20, height: 20)
                                .overlay(Circle().strokeBorder(Color.primary.opacity(perfil.cor == h ? 0.8 : 0), lineWidth: 2))
                        }.buttonStyle(.plain)
                    }
                    Spacer()
                    Button(t("Guardar nome")) { loja.alterarPerfil(perfil) }.buttonStyle(EstiloBotao(pequeno: true))
                }

                if !instalado {
                    Cartao(titulo: "\(a.nome) \(t("não está instalado"))", subtitulo: t("Instala-o e volta aqui; o perfil fica pronto.")) {
                        Button { NSWorkspace.shared.open(URL(string: a.instalar)!) } label: { Label(t("Como instalar"), systemImage: "arrow.down.circle") }.buttonStyle(EstiloBotao())
                    }
                }

                Cartao(titulo: t("Sessão"), subtitulo: s?.ligada == true ? s?.texto : nil) {
                    HStack(spacing: 10) {
                        Button { loja.alterarPerfil(perfil); loja.login(perfil) } label: {
                            Label(s?.ligada == true ? t("Trocar de conta") : t("Iniciar sessão"), systemImage: "person.crop.circle.badge.checkmark")
                        }.buttonStyle(EstiloBotao(tipo: .primario(cor))).disabled(!instalado)
                        Button { NSWorkspace.shared.open(URL(fileURLWithPath: perfil.pastaConfig)) } label: { Label(t("Pasta de configuração"), systemImage: "gearshape") }
                            .buttonStyle(EstiloBotao()).disabled(perfil.pastaConfig.isEmpty || !FileManager.default.fileExists(atPath: perfil.pastaConfig))
                    }
                    if a.umaConta {
                        Text("\(a.nome) \(t("ainda não deixa separar contas por pasta: fica com uma só conta (a de sempre)."))").font(.caption).foregroundStyle(.secondary)
                    }
                    Text(t("Abrir o link de login em")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    GrupoOpcoes(minimo: 120) {
                        ForEach(navegadores, id: \.id) { n in
                            Ficha(titulo: t(n.nome), marcado: perfil.navegador == n.id) { perfil.navegador = n.id; loja.alterarPerfil(perfil) }
                        }
                    }
                    Text(t("Um navegador diferente por perfil evita entrar com a conta errada. «Copiar o link» não abre nada: colas onde quiseres."))
                        .font(.caption).foregroundStyle(.secondary)
                }

                Cartao(titulo: t("Modelo do perfil"), subtitulo: t("Usado em todas as pastas deste perfil, a não ser que a pasta escolha outro.")) {
                    EscolhaModelo(agenteId: a.id, atual: perfil.modelo, herdado: nil) { m in perfil.modelo = m; loja.alterarPerfil(perfil) }
                }

                Cartao(titulo: t("Pastas com este perfil")) {
                    if ePadrao {
                        Label("\(t("É o perfil por omissão do")) \(a.nome).", systemImage: "star.fill").font(.callout).foregroundStyle(.secondary)
                    } else {
                        Button("\(t("Tornar perfil por omissão do")) \(a.nome)") { loja.config.padroes[a.id] = perfil.id; loja.gravar() }.buttonStyle(EstiloBotao(pequeno: true))
                    }
                    if pastas.isEmpty && !ePadrao { Text(t("Nenhuma pasta escolhida. Escolhe uma pasta à esquerda e marca este perfil.")).foregroundStyle(.secondary) }
                    ForEach(pastas, id: \.pasta) { p in
                        Button { sel = .pasta(p.pasta) } label: {
                            HStack {
                                Image(systemName: "folder.fill").foregroundStyle(cor)
                                VStack(alignment: .leading) {
                                    Text(nomeCurto(p.pasta)).font(.body.weight(.medium))
                                    Text(caminhoBonito(p.pasta)).font(.caption.monospaced()).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if !p.modelo.isEmpty { Etiqueta(texto: nomeModelo(p.modelo), cor: .secondary, suave: true) }
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }

                HStack {
                    Spacer()
                    Button(role: .destructive) { confirmarApagar = true } label: { Label(t("Apagar perfil"), systemImage: "trash") }.buttonStyle(EstiloBotao(tipo: .perigo))
                }
                .confirmationDialog("\(t("Apagar o perfil")) «\(perfil.nome)»?", isPresented: $confirmarApagar) {
                    Button(t("Apagar"), role: .destructive) { loja.apagarPerfil(perfil.id); sel = nil }
                } message: { Text(t("As pastas deste perfil passam a herdar. A pasta de configuração e a sessão não são apagadas.")) }
            }.padding(28).frame(maxWidth: 780, alignment: .leading)
        }
        .navigationTitle(perfil.nome)
    }
}

struct Definicoes: View {
    @EnvironmentObject var loja: Loja
    @State private var atalho = ""
    @State private var editar: Agente?
    @State private var apagar: Agente?
    var body: some View {
        let conflito = atalhoValido(atalho) ? atalhoEmConflito(atalho) : nil
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(t("Definições")).font(.largeTitle.weight(.semibold))
                Cartao(titulo: t("Atalho no terminal"), subtitulo: t("Um comando curto que abre o agente definido para a pasta onde estás.")) {
                    HStack {
                        TextField("ai", text: $atalho).font(.body.monospaced()).campo().frame(maxWidth: 220)
                            .onAppear { atalho = loja.config.atalho }
                        Button(t("Guardar")) {
                            let antigo = loja.config.atalho
                            loja.config.atalho = atalho; loja.gravar(atalhoAntigo: antigo)
                        }.buttonStyle(EstiloBotao(tipo: .primario(.accentColor))).disabled(!atalhoValido(atalho) || atalho == loja.config.atalho)
                    }
                    if !atalho.isEmpty && !atalhoValido(atalho) {
                        Label(t("Só letras minúsculas, números e hífen (até 20), e não pode ser o nome de um agente."), systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                    } else if let c = conflito {
                        Label("\(t("Já existe um comando com este nome")) (\(caminhoBonito(c))). \(t("O AI Folder passa à frente dele."))", systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                    }
                    Text("\(t("Exemplo:")) cd ~/\(t("projeto")) && \(loja.config.atalho)").font(.caption.monospaced()).foregroundStyle(.secondary)
                }
                Cartao(titulo: t("Agente por omissão"), subtitulo: t("O que o atalho abre nas pastas sem agente definido.")) {
                    GrupoOpcoes {
                        ForEach(agentes) { a in
                            Ficha(titulo: a.nome, subtitulo: loja.instalados[a.id] == true ? nil : t("não instalado"), marcado: loja.config.agentePadrao == a.id) {
                                loja.config.agentePadrao = a.id; loja.gravar()
                            }
                        }
                    }
                }
                CartaoTelemovel()
                Cartao(titulo: t("Agentes"), subtitulo: t("Cada agente usa os seus próprios modelos e contas. Qualquer agente de terminal pode entrar aqui.")) {
                    ForEach(agentes) { a in
                        HStack(spacing: 10) {
                            IconeAgente(id: a.id, tamanho: 24)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(a.nome).font(.body.weight(.medium)).lineLimit(1)
                                Text(binario(a.id).map(caminhoBonito) ?? "\(a.id) · \(t("não instalado"))").font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            }
                            Spacer(minLength: 6)
                            if loja.instalados[a.id] != true, let u = URL(string: a.instalar), u.scheme?.hasPrefix("http") == true {
                                Button(t("Como instalar")) { NSWorkspace.shared.open(u) }.buttonStyle(EstiloBotao(pequeno: true))
                            } else if let p = loja.padrao(a.id) {
                                Etiqueta(texto: p.nome, cor: Color(hex: p.cor))
                            }
                            if a.proprio {
                                Button { editar = a } label: { Image(systemName: "pencil") }.buttonStyle(EstiloBotao(pequeno: true)).help(t("Editar agente"))
                                Button { apagar = a } label: { Image(systemName: "trash") }.buttonStyle(EstiloBotao(tipo: .perigo, pequeno: true)).help(t("Apagar agente"))
                            }
                        }
                    }
                    Button { editar = novoAgente() } label: { Label(t("Adicionar agente"), systemImage: "plus") }.buttonStyle(EstiloBotao())
                }
                .sheet(item: $editar) { a in FormAgente(agente: a, antigo: a.nome.isEmpty ? nil : a.id).environmentObject(loja) }
                .confirmationDialog("\(t("Apagar o agente")) «\(apagar?.nome ?? "")»?", isPresented: Binding(get: { apagar != nil }, set: { if !$0 { apagar = nil } })) {
                    Button(t("Apagar"), role: .destructive) { if let a = apagar { loja.apagarAgente(a.id) }; apagar = nil }
                } message: { Text(t("Os perfis e as regras de pasta deste agente saem. As pastas de configuração e o programa não são apagados.")) }
            }.padding(28).frame(maxWidth: 780, alignment: .leading)
        }
        .navigationTitle(t("Definições"))
        .onAppear { if ecraInicial == "novo-agente" && editar == nil { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { editar = novoAgente() } } }
    }
}

func novoAgente() -> Agente {
    Agente(id: "", nome: "", simbolo: "terminal.fill", cor: paleta[(agentesProprios.count + 3) % paleta.count], variavelConta: "", pastaPrincipal: "", partilhar: [],
           modoModelo: "", chaveModelo: "", valorModelo: "%s", modelos: [], exemploModelo: "", login: "", notaLogin: "", instalar: "", proprio: true)
}

/// Formulário de um agente próprio: o que o lançador precisa para o abrir com a conta e o modelo certos.
struct FormAgente: View {
    @EnvironmentObject var loja: Loja
    @Environment(\.dismiss) var fechar
    @State var agente: Agente
    let antigo: String?
    @State private var pasta = ""
    @State private var modelos = ""
    @State private var continuar = ""
    @State private var erro: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(antigo == nil ? t("Adicionar agente") : t("Editar agente")).font(.title2.weight(.semibold))
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    linha(t("Nome"), "My Agent", $agente.nome)
                    linha(t("Comando"), "my-agent", $agente.id, mono: true, ajuda: t("O comando que se escreve no terminal. O AI Folder põe um lançador com este nome à frente no PATH."))
                    Text(t("Conta")).font(.headline)
                    linha(t("Variável da pasta da conta (opcional)"), "MY_AGENT_HOME", $agente.variavelConta, mono: true,
                          ajuda: t("A variável que o agente lê para saber onde está a configuração. Sem ela, fica com uma só conta."))
                    linha(t("Pasta de configuração de sempre"), "~/.my-agent", $pasta, mono: true)
                    Text(t("Modelo")).font(.headline)
                    GrupoOpcoes(minimo: 150) {
                        Ficha(titulo: t("Não escolher"), marcado: agente.modoModelo.isEmpty) { agente.modoModelo = "" }
                        Ficha(titulo: t("Por variável"), subtitulo: "MODEL=…", marcado: agente.modoModelo == "env") { agente.modoModelo = "env" }
                        Ficha(titulo: t("Por opção"), subtitulo: "--model …", marcado: agente.modoModelo == "flag") { agente.modoModelo = "flag" }
                    }
                    if !agente.modoModelo.isEmpty {
                        linha(agente.modoModelo == "env" ? t("Nome da variável") : t("Opção"), agente.modoModelo == "env" ? "MY_AGENT_MODEL" : "--model", $agente.chaveModelo, mono: true)
                        linha(t("Modelos sugeridos (separados por vírgulas)"), "model-a, model-b", $modelos, mono: true)
                    }
                    Text(t("Instalação e sessão")).font(.headline)
                    linha(t("Página de instalação (opcional)"), "https://…", $agente.instalar, mono: true)
                    linha(t("Argumentos de login (opcional)"), "auth login", $agente.login, mono: true, ajuda: t("O que vem depois do comando para iniciar sessão. Vazio: o agente abre e a sessão inicia-se lá dentro."))
                    linha(t("Argumentos para continuar a última conversa (opcional)"), "--continue", $continuar, mono: true, ajuda: t("Com isto, aparece «Continuar no telemóvel» para este agente."))
                }.padding(.leading, 2).padding(.trailing, 18)
            }
            if let e = erro { Label(e, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Spacer()
                Button(t("Cancelar")) { fechar() }.buttonStyle(EstiloBotao()).keyboardShortcut(.cancelAction)
                Button(t("Guardar")) { guardar() }.buttonStyle(EstiloBotao(tipo: .primario(.accentColor))).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 520, height: 640)
        .onAppear {
            pasta = agente.pastaPrincipal.isEmpty ? "" : caminhoBonito(agente.pastaPrincipal)
            modelos = agente.modelos.joined(separator: ", ")
            continuar = agente.continuar.joined(separator: " ")
        }
    }

    func linha(_ titulo: String, _ exemplo: String, _ valor: Binding<String>, mono: Bool = false, ajuda: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(titulo).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            TextField(exemplo, text: valor).font(mono ? .body.monospaced() : .body).campo()
            if let a = ajuda { Text(a).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
    }

    func guardar() {
        var a = agente
        let limpar = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "|", with: "") }
        a.id = limpar(a.id).lowercased(); a.nome = limpar(a.nome); a.variavelConta = limpar(a.variavelConta)
        a.chaveModelo = a.modoModelo.isEmpty ? "" : limpar(a.chaveModelo); a.valorModelo = "%s"
        a.login = limpar(a.login); a.instalar = limpar(a.instalar)
        let p = limpar(pasta)
        a.pastaPrincipal = p.isEmpty ? "" : (p.hasPrefix("~") ? home + p.dropFirst() : p)
        a.modelos = a.modoModelo.isEmpty ? [] : modelos.split(separator: ",").map { limpar(String($0)) }.filter { !$0.isEmpty }
        a.exemploModelo = a.modelos.first ?? "model-id"
        a.continuar = continuar.split(separator: " ").map { limpar(String($0)) }.filter { !$0.isEmpty }
        if let e = loja.guardarAgente(a, antigo: antigo) { erro = e } else { fechar() }
    }
}

// MARK: - Painel da barra de menu

struct PainelMenu: View {
    @EnvironmentObject var loja: Loja
    @Environment(\.openWindow) var abrirJanela
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 30, height: 30)
                Text("AI Folder").font(.headline)
                Spacer()
                Text("`\(loja.config.atalho)`").font(.caption.monospaced()).foregroundStyle(.secondary)
            }
            VStack(spacing: 8) {
                ForEach(loja.perfis) { p in
                    HStack(spacing: 10) {
                        Avatar(perfil: p, tamanho: 28)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(p.nome) · \(agente(p.agente).nome)").font(.callout.weight(.medium)).lineLimit(1)
                            EstadoPerfil(perfil: p)
                        }
                        Spacer()
                        if loja.instalados[p.agente] == true && loja.sessoes[p.id]?.ligada == false { Button(t("Entrar")) { loja.login(p) }.buttonStyle(EstiloBotao(tipo: .primario(Color(hex: p.cor)), pequeno: true)) }
                    }
                }
            }
            let pastas = Array(Set(loja.config.regras.map(\.pasta) + loja.config.agentesPasta.map(\.pasta))).sorted()
            if !pastas.isEmpty {
                Divider()
                Text(t("Pastas")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(pastas, id: \.self) { pasta in
                    let ag = loja.agenteEfetivo(pasta).agente
                    let e = loja.efetivo(pasta, ag)
                    Button { loja.abrir(nil, em: pasta) } label: {
                        HStack {
                            IconeAgente(id: ag, tamanho: 18)
                            Text(nomeCurto(pasta)).lineLimit(1)
                            Spacer()
                            if let p = e.perfil { Etiqueta(texto: p.nome, cor: Color(hex: p.cor)) }
                            Image(systemName: "terminal").foregroundStyle(.secondary)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).help("\(t("Abrir")) \(agente(ag).nome) \(t("em")) \(caminhoBonito(pasta))")
                }
            }
            if !loja.remotas.isEmpty {
                Divider()
                HStack {
                    Text(t("No telemóvel")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    if loja.remoto.url != nil { Circle().fill(loja.remoto.collieAtivo ? Color.green : Color.orange).frame(width: 7, height: 7) }
                }
                ForEach(loja.remotas) { s in
                    HStack {
                        IconeAgente(id: s.agente, tamanho: 18)
                        Text(nomeCurto(s.pasta)).lineLimit(1)
                        Spacer()
                        Button { loja.pararNoTelemovel(s) } label: { Image(systemName: "xmark") }.buttonStyle(EstiloBotao(pequeno: true)).help(t("Parar no telemóvel"))
                    }
                }
            }
            Divider()
            HStack {
                Button { abrirJanela(id: "principal"); NSApp.activate(ignoringOtherApps: true) } label: { Label(t("Abrir AI Folder"), systemImage: "macwindow") }.buttonStyle(EstiloBotao(pequeno: true))
                Spacer()
                Button(t("Sair")) { NSApp.terminate(nil) }.buttonStyle(EstiloBotao(pequeno: true))
            }
        }
        .padding(14).frame(width: 360)
        .onAppear { loja.atualizar(); loja.atualizarRemoto(forcar: true) }
    }
}

// MARK: - Imagens do README (AI_FOLDER_FOTOS=<pasta>, com AI_FOLDER_HOME a apontar para dados de demonstração)

let modoFotos = ProcessInfo.processInfo.environment["AI_FOLDER_FOTOS"] != nil
/// Nas imagens, os fundos translúcidos (que não se desenham fora do ecrã) passam a cor sólida.
struct FundoFotos: ViewModifier {
    let cor: Color
    func body(content: Content) -> some View {
        if modoFotos { content.scrollContentBackground(.hidden).background(cor) } else { content }
    }
}
/// Desenha os ecrãs fora do ecrã (numa janela longe da área visível) e grava PNG; não captura o ecrã de ninguém.
func gerarFotos(_ pasta: String) {
    NSApp.windows.forEach { $0.orderOut(nil) }
    try? FileManager.default.createDirectory(atPath: pasta, withIntermediateDirectories: true)
    let loja = Loja()
    loja.remoto = EstadoRemoto(tmux: "/opt/homebrew/bin/tmux", collie: home + "/.local/bin/collie", collieAtivo: true, url: "https://mac.example.ts.net")
    loja.remotas = [SessaoRemota(id: "ai-api-claude", pasta: loja.config.agentesPasta.map(\.pasta).sorted().first ?? home, agente: "claude")]
    let escuro = ProcessInfo.processInfo.environment["AI_FOLDER_CLARO"] == nil
    let fundo = Color(nsColor: .windowBackgroundColor)
    let primeiraPasta = loja.config.agentesPasta.map(\.pasta).sorted().first ?? loja.config.raizes.first ?? home
    let fotos: [(String, CGSize, AnyView)] = [
        // só o painel da direita: a barra lateral é translúcida e o macOS não a desenha fora do ecrã
        ("pasta", CGSize(width: 820, height: 672), AnyView(DetalhePasta(pasta: primeiraPasta, sel: .constant(nil)).environmentObject(loja).background(fundo))),
        ("definicoes", CGSize(width: 820, height: 1035), AnyView(Definicoes().environmentObject(loja).background(fundo))),
        ("agente", CGSize(width: 520, height: 640), AnyView(FormAgente(agente: novoAgente(), antigo: nil).environmentObject(loja).background(fundo))),
        ("menu", CGSize(width: 360, height: 500), AnyView(PainelMenu().environmentObject(loja).background(fundo).fixedSize(horizontal: false, vertical: true))),
    ]
    var janelas: [NSWindow] = []
    for (_, tamanho, vista) in fotos {
        let w = NSWindow(contentRect: NSRect(x: -30000, y: -30000, width: tamanho.width, height: tamanho.height), styleMask: [.borderless], backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: escuro ? .darkAqua : .aqua)
        w.contentView = NSHostingView(rootView: vista.frame(width: tamanho.width, height: tamanho.height, alignment: .top).background(fundo))
        w.orderFrontRegardless()
        janelas.append(w)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
        for (i, (nome, _, _)) in fotos.enumerated() {
            guard let v = janelas[i].contentView else { continue }
            v.layoutSubtreeIfNeeded()
            guard let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { continue }
            v.cacheDisplay(in: v.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: pasta + "/" + nome + ".png"))
        }
        NSApp.terminate(nil)
    }
}

// MARK: - App

final class Delegado: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ n: Notification) {
        if let pasta = ProcessInfo.processInfo.environment["AI_FOLDER_FOTOS"] { gerarFotos(pasta); return }
        // só em testes (AI_FOLDER_HOME): abre/fecha uma sessão «No telemóvel» e sai, para testar sem cliques
        if homeTeste != nil, let pasta = ProcessInfo.processInfo.environment["AI_FOLDER_TESTE_TELEMOVEL"] {
            NSApp.windows.forEach { $0.orderOut(nil) }
            let loja = Loja()
            loja.abrirNoTelemovel(ProcessInfo.processInfo.environment["AI_FOLDER_TESTE_AGENTE"], em: pasta,
                                  continuar: ProcessInfo.processInfo.environment["AI_FOLDER_TESTE_CONTINUAR"] != nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                print("remotas:", loja.remotas.map { "\($0.id)|\($0.pasta)|\($0.agente)" })
                if ProcessInfo.processInfo.environment["AI_FOLDER_TESTE_PARAR"] != nil { for s in loja.remotas { loja.pararNoTelemovel(s) } }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { print("depois:", loja.remotas.count); NSApp.terminate(nil) }
            }
            return
        }
        if homeTeste == nil, SMAppService.mainApp.status != .enabled { try? SMAppService.mainApp.register() }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { false }
}

@main
struct AIFolderApp: App {
    @NSApplicationDelegateAdaptor(Delegado.self) var delegado
    @StateObject private var loja = Loja()

    var body: some Scene {
        Window("AI Folder", id: "principal") {
            Principal().environmentObject(loja).frame(minWidth: 940, minHeight: 620)
        }
        .defaultSize(width: 1160, height: 760)

        MenuBarExtra {
            PainelMenu().environmentObject(loja)
        } label: {
            Image(systemName: "folder.badge.gearshape")
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Traduções (português → inglês)

let traducoes: [String: String] = [
    "Principal": "Main", "Conta": "Account", "Sessão iniciada": "Signed in", "Sem sessão iniciada": "Not signed in", "sem sessão": "not signed in",
    "Pasta pessoal": "Home folder", "Por omissão": "Default", "Copiar o link": "Copy link", "Não instalado": "Not installed", "não instalado": "not installed",
    "Herdar": "Inherit", "Outro modelo": "Other model", "ex.:": "e.g.", "Usar": "Use", "Em uso": "In use", "Definições": "Settings", "Perfis": "Profiles",
    "Perfil": "Profile", "Novo perfil": "New profile", "Deixar de mostrar esta pasta": "Stop showing this folder", "Adicionar pasta": "Add folder",
    "Mostrar outra pasta no navegador": "Show another folder in the browser", "Atualizar": "Refresh", "Voltar a ler as pastas e as sessões": "Reload folders and sessions",
    "Mostrar": "Show", "Escolhe uma pasta à esquerda: que agente abre, com que conta e com que modelo.": "Pick a folder on the left: which agent opens, with which account and which model.",
    "No terminal, escreve": "In the terminal, type", "(ou claude, codex, gemini) e entra o agente certo.": "(or claude, codex, gemini) and the right agent starts.",
    "Abrir": "Open", "Mostrar no Finder": "Show in Finder", "O atalho no terminal abre este agente": "The terminal shortcut opens this agent", "Agente": "Agent",
    "O que abre com": "What opens with", "nesta pasta e nas subpastas.": "in this folder and its subfolders.", "Subpastas com regra própria": "Subfolders with their own rule",
    "abre com o atalho": "opens with the shortcut", "Modelo": "Model", "aqui": "here", "Nome do perfil": "Profile name", "Guardar nome": "Save name",
    "não está instalado": "is not installed", "Instala-o e volta aqui; o perfil fica pronto.": "Install it and come back; the profile is ready.", "Como instalar": "How to install",
    "Sessão": "Session", "Trocar de conta": "Switch account", "Iniciar sessão": "Sign in", "Pasta de configuração": "Config folder", "Abrir o link de login em": "Open the login link in",
    "Um navegador diferente por perfil evita entrar com a conta errada. «Copiar o link» não abre nada: colas onde quiseres.": "A different browser per profile avoids signing in with the wrong account. “Copy link” opens nothing: paste it wherever you want.",
    "Modelo do perfil": "Profile model", "Usado em todas as pastas deste perfil, a não ser que a pasta escolha outro.": "Used in every folder of this profile unless the folder picks another.",
    "Pastas com este perfil": "Folders using this profile", "É o perfil por omissão do": "This is the default profile for", "Tornar perfil por omissão do": "Make default profile for",
    "Nenhuma pasta escolhida. Escolhe uma pasta à esquerda e marca este perfil.": "No folders yet. Pick a folder on the left and choose this profile.",
    "Apagar perfil": "Delete profile", "Apagar o perfil": "Delete profile", "Apagar": "Delete",
    "As pastas deste perfil passam a herdar. A pasta de configuração e a sessão não são apagadas.": "Folders of this profile will inherit instead. The config folder and session are kept.",
    "Atalho no terminal": "Terminal shortcut", "Um comando curto que abre o agente definido para a pasta onde estás.": "A short command that opens the agent set for the folder you are in.",
    "Guardar": "Save", "Só letras minúsculas, números e hífen (até 20), e não pode ser o nome de um agente.": "Lowercase letters, digits and hyphens only (up to 20), and not an agent's name.",
    "Já existe um comando com este nome": "A command with this name already exists", "O AI Folder passa à frente dele.": "AI Folder takes precedence over it.",
    "Exemplo:": "Example:", "projeto": "project",
    "No telemóvel": "On phone", "Parar no telemóvel": "Stop on phone", "Fecha a sessão que o telemóvel está a ver.": "Closes the session the phone is viewing.",
    "Falta o tmux (brew install tmux).": "tmux is missing (brew install tmux).",
    "Telemóvel": "Phone", "Vê e comanda no telemóvel as sessões abertas com «No telemóvel», de todas as contas. O AI Folder abre-as no tmux; um painel como o Collie mostra-as, pela tua rede privada Tailscale.": "See and drive on your phone the sessions opened with “On phone”, from every account. AI Folder opens them in tmux; a dashboard such as Collie shows them over your private Tailscale network.",
    "a correr": "running", "instalado, parado (collie start)": "installed, stopped (collie start)", "ver o guia": "see the guide",
    "instala e liga o Tailscale": "install and connect Tailscale", "Abrir o painel": "Open dashboard", "Guia": "Guide", "sessões no telemóvel": "sessions on phone", "sessão no telemóvel": "session on phone", "Continuar no telemóvel": "Continue on phone",
    "Abre o agente numa sessão nova, em segundo plano, que o painel do telemóvel mostra.": "Opens the agent in a new background session that the phone dashboard shows.",
    "Retoma a última conversa deste agente nesta pasta, com a mesma conta. Fecha-a primeiro no Mac, para não ficarem duas sessões na mesma conversa.": "Resumes this agent's last conversation in this folder, with the same account. Close it on the Mac first, so two sessions don't write to the same conversation.",
    "Argumentos para continuar a última conversa (opcional)": "Arguments to continue the last conversation (optional)", "Com isto, aparece «Continuar no telemóvel» para este agente.": "With this, “Continue on phone” shows up for this agent.", "Agente por omissão": "Default agent", "O que o atalho abre nas pastas sem agente definido.": "What the shortcut opens in folders without an agent.",
    "Agentes": "Agents", "Cada agente usa os seus próprios modelos e contas.": "Each agent uses its own models and accounts.", "Pastas": "Folders", "Entrar": "Sign in",
    "em": "in", "Abrir AI Folder": "Open AI Folder", "Sair": "Quit",
    "No Gemini CLI, a sessão inicia-se ao abrir; para trocar de conta usa /auth.": "In Gemini CLI you sign in when it opens; use /auth to switch accounts.",
    "No Muse Code, a sessão inicia-se ao abrir; para trocar de conta usa /login.": "In Muse Code you sign in when it opens; use /login to switch accounts.",
    "A sessão inicia-se ao abrir o": "You sign in when you open", "Sessão gerida pelo agente": "Session managed by the agent", "uma só conta": "single account",
    "(ou o comando de um agente, como claude ou codex) e entra o agente certo.": "(or an agent's command, like claude or codex) and the right agent starts.",
    "O AI Folder não escolhe o modelo do": "AI Folder does not pick the model for", "escolhe-o dentro do agente.": "pick it inside the agent.",
    "ainda não deixa separar contas por pasta: fica com uma só conta (a de sempre).": "can't keep separate accounts per folder yet: it uses a single account (your usual one).",
    "Cada agente usa os seus próprios modelos e contas. Qualquer agente de terminal pode entrar aqui.": "Each agent uses its own models and accounts. Any terminal agent can be added here.",
    "Editar agente": "Edit agent", "Apagar agente": "Delete agent", "Adicionar agente": "Add agent", "Apagar o agente": "Delete agent",
    "Os perfis e as regras de pasta deste agente saem. As pastas de configuração e o programa não são apagados.": "This agent's profiles and folder rules are removed. Config folders and the program itself are kept.",
    "Nome": "Name", "Comando": "Command", "O comando que se escreve no terminal. O AI Folder põe um lançador com este nome à frente no PATH.": "The command you type in the terminal. AI Folder puts a launcher with this name first in your PATH.",
    "Variável da pasta da conta (opcional)": "Account folder variable (optional)",
    "A variável que o agente lê para saber onde está a configuração. Sem ela, fica com uma só conta.": "The variable the agent reads to find its config folder. Without it, the agent keeps a single account.",
    "Pasta de configuração de sempre": "Usual config folder", "Não escolher": "Don't pick", "Por variável": "Via variable", "Por opção": "Via option",
    "Nome da variável": "Variable name", "Opção": "Option", "Modelos sugeridos (separados por vírgulas)": "Suggested models (comma-separated)",
    "Instalação e sessão": "Install and sign-in", "Página de instalação (opcional)": "Install page (optional)", "Argumentos de login (opcional)": "Login arguments (optional)",
    "O que vem depois do comando para iniciar sessão. Vazio: o agente abre e a sessão inicia-se lá dentro.": "What follows the command to sign in. Empty: the agent opens and you sign in inside it.",
    "Cancelar": "Cancel",
    "O comando tem de ser em minúsculas (letras, números, . _ -) e não pode ser um comando do sistema.": "The command must be lowercase (letters, digits, . _ -) and can't be a system command.",
    "Já existe um agente com este comando.": "An agent with this command already exists.", "É o nome do atalho; escolhe outro.": "That's your shortcut's name; pick another.",
    "Falta o nome.": "The name is missing.", "A variável da conta só pode ter letras, números e _.": "The account variable may only have letters, digits and _.",
    "Com uma variável de conta, indica também a pasta de configuração de sempre.": "With an account variable, also give the usual config folder.",
    "A variável do modelo só pode ter letras, números e _.": "The model variable may only have letters, digits and _.",
    "A opção do modelo começa por - (ex.: --model).": "The model option starts with - (e.g. --model).",
]
