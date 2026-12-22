import Foundation
import Observation

/// Gli amici letti dal server, tenuti in memoria per le schermate (Allenamento, Amici, dettaglio di un macchinario). Niente di
/// tutto questo si salva sull'iPhone: senza account yG o senza rete restano vuoti e le schermate lo dicono.
@MainActor
@Observable
final class SocialStore {

    static let shared = SocialStore()

    private(set) var friends: FriendLists?
    private(set) var league: [LeagueRow]?
    private(set) var news: [NewsEvent]?
    /// L'ultima richiesta non è andata a buon fine (niente rete, o il server non risponde).
    private(set) var failed = false

    /// Serve un iPhone collegato a yG.
    var isAvailable: Bool { SyncService.shared.state == .connected }
    var friendCount: Int { friends?.friends.count ?? 0 }

    func refresh() async {
        guard isAvailable, let api = SyncService.shared.peakAPI else { return }
        do {
            async let f = api.friends()
            async let l = api.league()
            async let n = api.news()
            (friends, league, news) = try await (f, l, n)
            failed = false
        } catch {
            failed = true
        }
    }

    /// Dopo una richiesta, un'accettazione o una rimozione.
    func reload() async {
        feed = nil // le pagine già scaricate erano degli amici di prima
        feedNext = nil
        await refresh()
        await refreshFeed()
    }

    // MARK: - Il feed (9.1): resta qui, così tornando da un allenamento si ritrova dov'era

    private(set) var feed: [FeedItem]?
    private(set) var feedNext: String?
    /// I mi piace e i commenti nuovi sui tuoi allenamenti, per il pallino della campanella.
    private(set) var unread = 0

    /// Riparte dall'alto: la prima pagina è quella del server (chi non è più amico e ciò che è tornato privato spariscono), le pagine già
    /// scaricate restano solo se la prosecuzione è la stessa. Come `refreshFeed` del web.
    func refreshFeed() async {
        guard isAvailable, let api = SyncService.shared.peakAPI else { return }
        if let notices = try? await api.notices() { unread = notices.reduce(0) { $0 + $1.likes + $1.comments } }
        guard let page = try? await api.feed(cursor: nil) else { failed = true; return }
        failed = false
        if page.next != nil, let old = feed, let last = page.workouts.last?.id, let at = old.firstIndex(where: { $0.id == last }) {
            feed = page.workouts + old[(at + 1)...]
        } else {
            feed = page.workouts
            feedNext = page.next
        }
    }

    func moreFeed() async {
        guard let cursor = feedNext, let have = feed, let api = SyncService.shared.peakAPI,
              let page = try? await api.feed(cursor: cursor) else { return }
        let seen = Set(have.map(\.id))
        feed = have + page.workouts.filter { !seen.contains($0.id) }
        feedNext = page.next
    }

    /// Mi piace e conto dei commenti cambiati altrove (dettaglio, foglio dei commenti).
    func update(_ id: String, likes: Likes? = nil, comments: Int? = nil) {
        guard let i = feed?.firstIndex(where: { $0.id == id }) else { return }
        if let likes { feed?[i].likes = likes }
        if let comments { feed?[i].commentCount = comments }
    }

    func noticesRead() { unread = 0 }
}
