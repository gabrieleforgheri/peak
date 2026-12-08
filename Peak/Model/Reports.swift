import Foundation

/// Report del mese e riepilogo dell'anno (HEVY 7.4 e 7.5), sopra i riassunti di `Statistics`: nessuna seconda definizione di volume, serie
/// per muscolo o durata. Gemello di `common/reports.ts`, provato su `common/fixtures/reports.json`. Un mese è 'AAAA-MM', un giorno
/// 'AAAA-MM-GG'; i giorni dopo `today` non contano mai.
enum Reports {
    static let groupIds = ["petto", "schiena", "gambe", "spalle", "braccia", "core"]

    /// Il mese `n` mesi dopo (prima, se negativo).
    static func addMonths(_ month: String, _ n: Int) -> String {
        let i = (Int(month.prefix(4)) ?? 1970) * 12 + (Int(month.dropFirst(5).prefix(2)) ?? 1) - 1 + n
        return String(format: "%04d-%02d", i / 12, i % 12 + 1)
    }

    static func month(of day: String) -> String { String(day.prefix(7)) }

    private static func monthRange(_ month: String, _ today: String) -> (String, String) {
        let from = month + "-01"
        return (from, min(Statistics.addDays(Statistics.nextBucket(from, .month), -1), today))
    }

    private static func yearRange(_ year: Int, _ today: String) -> (String, String) { ("\(year)-01-01", min("\(year)-12-31", today)) }

    /// Il primo e l'ultimo mese che si possono aprire: dal primo allenamento a oggi.
    static func months(_ ds: [Statistics.Digest], today: String) -> (first: String, last: String)? {
        ds.map(\.day).filter { $0 <= today }.min().map { (month(of: $0), month(of: today)) }
    }

    // MARK: - Mese

    /// Un record da mostrare, manuale o automatico; `date` in millisecondi.
    struct Record: Codable, Equatable {
        var uuid: String; var exercise: String; var date: Double; var weight: Double; var reps: Int
        var seconds: Int?; var distance: Double?
        /// Il giorno locale: lo calcola chi costruisce il record. Fuori dal JSON.
        var day: String = ""
        enum CodingKeys: String, CodingKey { case uuid, exercise, date, weight, reps, seconds, distance }
    }

    struct MonthBar: Codable, Equatable { var month: String; var workouts: Int; var seconds: Int; var volume: Double; var sets: Int }

    struct Month: Codable, Equatable {
        var month: String
        /// Il mese non è ancora finito.
        var partial: Bool
        /// Gli ultimi 12 mesi che finiscono con `month`, dal più vecchio, anche vuoti.
        var bars: [MonthBar]
        var compare: Statistics.PeriodComparison
        var days: [String]
        var records: [Record]
        var muscles: [String: Double]
        var exercises: [Statistics.TopExercise]
    }

    private static func bar(_ ds: [Statistics.Digest], _ month: String, _ today: String) -> MonthBar {
        let t = Statistics.totals(ds, monthRange(month, today), groupIds: groupIds)
        return MonthBar(month: month, workouts: t.workouts, seconds: t.seconds, volume: t.volume, sets: t.sets)
    }

    private static func inRange(_ records: [Record], _ r: (String, String)) -> [Record] {
        records.filter { $0.day >= r.0 && $0.day <= r.1 }.sorted { $0.date != $1.date ? $0.date < $1.date : $0.uuid < $1.uuid }
    }

    static func month(_ ds: [Statistics.Digest], _ records: [Record], _ month: String, today: String) -> Month {
        let range = monthRange(month, today)
        let inMonth = ds.filter { $0.day >= range.0 && $0.day <= range.1 }
        return Month(
            month: month, partial: self.month(of: today) == month,
            bars: (0..<12).map { bar(ds, addMonths(month, $0 - 11), today) },
            compare: Statistics.compareRanges(ds, current: range, previous: monthRange(addMonths(month, -1), today), groupIds: groupIds),
            days: Set(inMonth.map(\.day)).sorted(), records: inRange(records, range),
            muscles: Statistics.musclesIn(ds, from: range.0, to: range.1),
            exercises: Statistics.topExercises(inMonth, days: nil, limit: 5, today: today)
        )
    }

    // MARK: - Anno

    /// Allenamenti che servono perché esista il riepilogo di un anno.
    static let yearMinWorkouts = 12

    /// L'anno in corso solo a dicembre; gli anni passati sempre; in tutti i casi con almeno `yearMinWorkouts` allenamenti.
    static func yearAvailable(_ ds: [Statistics.Digest], _ year: Int, today: String) -> Bool {
        let current = Int(today.prefix(4)) ?? 0
        if year > current || (year == current && today.dropFirst(5).prefix(2) != "12") { return false }
        return Statistics.totals(ds, yearRange(year, today), groupIds: groupIds).workouts >= yearMinWorkouts
    }

