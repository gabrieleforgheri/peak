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
    func reload() async { await refresh() }

    // MARK: - Il feed (9.1): resta qui, così tornando da un allenamento si ritrova dov'era

    private(set) var feed: [FeedItem]?
    private(set) var feedNext: String?
    /// I mi piace e i commenti nuovi sui tuoi allenamenti, per il pallino della campanella.
    private(set) var unread = 0

    /// Riparte dall'alto: i nuovi in testa, quelli già visti aggiornati (mi piace, commenti), gli altri restano. Come `refreshFeed` del web.
    func refreshFeed() async {
        guard isAvailable, let api = SyncService.shared.peakAPI else { return }
        if let notices = try? await api.notices() { unread = notices.reduce(0) { $0 + $1.likes + $1.comments } }
        guard let page = try? await api.feed(cursor: nil) else { failed = true; return }
        failed = false
        guard let old = feed else { feed = page.workouts; feedNext = page.next; return }
        let fresh = Dictionary(page.workouts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let seen = Set(old.map(\.id))
        feed = page.workouts.filter { !seen.contains($0.id) } + old.map { fresh[$0.id] ?? $0 }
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
