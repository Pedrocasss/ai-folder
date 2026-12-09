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

let home = NSHomeDirectory()
let base = home + "/.ai-folder"

struct Agente: Identifiable {
    let id: String            // nome do comando
    let nome: String
    let simbolo: String
    let cor: String
    let pastaPrincipal: String       // a configuração «de sempre» desse agente (perfil principal)
    let partilhar: [String]          // o que se liga da principal para os perfis novos (relativo à pasta do perfil)
    let modelos: [String]            // atalhos; qualquer outro id escreve-se à mão
    let exemploModelo: String
    let login: String                // comando de login (depois do binário)
    let instalar: String             // onde se instala
}

let agentes: [Agente] = [
    .init(id: "claude", nome: "Claude Code", simbolo: "asterisk", cor: "#D97757", pastaPrincipal: home + "/.claude",
          partilhar: ["CLAUDE.md", "settings.json", "skills", "plugins", "agents", "commands", "output-styles"],
          modelos: ["opus", "sonnet", "haiku"], exemploModelo: "claude-opus-4-1", login: "auth logout >/dev/null 2>&1; %@ auth login",
          instalar: "https://docs.claude.com/en/docs/claude-code"),
    .init(id: "codex", nome: "Codex", simbolo: "chevron.left.forwardslash.chevron.right", cor: "#10A37F", pastaPrincipal: home + "/.codex",
          partilhar: ["config.toml", "AGENTS.md", "prompts"], modelos: [], exemploModelo: "gpt-5.5", login: "logout >/dev/null 2>&1; %@ login",
          instalar: "https://developers.openai.com/codex/cli"),
    .init(id: "gemini", nome: "Gemini CLI", simbolo: "sparkle", cor: "#4285F4", pastaPrincipal: home,
          partilhar: [".gemini/settings.json", ".gemini/GEMINI.md", ".gemini/extensions"], modelos: [], exemploModelo: "gemini-2.5-pro", login: "",
          instalar: "https://geminicli.com"),
]
func agente(_ id: String) -> Agente { agentes.first { $0.id == id } ?? agentes[0] }