    /// Gli anni di cui si può aprire il riepilogo, dal più recente.
    static func years(_ ds: [Statistics.Digest], today: String) -> [Int] {
        Set(ds.compactMap { Int($0.day.prefix(4)) }).filter { yearAvailable(ds, $0, today: today) }.sorted(by: >)
    }

    struct Ref: Codable, Equatable { var id: String; var day: String; var date: Double }
    struct Streak: Codable, Equatable { var weeks: Int; var from: String; var to: String }
    struct YearTotals: Codable, Equatable { var workouts: Int; var seconds: Int; var volume: Double; var sets: Int }

    struct Year: Codable, Equatable {
        var year: Int
        var first: Ref?
        var last: Ref?
        var totals: YearTotals
        var trainedDays: Int
        var streak: Streak?
        var months: [MonthBar]
        /// Il mese con più allenamenti (a parità più volume, poi il primo).
        var bestMonth: String?
        var groups: [String: Double]
        var muscles: [String: Double]
        var exercises: [Statistics.TopExercise]
        var records: [Record]
    }

    /// Le settimane (da lunedì) di fila con almeno un allenamento: la serie più lunga, a parità la prima.
    static func longestStreak(_ days: [String]) -> Streak? {
        let weeks = Set(days.map { Statistics.startOfWeek($0) }).sorted()
        var best: Streak?
        var from = 0
        for i in weeks.indices {
            if i > 0, Statistics.daysBetween(weeks[i - 1], weeks[i]) != 7 { from = i }
            if i - from + 1 > (best?.weeks ?? 0) { best = Streak(weeks: i - from + 1, from: weeks[from], to: weeks[i]) }
        }
        return best
    }

    static func year(_ ds: [Statistics.Digest], _ records: [Record], _ year: Int, today: String) -> Year {
        let range = yearRange(year, today)
        let inYear = ds.filter { $0.day >= range.0 && $0.day <= range.1 }.sorted { $0.date != $1.date ? $0.date < $1.date : $0.id < $1.id }
        let months = (1...12).map { bar(ds, String(format: "%04d-%02d", year, $0), today) }
        var best: MonthBar?
        for m in months where m.workouts > 0 {
            guard let b = best else { best = m; continue }
            if m.workouts > b.workouts || (m.workouts == b.workouts && m.volume > b.volume) { best = m }
        }
        let days = Set(inYear.map(\.day)).sorted()
        let t = Statistics.totals(ds, range, groupIds: groupIds)
        func ref(_ d: Statistics.Digest?) -> Ref? { d.map { Ref(id: $0.id, day: $0.day, date: $0.date) } }
        return Year(
            year: year, first: ref(inYear.first), last: ref(inYear.last),
            totals: YearTotals(workouts: t.workouts, seconds: t.seconds, volume: t.volume, sets: t.sets),
            trainedDays: days.count, streak: longestStreak(days), months: months, bestMonth: best?.month, groups: t.groups,
            muscles: Statistics.musclesIn(ds, from: range.0, to: range.1),
            exercises: Statistics.topExercises(inYear, days: nil, limit: 5, today: today), records: inRange(records, range)
        )
    }

    // MARK: - L'avviso in «Allenamento»

    /// L'avviso del mese finito compare nei primi giorni del mese nuovo.
    static let monthNoticeDays = 7

    struct Notices: Codable, Equatable { var month: String?; var year: Int? }

    /// La chiave con cui un avviso si segna come visto (solo su questo dispositivo).
    static func noticeKey(month: String) -> String { "month:\(month)" }
    static func noticeKey(year: Int) -> String { "year:\(year)" }

    /// Mese: nei primi 7 giorni del mese nuovo, se quello finito ha almeno un allenamento. Anno: a dicembre, se il riepilogo esiste.
    static func notices(_ ds: [Statistics.Digest], seen: Set<String>, today: String) -> Notices {
        let last = addMonths(month(of: today), -1)
        let showMonth = (Int(today.suffix(2)) ?? 31) <= monthNoticeDays && !seen.contains(noticeKey(month: last))
            && Statistics.totals(ds, monthRange(last, today), groupIds: groupIds).workouts > 0
        let year = Int(today.prefix(4)) ?? 0
        return Notices(month: showMonth ? last : nil, year: yearAvailable(ds, year, today: today) && !seen.contains(noticeKey(year: year)) ? year : nil)
    }
}
