import Foundation

/// La lingua dell'interfaccia: italiano (i testi del codice), inglese o spagnolo: i testi comuni col web stanno in `web/src/lib/en.json` e
/// `es.json` (copiati nell'app), quelli solo dell'iPhone e le correzioni in `en.lproj` / `es.lproj/Localizable.strings`, che vincono.
/// "" = quella del telefono (inglese se non è italiano né spagnolo).
///
/// Come funziona: iOS sceglie la lingua dell'app all'avvio, da `AppleLanguages`. Cambiando la scelta si scrive quella chiave e la
/// lingua nuova vale **alla prossima apertura** (nessun ridisegno a caldo: era lento e instabile). I `Text("…")` si traducono da soli;
/// per i testi passati come `String` (titoli, righe di elenco) si usa `.tr`.
///
/// La lingua si cambia anche da Impostazioni di iOS › Peak (l'app dichiara `CFBundleLocalizations` it/en/es): iOS scrive la stessa chiave
/// `AppleLanguages` nel dominio dell'app e la riapre. All'avvio, se quella chiave c'è e dice una lingua diversa da `settings.language`,
/// vince lei e la scelta salvata si allinea (così la prende anche la sincronizzazione). Senza chiave vale `settings.language`.
enum Lang {
    /// Le lingue dell'interfaccia; l'italiano è quella dei testi del codice, le altre hanno una tabella.
    static let supported = ["it", "en", "es"]

    /// Quella con cui l'app è partita: `.tr` e i `Text` devono andare d'accordo fino alla chiusura.
    static let launched: String = {
        let saved = UserDefaults.standard.string(forKey: "settings.language") ?? ""
        let system = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["AppleLanguages"] as? [String]
        if let first = system?.first, let chosen = supported.first(where: { first.hasPrefix($0) }), chosen != saved {
            UserDefaults.standard.set(chosen, forKey: "settings.language")
            return chosen
        }
        return code(for: saved)
    }()

    static func code(for setting: String) -> String {
        if supported.contains(setting) { return setting }
        let first = Locale.preferredLanguages.first ?? ""
        return supported.first(where: { first.hasPrefix($0) }) ?? "en"
    }

    /// Scrive la lingua per la prossima apertura: vuota = quella del telefono.
    static func apply(_ setting: String) {
        if supported.contains(setting) { UserDefaults.standard.set([setting], forKey: "AppleLanguages") }
        else { UserDefaults.standard.removeObject(forKey: "AppleLanguages") }
    }

    static var isItalian: Bool { launched == "it" }
    static var isSpanish: Bool { launched == "es" }

    /// Il testo di un dato che ha `it` e `en` (e a volte `es`): senza spagnolo vale l'inglese.
    static func pick<T>(it: T, en: T, es: T?) -> T { isItalian ? it : isSpanish ? es ?? en : en }

    /// La lingua è già quella scelta, o serve riaprire l'app?
    static func needsRestart(_ setting: String) -> Bool { code(for: setting) != launched }

    /// Le traduzioni: la chiave è il testo italiano. Localizable.strings vince su en.json (che qui perde i testi con «|» e
    /// ha `{0}` al posto di `%@`). Quelle con segnaposto (`%@`, `%lld`) valgono anche per i testi già composti
    /// ("3 esercizi" ↔ "%@ esercizi"), così basta un elenco per i testi fissi e per quelli con numeri e nomi dentro.
    private static let table: (exact: [String: String], patterns: [(regex: NSRegularExpression, value: String)]) = {
        guard launched != "it",
              let path = Bundle.main.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: launched),
              var dict = NSDictionary(contentsOfFile: path) as? [String: String] else { return ([:], []) }
        if let url = Bundle.main.url(forResource: launched, withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let web = try? JSONSerialization.jsonObject(with: data) as? [String: String] {
            for (key, value) in web where !key.contains("|") {
                var k = key, v = value
                for i in 0..<10 { k = k.replacingOccurrences(of: "{\(i)}", with: "%@"); v = v.replacingOccurrences(of: "{\(i)}", with: "%@") }
                if dict[k] == nil { dict[k] = v }
            }
        }
        var patterns: [(NSRegularExpression, String)] = []
        for (key, value) in dict where key.contains("%@") || key.contains("%lld") {
            // senza almeno un po' di testo fisso il modello combacerebbe con qualsiasi cosa
            let fixed = key.replacingOccurrences(of: "%@", with: "").replacingOccurrences(of: "%lld", with: "").replacingOccurrences(of: "%lf", with: "")
            guard fixed.filter(\.isLetter).count >= 3 else { continue }
            var source = NSRegularExpression.escapedPattern(for: key)
            for token in ["%@", "%lld", "%lf"] { source = source.replacingOccurrences(of: NSRegularExpression.escapedPattern(for: token), with: "(.+?)") }
            source = source.replacingOccurrences(of: "%%", with: "%")
            if let regex = try? NSRegularExpression(pattern: "^" + source + "$", options: [.dotMatchesLineSeparators]) { patterns.append((regex, value)) }
        }
        // i più lunghi (più specifici) per primi
        patterns.sort { $0.0.pattern.count > $1.0.pattern.count }
        return (dict, patterns)
    }()

