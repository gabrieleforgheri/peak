import Foundation

/// Gli allenamenti degli amici (HEVY 9.1-9.3): feed a pagine, dettaglio, mi piace e commenti. Come `web/src/lib/social.svelte.ts`.
/// Le date degli allenamenti sono ISO come nei documenti; quelle dei commenti in millisecondi.

struct Likes: Decodable, Hashable {
    var n: Int
    var me: Bool
}

struct FeedItem: Decodable, Identifiable, Hashable {
    var id: String { "\(owner.id)-\(uuid)" }
    let owner: FriendPerson
    let uuid: String
    let name: String
    let note: String?
    let endedAt: String
    let seconds: Int
    let sets: Int
    let volume: Double
    let exercises: [Named]
    let more: Int
    let photos: [String]
    var likes: Likes
    var commentCount: Int

    struct Named: Decodable, Hashable { let catalog: String; let name: String }
    var ended: Date { PeakDates.date(endedAt) ?? .distantPast }
}

struct FeedComment: Decodable, Identifiable, Hashable {
    let id: Int
    let user: FriendPerson
    let text: String
    let date: Double
    let mine: Bool
    let canDelete: Bool
    var when: Date { Date(timeIntervalSince1970: date / 1000) }

    struct Person: Decodable, Hashable { let username: String; let name: String; var shown: String { name.isEmpty ? "@" + username : name } }
}

struct FriendWorkout: Decodable {
    let owner: FriendPerson
    let uuid: String
    let name: String
    let note: String?
    let endedAt: String
    let seconds: Int
    let sets: Int
    let volume: Double
    let photos: [String]
    var likes: Likes
    var commentCount: Int
    let exercises: [Exercise]
    let recentLikes: [FeedComment.Person]
    var comments: [FeedComment]
    let groups: [String: Double]
    let records: [Record]
    let copy: Copy

    struct SetRow: Decodable { let weight: Double; let reps: Int; let warmup: Bool?; let seconds: Int?; let distance: Double?; let singleArm: Bool?; let record: Bool? }
    struct Exercise: Decodable { let catalog: String; let name: String; let group: String; let measure: String?; let sets: [SetRow] }
    struct Record: Decodable { let catalog: String; let name: String; let weight: Double; let reps: Int; let seconds: Int?; let distance: Double? }
    struct Copy: Decodable { let name: String; let rows: [SharedRow] }
    var ended: Date { PeakDates.date(endedAt) ?? .distantPast }
}

/// Mi piace e commenti nuovi su un tuo allenamento (`/api/notifications`).
struct FeedNotice: Decodable, Identifiable {
    var id: String { workout }
    let owner: Int
    let workout: String
    let name: String
    let likes: Int
    let comments: Int
    let people: [FeedComment.Person]
    let last: Double
    var when: Date { Date(timeIntervalSince1970: last / 1000) }
}

struct FeedPage: Decodable {
    let workouts: [FeedItem]
    let next: String?
}

/// Il profilo di un amico (9.4): attività, quanto ha condiviso, le ultime 12 settimane.
struct FriendStats: Decodable {
    let shared: Shared
    let weeks: [Week]
    struct Shared: Decodable { let workouts: Int; let sets: Int; let last: Double? }
    struct Week: Decodable { let week: String; let workouts: Double; let seconds: Double; let volume: Double }
}

/// Tu e un amico a confronto (9.5).
struct Comparison: Decodable {
    let with: With
    let me: Totals
    let friend: Totals
    let exercises: [Common]
    struct With: Decodable { let username: String; let name: String; let shared: Int }
    struct Totals: Decodable { let workouts: Double; let seconds: Double; let volume: Double; let sets: Double; let groups: [String: Double] }
    struct Side: Decodable { let oneRm: Double; let records: [Kind] }
    struct Kind: Decodable { let kind: String; let value: Double }
    struct Delta: Decodable { let oneRm: Double; let records: [String: Double] }
    struct Common: Decodable { let catalog: String; let name: String; let measure: String?; let me: Side; let friend: Side; let delta: Delta }
}

extension PeakAPI {
    private func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        do { return try JSONDecoder().decode(type, from: data) } catch { throw PeakAPIError.invalidAnswer }
    }
    private func workoutPath(_ owner: Int, _ uuid: String) -> String { "api/friends/\(owner)/workouts/\(uuid)" }

    /// Il feed, dall'alto (`cursor` nil) o dalla pagina dopo.
    func feed(cursor: String?) async throws -> FeedPage {
        try decode(FeedPage.self, await send("api/feed", query: cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? []))
    }

    func friendWorkout(owner: Int, uuid: String) async throws -> FriendWorkout {
        try decode(FriendWorkout.self, await send(workoutPath(owner, uuid)))
    }

    /// I byte di una foto di un allenamento condiviso.
    func friendPhoto(owner: Int, uuid: String, sha: String) async throws -> Data {
        try await send(workoutPath(owner, uuid) + "/photos/\(sha)")
    }

    func setLike(owner: Int, uuid: String, on: Bool) async throws -> Likes {
        struct Answer: Decodable { let likes: Likes }
        return try decode(Answer.self, await send(workoutPath(owner, uuid) + "/likes", method: on ? "POST" : "DELETE", body: on ? Data() : nil)).likes
    }

    func addComment(owner: Int, uuid: String, text: String) async throws -> FeedComment {
        struct Answer: Decodable { let comment: FeedComment }
        let body = try JSONSerialization.data(withJSONObject: ["text": text])
        return try decode(Answer.self, await send(workoutPath(owner, uuid) + "/comments", method: "POST", body: body, contentType: "application/json")).comment
    }

    func friendStats(_ id: Int) async throws -> FriendStats { try decode(FriendStats.self, await send("api/friends/\(id)/profile")) }

    /// Gli allenamenti condivisi di una persona, a pagine come il feed.
    func friendWorkouts(_ id: Int, cursor: String?) async throws -> FeedPage {
        try decode(FeedPage.self, await send("api/friends/\(id)/workouts", query: cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? []))
    }

    /// `days` 0 = sempre.
    func compare(_ id: Int, days: Int) async throws -> Comparison {
        try decode(Comparison.self, await send("api/friends/\(id)/compare", query: [URLQueryItem(name: "period", value: "\(days)")]))
    }

    func notices() async throws -> [FeedNotice] {
        struct Answer: Decodable { let unread: [FeedNotice] }
        return try decode(Answer.self, await send("api/notifications")).unread
    }

    func markNoticesRead() async throws { _ = try await send("api/notifications/read", method: "POST", body: Data()) }

    func deleteComment(owner: Int, uuid: String, id: Int) async throws {
        _ = try await send(workoutPath(owner, uuid) + "/comments/\(id)", method: "DELETE")
    }
}
