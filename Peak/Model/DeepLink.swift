import Foundation

/// I link che aprono l'app: `peak://invite/<codice>` e `peak://shared/<token>`, gli stessi percorsi dei link https (che restano nei QR:
/// senza l'app aprono il web, sull'iPhone passano da una pagina con «Apri in Peak», `server/index.ts`). `peak://login` non è qui: lo
/// prende la finestra del login (`PeakLogin`). Qualsiasi pagina può aprirli, quindi codice e token si controllano come sul server.
enum DeepLink: Hashable, Identifiable {
    case invite(String)
    case shared(String)

    var id: Self { self }

    init?(_ url: URL) {
        guard url.scheme?.lowercased() == "peak", url.path.hasPrefix("/") else { return nil }
        let value = String(url.path.dropFirst())
        func matches(_ pattern: String) -> Bool { value.range(of: "\\A(?:\(pattern))\\z", options: .regularExpression) != nil }
        switch url.host {
        case "invite" where matches("[A-Za-z0-9_-]{20,64}"): self = .invite(value)
        case "shared" where matches("[0-9]{1,12}\\.[A-Za-z0-9_-]{43}"): self = .shared(value)
        default: return nil
        }
    }
}
