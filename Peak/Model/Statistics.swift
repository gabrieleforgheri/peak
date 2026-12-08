import Foundation

/// Calcoli della pagina Statistiche, di «Me» e del Calendario (fasi 3 e 4.1/4.5 di HEVY.md). Gemello di `common/statistics.ts`:
/// stessi risultati, provati sugli stessi vettori (`common/fixtures/statistics.json`, fuso Europe/Rome).
///
/// Giorni e settimane sono quelli del calendario locale: un giorno è una stringa 'AAAA-MM-GG' del fuso del calendario passato,
/// quindi un allenamento alle 23:59 resta di quel giorno e il cambio dell'ora legale non sposta nulla (l'aritmetica dei giorni
/// lavora sul calendario, non su multipli di 24 ore). Le settimane partono da lunedì; solo il Calendario può partire da
/// domenica o sabato (`WeekStart`). Si digerisce una volta ogni allenamento (`digest`) e tutto il resto lavora sui riassunti.
enum Statistics {

    // MARK: giorni locali

    /// Il giorno locale di un istante: 'AAAA-MM-GG'.
    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    /// Il giorno 'AAAA-MM-GG' come istante: la mezzanotte (all'ora locale) di quel giorno; per i grafici e le etichette.
    static func localDate(_ day: String, calendar: Calendar = .current) -> Date {
        let p = parts(day)
        return calendar.date(from: DateComponents(year: p.y, month: p.m, day: p.d)) ?? Date(timeIntervalSince1970: 0)
    }

    private static func parts(_ day: String) -> (y: Int, m: Int, d: Int) {
        let p = day.split(separator: "-").map { Int($0) ?? 0 }
        return (p.count > 0 ? p[0] : 1970, p.count > 1 ? p[1] : 1, p.count > 2 ? p[2] : 1)
    }

