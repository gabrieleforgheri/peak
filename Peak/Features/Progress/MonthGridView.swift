import SwiftUI

/// Un mese di calendario (HEVY 4.1), come `MonthGrid.svelte`: i giorni con un allenamento sono cerchi pieni col numero e, sotto, il
/// nome dell'allenamento. Il tocco su un giorno con allenamenti è `onPick`, su uno vuoto `onAdd`. Con `compact` è il mese piccolo della vista anno
/// (senza nomi, il titolo apre il mese). `names`: 'AAAA-MM-GG' -> nomi degli allenamenti di quel giorno.
struct MonthGridView: View {
    let year: Int
    let month: Int
    var first: Statistics.WeekStart = .mon
    let names: [String: [String]]
    /// Oggi, 'AAAA-MM-GG': ha l'anello.
    let today: String
    var compact = false
    var onPick: (String) -> Void = { _ in }
    /// Un giorno vuoto, fino a oggi (4.2); senza, non si tocca.
    var onAdd: ((String) -> Void)?
    var onTitle: (() -> Void)?

    @Environment(AppSettings.self) private var settings

    private var rows: [[Statistics.CalendarCell]] { Statistics.monthGrid(year: year, month: month, first: first) }
    private func dayNumber(_ day: String) -> Int { Int(day.suffix(2)) ?? 0 }

    /// Le iniziali dei giorni nell'ordine della prima colonna.
    private var weekdays: [String] {
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
        return (0..<7).map { symbols[(first.firstDow + $0) % 7] }
    }

    private var title: String { Statistics.localDate(String(format: "%04d-%02d-01", year, month)).formatted(compact ? .dateTime.month(.wide) : .dateTime.month(.wide).year()).localizedCapitalized }

    /// Il nome più corto che resta leggibile sotto un cerchio: due allenamenti nello stesso giorno, il primo e «+1».
    private func caption(_ list: [String]) -> String { list.count > 1 ? "\(list[0]) +\(list.count - 1)" : (list.first ?? "") }

    private func spoken(_ day: String, _ list: [String]) -> String {
        let when = Statistics.localDate(day).formatted(.dateTime.weekday(.wide).day().month(.wide).year())
        guard !list.isEmpty else { return when }
        let count = list.count > 1 ? "\((list.count == 1 ? "1 allenamento" : "\(list.count) allenamenti").tr), " : ""
        return "\(when): \(count)\(list.joined(separator: ", "))"
    }

    var body: some View {
        VStack(spacing: compact ? Theme.Space.xs : Theme.Space.s) {
            if compact {
                if let onTitle {
                    Button(action: onTitle) { Text(verbatim: title).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary) }.buttonStyle(.plain)
                } else {
                    Text(verbatim: title).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                }
            }
            HStack(spacing: 0) {
                ForEach(weekdays.indices, id: \.self) { i in
                    Text(verbatim: weekdays[i]).font(Theme.Text.micro).foregroundStyle(Theme.textTertiary).frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(rows[r], id: \.day) { cell in
                        if !cell.inMonth {
                            Color.clear.frame(maxWidth: .infinity).frame(height: compact ? 24 : 56).accessibilityHidden(true)
                        } else if let list = names[cell.day] {
                            Button { onPick(cell.day) } label: { content(cell.day, list) }
                                .buttonStyle(.plain)
                                .accessibilityLabel(spoken(cell.day, list))
                        } else if let onAdd, cell.day <= today {
                            Button { onAdd(cell.day) } label: { content(cell.day, nil) }
                                .buttonStyle(.plain)
                                .accessibilityLabel(spoken(cell.day, []))
                                .accessibilityHint("Aggiunge un allenamento già fatto")
                        } else {
                            content(cell.day, nil).accessibilityLabel(spoken(cell.day, []))
                        }
                    }
                }
            }
        }
    }

    private func content(_ day: String, _ list: [String]?) -> some View {
        let size: CGFloat = compact ? 20 : 36
        let isToday = day == today
        return VStack(spacing: Theme.Space.xs) {
            Text(verbatim: "\(dayNumber(day))")
                .font(compact ? Theme.Text.micro : Theme.Text.footnote).monospacedDigit()
                .foregroundStyle(list != nil ? Theme.bg : (isToday ? Theme.textPrimary : Theme.textSecondary))
                .frame(width: size, height: size)
                .background(Circle().fill(list != nil ? settings.accentColor : .clear))
                .overlay(Circle().strokeBorder(isToday ? (list != nil ? settings.accentColor : Theme.textTertiary) : .clear, lineWidth: 2).padding(-Theme.Space.xs / 2))
            if !compact {
                Text(verbatim: list.map(caption) ?? "").font(Theme.Text.micro).foregroundStyle(Theme.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: compact ? 24 : 56, alignment: .top)
        .contentShape(Rectangle())
    }
}