/// Onde está o binário verdadeiro (fora de ~/.ai-folder/bin), ou nil se não está instalado.
func binario(_ id: String) -> String? {
    let caminhos = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        + [home + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", home + "/.npm-global/bin", home + "/.bun/bin"]
    for d in caminhos where d != base + "/bin" {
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
}
struct Sessao { var ligada: Bool; var texto: String }

let configPath = base + "/config.json"
let ignorar: Set<String> = ["node_modules", "dist", "build", ".git", "venv", ".venv", "__pycache__", "Pods", "DerivedData", "target", "vendor", ".next"]
let paleta = ["#5B5BD6", "#1A9B6B", "#E5484D", "#F76B15", "#0090FF", "#D6409F", "#8E4EC6", "#12A594"]
let navegadores: [(id: String, nome: String)] = [("copiar", "Copiar o link"), ("Google Chrome", "Chrome"), ("Safari", "Safari"), ("Firefox", "Firefox")]

func padraoConfig() -> Config {
    let fm = FileManager.default
    let raizes = ["/Developer", "/Projects", "/Desktop"].map { home + $0 }.filter { fm.fileExists(atPath: $0) }
    var perfis: [Perfil] = []; var padroes: [String: String] = [:]
    for (i, a) in agentes.enumerated() where a.id == "claude" || binario(a.id) != nil {
        perfis.append(Perfil(id: "principal-\(a.id)", nome: t("Principal"), cor: paleta[i % paleta.count], agente: a.id, pastaConfig: a.pastaPrincipal, modelo: "", navegador: "copiar"))
        padroes[a.id] = "principal-\(a.id)"
    }
    return Config(perfis: perfis, regras: [], agentesPasta: [], raizes: raizes.isEmpty ? [home] : [raizes[0]], padroes: padroes, agentePadrao: "claude", atalho: "ai")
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
    if let a = atalhoAntigo, a != c.atalho, atalhoValido(a), fm.fileExists(atPath: base + "/bin/" + a) { try? fm.removeItem(atPath: base + "/bin/" + a) }
    if atalhoValido(c.atalho) {
        let f = base + "/bin/" + c.atalho
        try? "#!/bin/sh\n# Atalho do AI Folder: abre o agente definido para a pasta atual.\nexec \"$HOME/.ai-folder/bin/ai-folder-run\" --agente \"$@\"\n".write(toFile: f, atomically: true, encoding: .utf8)
        chmod(f, 0o755)
    }
}
let reservados: Set<String> = ["claude", "codex", "gemini", "ai-folder-run", "open-login", "ls", "cd", "cp", "mv", "rm", "git", "sh", "zsh", "bash", "open", "sudo"]
func atalhoValido(_ a: String) -> Bool { a.range(of: "^[a-z][a-z0-9-]{0,19}$", options: .regularExpression) != nil && !reservados.contains(a) }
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
    default: break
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

// MARK: - Estado

final class Loja: ObservableObject {
    @Published var config = lerConfig()
    @Published var sessoes: [String: Sessao] = [:]
    @Published var instalados: [String: Bool] = [:]

    init() { gravarConfig(config); atualizar() }

    var perfis: [Perfil] { config.perfis }
    func perfis(de a: String) -> [Perfil] { config.perfis.filter { $0.agente == a } }
    func perfil(_ id: String) -> Perfil? { config.perfis.first { $0.id == id } }
    func padrao(_ a: String) -> Perfil? { config.padroes[a].flatMap { perfil($0) } ?? perfis(de: a).first }

    func atualizar() {
        var s: [String: Sessao] = [:]
        for p in config.perfis { s[p.id] = lerSessao(p) }
        sessoes = s
        instalados = Dictionary(uniqueKeysWithValues: agentes.map { ($0.id, binario($0.id) != nil) })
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

    func novoPerfil(_ a: String) -> Perfil {
        let ag = agente(a)
        let id = String(UUID().uuidString.prefix(8)).lowercased()
        let dir = base + "/perfis/" + id
        let fm = FileManager.default
        try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for f in ag.partilhar where fm.fileExists(atPath: ag.pastaPrincipal + "/" + f) {   // regras, definições e extensões iguais às do perfil principal
            let destino = dir + "/" + f
            try? fm.createDirectory(atPath: (destino as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            try? fm.createSymbolicLink(atPath: destino, withDestinationPath: ag.pastaPrincipal + "/" + f)
        }
        let n = config.perfis.count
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
        switch ag.id {
        case "claude": env += p.pastaConfig == ag.pastaPrincipal ? "unset CLAUDE_CONFIG_DIR; " : "export CLAUDE_CONFIG_DIR=\(aspas(p.pastaConfig)); "
        case "codex": env += p.pastaConfig == ag.pastaPrincipal ? "unset CODEX_HOME; " : "export CODEX_HOME=\(aspas(p.pastaConfig)); "
        default: env += p.pastaConfig == ag.pastaPrincipal ? "unset GEMINI_CLI_HOME; " : "export GEMINI_CLI_HOME=\(aspas(p.pastaConfig)); "
        }
        let titulo = "echo '\(ag.nome) · \(p.nome.replacingOccurrences(of: "'", with: ""))'; "
        let cmd = ag.login.isEmpty
            ? "echo '\(t("No Gemini CLI, a sessão inicia-se ao abrir; para trocar de conta usa /auth."))'; \(aspas(bin))"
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
            Circle().fill(!instalado ? Color.secondary : (s?.ligada == true ? Color.green : Color.orange)).frame(width: 7, height: 7)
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
                                Button("\(t("Perfil")) \(a.nome)\(loja.instalados[a.id] == true ? "" : " (\(t("não instalado")))")") { sel = .perfil(loja.novoPerfil(a.id).id) }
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
            Text("\(t("No terminal, escreve")) `\(loja.config.atalho)` \(t("(ou claude, codex, gemini) e entra o agente certo."))")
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
                    Ficha(titulo: p.nome, subtitulo: loja.sessoes[p.id]?.ligada == true ? nil : t("sem sessão"), marcado: r?.perfil == p.id) { loja.definirRegra(pasta, agenteId, perfil: p.id) }
                }
            }
            Text(t("Modelo")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            let herdado = (r?.perfil ?? "").isEmpty ? mae.modelo : (e.perfil?.modelo ?? "")
            EscolhaModelo(agenteId: agenteId, atual: r?.modelo ?? "", herdado: nomeModelo(herdado)) { m in loja.definirRegra(pasta, agenteId, modelo: m) }
            Button { loja.abrir(agenteId, em: pasta) } label: { Label("\(t("Abrir")) \(a.nome) \(t("aqui"))", systemImage: "terminal") }
                .buttonStyle(EstiloBotao(pequeno: true)).disabled(loja.instalados[agenteId] != true)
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
                        Button { NSWorkspace.shared.open(URL(fileURLWithPath: perfil.pastaConfig)) } label: { Label(t("Pasta de configuração"), systemImage: "gearshape") }.buttonStyle(EstiloBotao())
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
                    Text("\(t("Exemplo:")) cd ~/projeto && \(loja.config.atalho)").font(.caption.monospaced()).foregroundStyle(.secondary)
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
                Cartao(titulo: t("Agentes"), subtitulo: t("Cada agente usa os seus próprios modelos e contas.")) {
                    ForEach(agentes) { a in
                        HStack(spacing: 10) {
                            IconeAgente(id: a.id, tamanho: 24)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(a.nome).font(.body.weight(.medium))
                                Text(binario(a.id).map(caminhoBonito) ?? t("Não instalado")).font(.caption.monospaced()).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if loja.instalados[a.id] != true {
                                Button(t("Como instalar")) { NSWorkspace.shared.open(URL(string: a.instalar)!) }.buttonStyle(EstiloBotao(pequeno: true))
                            } else if let p = loja.padrao(a.id) {
                                Etiqueta(texto: p.nome, cor: Color(hex: p.cor))
                            }
                        }
                    }
                }
            }.padding(28).frame(maxWidth: 780, alignment: .leading)
        }
        .navigationTitle(t("Definições"))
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
                        if loja.instalados[p.agente] == true && loja.sessoes[p.id]?.ligada != true { Button(t("Entrar")) { loja.login(p) }.buttonStyle(EstiloBotao(tipo: .primario(Color(hex: p.cor)), pequeno: true)) }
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
            Divider()
            HStack {
                Button { abrirJanela(id: "principal"); NSApp.activate(ignoringOtherApps: true) } label: { Label(t("Abrir AI Folder"), systemImage: "macwindow") }.buttonStyle(EstiloBotao(pequeno: true))
                Spacer()
                Button(t("Sair")) { NSApp.terminate(nil) }.buttonStyle(EstiloBotao(pequeno: true))
            }
        }
        .padding(14).frame(width: 360)
        .onAppear { loja.atualizar() }
    }
}

// MARK: - App

final class Delegado: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ n: Notification) {
        if SMAppService.mainApp.status != .enabled { try? SMAppService.mainApp.register() }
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
    "Exemplo:": "Example:", "Agente por omissão": "Default agent", "O que o atalho abre nas pastas sem agente definido.": "What the shortcut opens in folders without an agent.",
    "Agentes": "Agents", "Cada agente usa os seus próprios modelos e contas.": "Each agent uses its own models and accounts.", "Pastas": "Folders", "Entrar": "Sign in",
    "em": "in", "Abrir AI Folder": "Open AI Folder", "Sair": "Quit",
    "No Gemini CLI, a sessão inicia-se ao abrir; para trocar de conta usa /auth.": "In Gemini CLI you sign in when it opens; use /auth to switch accounts.",
]