    /// Le risposte già calcolate (anche «nessuna traduzione»): lo stesso testo si ridisegna spesso, e provare tutti i modelli costa.
    private static var memo: [String: String] = [:]
    private static let lock = NSLock()

    static func tr(_ key: String) -> String {
        guard launched != "it", !key.isEmpty else { return key }
        lock.lock()
        if let cached = memo[key] { lock.unlock(); return cached }
        lock.unlock()
        let value = translate(key)
        lock.lock()
        if memo.count > 4000 { memo.removeAll(keepingCapacity: true) }
        memo[key] = value
        lock.unlock()
        return value
    }

    /// I testi già tradotti: `Text(stringa)` passa da `.tr` anche quando la stringa viene da `.tr`, e in spagnolo «Mejor serie» combacerebbe
    /// col modello «%lld serie» e diventerebbe «Mejor series».
    private static let translated: Set<String> = Set(table.exact.values)

    private static func translate(_ key: String) -> String {
        if let hit = table.exact[key] { return singular(hit) }
        if translated.contains(key) { return key }
        let range = NSRange(key.startIndex..., in: key)
        for (regex, value) in table.patterns {
            guard let m = regex.firstMatch(in: key, range: range) else { continue }
            var out = value
            for i in 1..<m.numberOfRanges {
                guard let r = Range(m.range(at: i), in: key) else { continue }
                // le parti dentro (un nome, un numero) si traducono a loro volta se sono testo noto
                let raw = String(key[r])
                let part = raw == key ? raw : translate(raw)
                if let at = out.range(of: "%@") ?? out.range(of: "%lld") ?? out.range(of: "%lf") { out.replaceSubrange(at, with: part) }
            }
            return singular(out.replacingOccurrences(of: "%%", with: "%"))
        }
        return key
    }

    /// «1 sets» → «1 set»: in italiano «serie» non cambia, quindi la chiave è una sola. Come `t()` in web/src/lib/i18n.ts.
    private static func singular(_ text: String) -> String {
        guard launched == "en" else { return text }
        return text.replacingOccurrences(of: #"(^|[^\d.,/–-])1 (set|rep|machine|workout|exercise|friend|day|week|time)s\b"#, with: "$11 $2", options: .regularExpression)
    }

    /// In inglese i numeri vanno col punto anche su un telefono con la regione italiana. Va chiamata prima di leggere `Locale.current`:
    /// vale solo per questo avvio, non si salva niente. Se la regione usa già il punto resta la sua (date americane comprese).
    static func useEnglishNumbers() {
        guard launched == "en", let region = UserDefaults.standard.string(forKey: "AppleLocale"),
              Locale(identifier: region).decimalSeparator != "." else { return }
        var domain = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        domain["AppleLocale"] = "en_GB"
        UserDefaults.standard.setVolatileDomain(domain, forName: UserDefaults.argumentDomain)
    }
}

extension String {
    /// Il testo nella lingua scelta; se non c'è la traduzione resta com'è.
    var tr: String { Lang.tr(self) }
}