    /// Giorni dal 1970-01-01 (calendario gregoriano prolettico, senza fusi).
    private static func ordinal(_ day: String) -> Int {
        let (y0, m, d) = parts(day)
        let y = m <= 2 ? y0 - 1 : y0
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    private static func day(fromOrdinal z0: Int) -> String {
        let z = z0 + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        let y = yoe + era * 400 + (m <= 2 ? 1 : 0)
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    /// Il giorno `n` giorni dopo (prima, se negativo): sul calendario.
    static func addDays(_ day: String, _ n: Int) -> String { Self.day(fromOrdinal: ordinal(day) + n) }

    /// Giorni di calendario da `a` a `b` (negativo se `b` viene prima).
    static func daysBetween(_ a: String, _ b: String) -> Int { ordinal(b) - ordinal(a) }

    /// Da che giorno della settimana parte il calendario. Solo il Calendario lo usa: serie di settimane, obiettivo e statistiche restano da lunedì.
    enum WeekStart: String, Codable, CaseIterable {
        case mon, sun, sat
        /// 0 = domenica, come `getDay` di JavaScript.
        var firstDow: Int { self == .mon ? 1 : (self == .sun ? 0 : 6) }
    }

    /// Il giorno della settimana, 0 = domenica.
    static func dow(_ day: String) -> Int { ((ordinal(day) % 7) + 7 + 4) % 7 }

    /// Il primo giorno della settimana che contiene `day`.
    static func startOfWeek(_ day: String, first: WeekStart = .mon) -> String {
        addDays(day, -((dow(day) - first.firstDow + 7) % 7))
    }

    enum Bucket: String, Codable, CaseIterable { case week, month, year }

    /// Il primo giorno della settimana (lunedì), del mese o dell'anno di `day`.
    static func bucketStart(_ day: String, _ bucket: Bucket) -> String {
        switch bucket {
        case .week: return startOfWeek(day)
        case .month: return String(day.prefix(7)) + "-01"
        case .year: return String(day.prefix(4)) + "-01-01"
        }
    }

    /// L'inizio del gruppo dopo quello che comincia in `start`.
    static func nextBucket(_ start: String, _ bucket: Bucket) -> String {
        if bucket == .week { return addDays(start, 7) }
        let (y, m, _) = parts(start)
        if bucket == .year { return String(format: "%04d-01-01", y + 1) }
        return m == 12 ? String(format: "%04d-01-01", y + 1) : String(format: "%04d-%02d-01", y, m + 1)
    }

    private static func jsRound2(_ x: Double) -> Double { (x * 100 + 0.5).rounded(.down) / 100 }

    // MARK: il riassunto di un allenamento

    struct SetIn {
        var exercise: String?
        var weight: Double
        var reps: Int
        var isWarmup: Bool
        var seconds: Int?
        var distance: Double?
    }
    /// `seconds`: la durata dell'allenamento (0 se non è finito o non si sa). `volume`: se chi chiama ce l'ha già (col peso corporeo);
    /// assente = peso x ripetizioni.
    struct WorkoutIn {
        var id: String
        var date: Date
        var seconds: Int
        var volume: Double?
        var sets: [SetIn]
    }
    struct Lookup {
        /// I muscoli dell'esercizio, il principale per primo (vuoto = non si sa).
        var musclesOf: (String) -> [String]
        var groupOf: (String) -> String?
        /// Il gruppo di un muscolo; nil = non è un muscolo che conosciamo.
        var groupOfMuscle: (String) -> String?
        var measureOf: (String) -> Measure
    }

    struct Digest: Codable, Equatable {
        struct ExerciseDay: Codable, Equatable { var sets: Int; var best: Double }
        var id: String
        /// Millisecondi dal 1970.
        var date: Double
        var day: String
        var seconds: Int
        var volume: Double
        /// Ripetizioni delle serie vere (riscaldamento escluso).
        var reps: Int
        /// Serie vere, una per una.
        var sets: Int
        /// Serie per muscolo: 1 al principale, mezza ai secondari. Solo i muscoli toccati.
        var muscles: [String: Double]
        /// Serie per gruppo, con la stessa regola; un esercizio senza muscoli dà 1 al suo gruppo.
        var groups: [String: Double]
        /// Per esercizio: le serie vere e il valore migliore (`progressMetric`, a due decimali).
        var exercises: [String: ExerciseDay]
    }

    /// Il valore con cui si confrontano due allenamenti dello stesso esercizio, più alto = meglio (`progressMetric` di statistics.ts).
    static func progressMetric(_ measure: Measure, weight: Double, reps: Int, seconds: Int?, distance: Double?) -> Double {
        let sec = Double(seconds ?? 0), dist = distance ?? 0
        switch measure {
        case .weightReps, .weighted: return OneRepMax.estimate(weight: weight, reps: reps)
        case .assisted: return reps > 0 ? max(0, 200 - weight) : 0
        case .reps: return Double(reps)
        case .duration: return sec
        case .durationWeight: return weight > 0 ? weight * sec : sec
        case .distanceDuration: return sec > 0 && dist > 0 ? dist / sec : dist
        case .weightDistance: return weight > 0 ? weight * dist : dist
        }
    }

    /// `warmupCounts` (impostazione `warmupInStats`): il riscaldamento entra nel volume, nelle ripetizioni e nel numero di serie (per muscolo,
    /// per gruppo e per esercizio) dei grafici. Mai nel «miglior valore»: i record, le medaglie, la serie di settimane e le classifiche non
    /// passano da qui. Il volume del riscaldamento è peso x ripetizioni; `volume` dato da chi chiama è solo quello delle serie vere.
    /// Fixture condivisa con `digestWorkout` di statistics.ts: fixtures/warmup-stats.json.
    static func digest(_ w: WorkoutIn, _ lk: Lookup, calendar: Calendar = .current, warmupCounts: Bool = false) -> Digest {
        let working = w.sets.filter { !$0.isWarmup }
        let counted = warmupCounts ? w.sets : working
        let muscles = MuscleSets.count(counted.compactMap { s in s.exercise.map { (muscles: lk.musclesOf($0), isWarmup: false) } })
        var groups: [String: Double] = [:]
        var exercises: [String: Digest.ExerciseDay] = [:]
        for s in counted {
            guard let ex = s.exercise else { continue }
            let ms = lk.musclesOf(ex)
            var seen = Swift.Set<String>()
            let known = ms.filter { lk.groupOfMuscle($0) != nil && seen.insert($0).inserted }
            if !known.isEmpty {
                for m in known { groups[lk.groupOfMuscle(m)!, default: 0] += m == ms.first ? 1 : 0.5 }
            } else if let g = lk.groupOf(ex) {
                groups[g, default: 0] += 1
            }
            if s.isWarmup { continue }
            var e = exercises[ex] ?? .init(sets: 0, best: 0)
            e.sets += 1
            e.best = max(e.best, jsRound2(progressMetric(lk.measureOf(ex), weight: s.weight, reps: s.reps, seconds: s.seconds, distance: s.distance)))
            exercises[ex] = e
        }
        // il riscaldamento di un esercizio fatto conta nelle sue serie; un esercizio con solo riscaldamento non compare
        if warmupCounts { for s in w.sets where s.isWarmup { if let ex = s.exercise, exercises[ex] != nil { exercises[ex]!.sets += 1 } } }
        let warmupVolume = warmupCounts ? w.sets.reduce(0) { $0 + ($1.isWarmup ? $1.weight * Double($1.reps) : 0) } : 0
        let volume = (w.volume ?? working.reduce(0) { $0 + $1.weight * Double($1.reps) }) + warmupVolume
        return Digest(id: w.id, date: (w.date.timeIntervalSince1970 * 1000).rounded(), day: dayKey(w.date, calendar: calendar), seconds: max(0, w.seconds), volume: volume,
                      reps: counted.reduce(0) { $0 + $1.reps }, sets: counted.count, muscles: muscles, groups: groups, exercises: exercises)
    }

    // MARK: 3.1 attività per settimana

    struct ActivityWeek: Codable, Equatable { var week: String; var workouts: Int; var seconds: Int; var volume: Double; var reps: Int }

    /// Le ultime `weeks` settimane (lunedì), dalla più vecchia a questa, anche vuote. `week` è il lunedì.
    static func weeklyActivity(_ ds: [Digest], weeks: Int = 12, today: String) -> [ActivityWeek] {
        let last = startOfWeek(today)
        var out = (0..<weeks).map { ActivityWeek(week: addDays(last, -7 * (weeks - 1 - $0)), workouts: 0, seconds: 0, volume: 0, reps: 0) }
        let at = Dictionary(uniqueKeysWithValues: out.enumerated().map { ($1.week, $0) })
        for d in ds {
            guard let i = at[startOfWeek(d.day)] else { continue }
            out[i].workouts += 1; out[i].seconds += d.seconds; out[i].volume += d.volume; out[i].reps += d.reps
        }
        return out
    }

    // MARK: 3.3 serie per muscolo nel tempo

    /// La fascia di serie consigliate per muscolo a settimana (verde nel grafico). Per mese e anno si moltiplica per i giorni / 7.
    /// Una sola costante qui e in `RECOMMENDED_WEEKLY_SETS` di statistics.ts.
    static let recommendedWeeklySets: (low: Double, high: Double) = (10, 20)

    static func recommendedBand(_ start: String, _ bucket: Bucket) -> [Double] {
        let days = Double(daysBetween(start, nextBucket(start, bucket)))
        return [recommendedWeeklySets.low * days / 7, recommendedWeeklySets.high * days / 7]
    }

    struct SetsOverTime: Codable, Equatable {
        /// L'inizio di ogni gruppo (lunedì, primo del mese, primo dell'anno), dal più vecchio a quello di oggi.
        var buckets: [String]
        /// Per ogni muscolo toccato, le serie in ogni gruppo (stessa lunghezza di `buckets`).
        var series: [String: [Double]]
        var totals: [String: Double]
    }

    /// Serie per muscolo per settimana, mese o anno. `from` nil = dal primo allenamento. Gli allenamenti in giorni futuri non contano.
    static func setsOverTime(_ ds: [Digest], _ bucket: Bucket, from: String?, today: String) -> SetsOverTime {
        var first = from
        if first == nil { for d in ds where d.day <= today && (first == nil || d.day < first!) { first = d.day } }
        var buckets: [String] = []
        var b = bucketStart(first ?? today, bucket)
        while b <= today { buckets.append(b); b = nextBucket(b, bucket) }
        let at = Dictionary(uniqueKeysWithValues: buckets.enumerated().map { ($1, $0) })
        var series: [String: [Double]] = [:]
        var totals: [String: Double] = [:]
        for d in ds {
            guard let i = at[bucketStart(d.day, bucket)] else { continue }
            for (m, n) in d.muscles {
                var line = series[m] ?? Array(repeating: 0, count: buckets.count)
                line[i] += n
                series[m] = line
                totals[m, default: 0] += n
            }
        }
        return SetsOverTime(buckets: buckets, series: series, totals: totals)
    }

    // MARK: 3.4 radar: periodo contro periodo precedente

    struct PeriodTotals: Codable, Equatable {
        var workouts: Int; var seconds: Int; var volume: Double; var sets: Int
        var groups: [String: Double]
    }
    struct PeriodComparison: Codable, Equatable {
        struct Delta: Codable, Equatable { var workouts: Int; var seconds: Int; var volume: Double; var sets: Int }
        var current: PeriodTotals
        var previous: PeriodTotals
        /// Attuale meno precedente, per allenamenti, durata, volume e serie.
        var delta: Delta
    }

    /// Gli ultimi `days` giorni, oggi compreso, e i `days` giorni prima: estremi inclusi.
    static func periodRanges(_ days: Int, today: String) -> (current: (String, String), previous: (String, String)) {
        let from = addDays(today, -(days - 1))
        return ((from, today), (addDays(from, -days), addDays(from, -1)))
    }

    /// I totali e le serie per gruppo di un intervallo di giorni (estremi inclusi); un intervallo al contrario è vuoto. Come `totalsIn`.
    static func totals(_ ds: [Digest], _ range: (String, String), groupIds: [String]) -> PeriodTotals {
        var out = PeriodTotals(workouts: 0, seconds: 0, volume: 0, sets: 0, groups: Dictionary(uniqueKeysWithValues: groupIds.map { ($0, 0) }))
        for d in ds where d.day >= range.0 && d.day <= range.1 {
            out.workouts += 1; out.seconds += d.seconds; out.volume += d.volume; out.sets += d.sets
            for (g, n) in d.groups { out.groups[g, default: 0] += n }
        }
        return out
    }

    /// Due intervalli di giorni a confronto: l'attuale e il precedente (il radar e i quattro riquadri).
    static func compareRanges(_ ds: [Digest], current c: (String, String), previous p: (String, String), groupIds: [String]) -> PeriodComparison {
        let current = totals(ds, c, groupIds: groupIds), previous = totals(ds, p, groupIds: groupIds)
        return PeriodComparison(current: current, previous: previous, delta: .init(workouts: current.workouts - previous.workouts, seconds: current.seconds - previous.seconds,
                                                                                   volume: current.volume - previous.volume, sets: current.sets - previous.sets))
    }

    static func comparePeriods(_ ds: [Digest], days: Int, today: String, groupIds: [String]) -> PeriodComparison {
        let r = periodRanges(days, today: today)
        return compareRanges(ds, current: r.current, previous: r.previous, groupIds: groupIds)
    }

    // MARK: 3.2 e 3.5 mappa del corpo

    /// Serie per muscolo in un intervallo di giorni (estremi inclusi).
    static func musclesIn(_ ds: [Digest], from: String, to: String) -> [String: Double] {
        var out: [String: Double] = [:]
        for d in ds where d.day >= from && d.day <= to { for (m, n) in d.muscles { out[m, default: 0] += n } }
        return out
    }

    /// Serie per muscolo nella settimana che comincia il lunedì `week`.
    static func weekMuscles(_ ds: [Digest], week: String) -> [String: Double] { musclesIn(ds, from: week, to: addDays(week, 6)) }

    /// Quanto scurire un muscolo sulla figura, 0...1: 0 senza serie, da 0,25 con una serie fino a 1 alla fine della fascia consigliata.
    static func muscleIntensity(_ sets: Double) -> Double { sets > 0 ? 0.25 + 0.75 * min(1, sets / recommendedWeeklySets.high) : 0 }

    struct DaySummary: Codable, Equatable { var day: String; var workouts: Int; var sets: Int }
    struct LastDays: Codable, Equatable { var days: [DaySummary]; var muscles: [String: Double] }

    /// Gli ultimi `n` giorni, oggi per ultimo, con allenamenti e serie di ciascuno, e i muscoli lavorati in tutto.
    static func lastDays(_ ds: [Digest], n: Int = 7, today: String) -> LastDays {
        var days = (0..<n).map { DaySummary(day: addDays(today, -(n - 1 - $0)), workouts: 0, sets: 0) }
        let at = Dictionary(uniqueKeysWithValues: days.enumerated().map { ($1.day, $0) })
        for d in ds { if let i = at[d.day] { days[i].workouts += 1; days[i].sets += d.sets } }
        return LastDays(days: days, muscles: musclesIn(ds, from: days[0].day, to: today))
    }

    // MARK: 3.6 esercizi principali

    struct TopExercise: Codable, Equatable { var exercise: String; var workouts: Int; var sets: Int }

    /// Gli esercizi con più allenamenti negli ultimi `days` giorni (nil = sempre), a parità più serie, poi per id.
    static func topExercises(_ ds: [Digest], days: Int?, limit: Int = 5, today: String) -> [TopExercise] {
        let from = days.map { addDays(today, -($0 - 1)) } ?? ""
        var by: [String: TopExercise] = [:]
        for d in ds where d.day >= from && d.day <= today {
            for (ex, e) in d.exercises {
                var t = by[ex] ?? TopExercise(exercise: ex, workouts: 0, sets: 0)
                t.workouts += 1; t.sets += e.sets
                by[ex] = t
            }
        }
        let sorted = by.values.sorted { $0.workouts != $1.workouts ? $0.workouts > $1.workouts : ($0.sets != $1.sets ? $0.sets > $1.sets : $0.exercise < $1.exercise) }
        return Array(sorted.prefix(limit))
    }

    // MARK: 3.7 progressi per esercizio

    /// Quanto deve salire il valore migliore delle ultime 4 settimane rispetto alle 8 prima per dire «in crescita»: 2 %.
    static let progressThreshold = 0.02
    static let progressRecentDays = 28
    static let progressPreviousDays = 56

    struct ExerciseProgress: Codable, Equatable {
        enum Label: String, Codable { case growing, steady }
        var exercise: String
        /// nil = manca il confronto.
        var label: Label?
        /// Il valore migliore delle ultime 4 settimane e delle 8 prima (0 = nessuno).
        var recent: Double
        var previous: Double
        /// Il valore migliore di ogni allenamento delle 12 settimane, dal più vecchio (per il mini grafico).
        var points: [Double]
    }

    /// «In crescita» se il valore migliore delle ultime 4 settimane è almeno il 2 % sopra il migliore delle 8 prima; altrimenti
    /// «stabile» (anche se è sceso). Senza dati in tutte e due le finestre, nessuna etichetta. Ordine: chi cresce di più, poi gli
    /// stabili con più allenamenti recenti, poi quelli senza etichetta; a parità per id.
    static func exerciseProgress(_ ds: [Digest], today: String) -> [ExerciseProgress] {
        let recentFrom = addDays(today, -(progressRecentDays - 1))
        let prevFrom = addDays(recentFrom, -progressPreviousDays)
        struct Acc { var recent = 0.0; var previous = 0.0; var recentWorkouts = 0; var pts: [(date: Double, v: Double)] = [] }
        var by: [String: Acc] = [:]
        for d in ds where d.day >= prevFrom && d.day <= today {
            for (ex, e) in d.exercises {
                var x = by[ex] ?? Acc()
                if d.day >= recentFrom { x.recent = max(x.recent, e.best); x.recentWorkouts += 1 } else { x.previous = max(x.previous, e.best) }
                x.pts.append((d.date, e.best))
                by[ex] = x
            }
        }
        struct Row { var p: ExerciseProgress; var rank: Int; var g: Double; var n: Int }
        let rows = by.map { ex, x -> Row in
            let g: Double? = x.recent > 0 && x.previous > 0 ? x.recent / x.previous - 1 : nil
            let label: ExerciseProgress.Label? = g == nil ? nil : (g! >= progressThreshold ? .growing : .steady)
            let p = ExerciseProgress(exercise: ex, label: label, recent: x.recent, previous: x.previous, points: x.pts.sorted { $0.date < $1.date }.map(\.v))
            return Row(p: p, rank: label == .growing ? 0 : (label == .steady ? 1 : 2), g: g ?? 0, n: x.recentWorkouts)
        }
        return rows.sorted { a, b in
            if a.rank != b.rank { return a.rank < b.rank }
            if a.rank == 0, a.g != b.g { return a.g > b.g }
            if a.n != b.n { return a.n > b.n }
            return a.p.exercise < b.p.exercise
        }.map(\.p)
    }

    // MARK: 4.1 calendario

    /// Gli allenamenti raggruppati per giorno, in ordine di orario (stabile a parità).
    static func workoutsByDay<T>(_ items: [T], date: (T) -> Date, calendar: Calendar = .current) -> [(day: String, items: [T])] {
        var out: [(day: String, items: [T])] = []
        var at: [String: Int] = [:]
        for w in items.enumerated().sorted(by: { date($0.element) != date($1.element) ? date($0.element) < date($1.element) : $0.offset < $1.offset }).map(\.element) {
            let k = dayKey(date(w), calendar: calendar)
            if let i = at[k] { out[i].items.append(w) } else { at[k] = out.count; out.append((k, [w])) }
        }
        return out.sorted { $0.day < $1.day }
    }

    /// I giorni di riposo dall'ultimo allenamento: 0 se ti sei allenato oggi, nil se non ti sei mai allenato. Gli allenamenti futuri non contano.
    static func restDays(_ dates: [Date], today: String, calendar: Calendar = .current) -> Int? {
        var last: String?
        for d in dates { let k = dayKey(d, calendar: calendar); if k <= today, last == nil || k > last! { last = k } }
        return last.map { daysBetween($0, today) }
    }

    struct CalendarCell: Equatable { var day: String; var inMonth: Bool }

    /// Il mese (1-12) a settimane intere, `first` il primo giorno di ogni riga: da 4 a 6 righe di 7 giorni.
    static func monthGrid(year: Int, month: Int, first: WeekStart = .mon) -> [[CalendarCell]] {
        let start = String(format: "%04d-%02d-01", year, month)
        let end = addDays(nextBucket(start, .month), -1)
        var rows: [[CalendarCell]] = []
        var d = startOfWeek(start, first: first)
        while d <= end {
            rows.append((0..<7).map { let day = addDays(d, $0); return CalendarCell(day: day, inMonth: day >= start && day <= end) })
            d = addDays(d, 7)
        }
        return rows
    }

    struct YearOverview: Codable, Equatable { var year: Int; var workouts: Int; var trainedDays: Int; var months: [Int] }

    /// Per ogni anno con allenamenti (dal più recente): allenamenti, giorni con almeno un allenamento e allenamenti per mese.
    static func yearOverview(_ dates: [Date], today: String, calendar: Calendar = .current) -> [YearOverview] {
        var by: [Int: (workouts: Int, days: Swift.Set<String>, months: [Int])] = [:]
        for date in dates {
            let k = dayKey(date, calendar: calendar)
            if k > today { continue }
            let y = parts(k).y
            var x = by[y] ?? (0, [], Array(repeating: 0, count: 12))
            x.workouts += 1; x.days.insert(k); x.months[parts(k).m - 1] += 1
            by[y] = x
        }
        return by.map { YearOverview(year: $0.key, workouts: $0.value.workouts, trainedDays: $0.value.days.count, months: $0.value.months) }.sorted { $0.year > $1.year }
    }
}
