import SwiftUI

// I fogli dell'allenamento in corso (HEVY.md 1.5-1.9, 1.12): tipo di serie, RPE, recupero, note, superset, ordine degli esercizi,
// come si scrive il peso. Tutti piccoli, nello stesso stile: titolo, contenuto, «Chiudi».

/// La cornice comune: barra col titolo e «Chiudi», sfondo dell'app.
private struct SessionSheet<Content: View>: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    let title: String
    var detents: Set<PresentationDetent> = [.medium, .large]
    @ViewBuilder var content: Content

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.m) { content }
                    .padding(Theme.Space.l)
            }
            .screenBackground(settings.accentColor)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Chiudi") { dismiss() } } }
        }
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
    }
}

/// Una riga di scelta: segno, nome e spiegazione, spunta se è quella attuale. Almeno 44 pt di altezza.
private struct ChoiceRow<Mark: View>: View {
    let name: String
    var text: String?
    let selected: Bool
    let action: () -> Void
    @ViewBuilder var mark: Mark

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.m) {
                mark
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(name).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                    if let text { Text(text).font(Theme.Text.caption).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.leading) }
                }
                Spacer(minLength: 0)
                if selected { Image(systemName: "checkmark").foregroundStyle(Theme.positive) }
            }
            .padding(Theme.Space.m)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .glassSurface(radius: Theme.Radius.s)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Il segno di un tipo di serie nella prima colonna: R giallo, C rosso, D azzurro, il numero grigio.
enum SessionMarks {
    static func color(_ type: PlanRowType) -> Color {
        switch type {
        case .warmup: return Theme.gold
        case .failure: return Theme.negative
        case .drop: return AccentPalette.ice.color
        case .normal: return Theme.textSecondary
        }
    }
}

// MARK: - Tipo di serie

struct SetTypeSheet: View {
    let title: String
    let type: PlanRowType
    let group: MuscleGroup
    /// `nil` = il selettore un arto non si mostra.
    let arm: Bool?
    let onPick: (PlanRowType) -> Void
    let onArm: (Bool) -> Void
    let onDetails: (() -> Void)?
    let onRemove: () -> Void

    @Environment(\.dismiss) private var dismiss

    private let options: [(PlanRowType, String, String, String)] = [
        (.warmup, "R", "Riscaldamento", "Prepara i muscoli: non conta nel volume né nei massimali."),
        (.normal, "#", "Normale", "Una serie di lavoro."),
        (.failure, "C", "Cedimento", "Fino a non farcela più."),
        (.drop, "D", "Drop set", "Subito dopo la serie, con meno peso: senza recupero in mezzo."),
    ]

    var body: some View {
        SessionSheet(title: title) {
            ForEach(options, id: \.0) { option in
                ChoiceRow(name: option.2, text: option.3, selected: type == option.0, action: { onPick(option.0); dismiss() }) {
                    Text(option.1).font(Theme.Text.headline).foregroundStyle(SessionMarks.color(option.0)).frame(width: 28)
                }
            }
            if let arm {
                HStack {
                    Text("Fatta con").font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    SideSegment(singleArm: Binding(get: { arm }, set: { onArm($0) }), group: group)
                }
                .frame(minHeight: 44)
            }
            if let onDetails {
                Button { dismiss(); onDetails() } label: { Label("Dettagli della serie", systemImage: "slider.horizontal.3") }
                    .buttonStyle(SecondaryButtonStyle())
            }
            Button { onRemove(); dismiss() } label: { Label("Rimuovi serie", systemImage: "trash") }
                .buttonStyle(SecondaryButtonStyle(tint: Theme.negative))
        }
    }
}

// MARK: - RPE

struct RpeSheet: View {
    let value: Double?
    let onPick: (Double?) -> Void
    @Environment(\.dismiss) private var dismiss

    private let values: [(Double, String)] = [
        (6, "Facile: 4 o più ripetizioni in più."), (7, "Circa 3 ripetizioni in più."), (7.5, "Da 2 a 3 ripetizioni in più."),
        (8, "Circa 2 ripetizioni in più."), (8.5, "Da 1 a 2 ripetizioni in più."), (9, "Ancora 1 ripetizione."),
        (9.5, "Forse ancora 1 ripetizione."), (10, "Sforzo massimo: nessuna ripetizione in più."),
    ]

    var body: some View {
        SessionSheet(title: "RPE") {
            Text("Quante ripetizioni ti restavano alla fine della serie.").font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
            ForEach(values, id: \.0) { v in
                ChoiceRow(name: SessionNumber.format(v.0), text: v.1, selected: value == v.0, action: { onPick(v.0); dismiss() }) { EmptyView() }
            }
            if value != nil {
                Button("Nessun RPE") { onPick(nil); dismiss() }.buttonStyle(SecondaryButtonStyle())
            }
        }
    }
}

// MARK: - Recupero

struct RestSheet: View {
    let name: String
    let general: Int
    let current: SessionService.RestChoice
    let onPick: (SessionService.RestChoice) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var custom = 90

    private let presets = [30, 45, 60, 90, 120, 180, 240, 300]

    var body: some View {
        SessionSheet(title: "Recupero") {
            Text("\(name) · vale per questo macchinario.").font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
            ChoiceRow(name: "Generale · \(SessionNumber.clock(general))", selected: current == .general, action: { onPick(.general); dismiss() }) { EmptyView() }
            ChoiceRow(name: "Spento", selected: current == .off, action: { onPick(.off); dismiss() }) { EmptyView() }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: Theme.Space.s)], spacing: Theme.Space.s) {
                ForEach(presets, id: \.self) { p in
                    Button(SessionNumber.clock(p)) { onPick(.seconds(p)); dismiss() }
                        .buttonStyle(SecondaryButtonStyle(tint: current == .seconds(p) ? Theme.positive : Theme.textPrimary))
                }
            }
            Stepper(value: $custom, in: 15...3600, step: 15) {
                Text("\(SessionNumber.clock(custom))").font(Theme.Text.subhead.monospacedDigit())
            }
            .frame(minHeight: 44)
            Button("Imposta \(SessionNumber.clock(custom))") { onPick(.seconds(custom)); dismiss() }.buttonStyle(SecondaryButtonStyle())
        }
        .onAppear { if case let .seconds(s) = current { custom = s } else { custom = general } }
    }
}

// MARK: - Note a tre livelli

struct NoteSheet: View {
    let name: String
    let level: SessionService.NoteLevel
    let texts: [SessionService.NoteLevel: String]
    let hasTemplate: Bool
    let onSave: (SessionService.NoteLevel, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var tab: SessionService.NoteLevel = .today
    @State private var draft: [SessionService.NoteLevel: String] = [:]

    private var shown: [SessionService.NoteLevel] { SessionService.NoteLevel.allCases.filter { $0 != .template || hasTemplate } }

    static func title(_ level: SessionService.NoteLevel) -> String {
        switch level {
        case .exercise: return "Macchinario"
        case .template: return "Scheda"
        case .today: return "Oggi"
        }
    }

    private func hint(_ level: SessionService.NoteLevel) -> String {
        switch level {
        case .exercise: return "Resta sul macchinario e compare ogni volta (altezza del sedile, presa)."
        case .template: return "Resta nel giorno della scheda da cui parte l'allenamento."
        case .today: return "Vale solo per questo allenamento."
        }
    }

    var body: some View {
        SessionSheet(title: name) {
            Picker("Livello", selection: $tab) {
                ForEach(shown, id: \.self) { Text(Self.title($0)).tag($0) }
            }
            .pickerStyle(.segmented)
            Text(hint(tab)).font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
            TextField("Scrivi una nota", text: Binding(get: { draft[tab] ?? "" }, set: { draft[tab] = String($0.prefix(tab == .exercise ? 2000 : 500)) }), axis: .vertical)
                .font(Theme.Text.body)
                .lineLimit(3...8)
                .padding(Theme.Space.m)
                .glassSurface(radius: Theme.Radius.s)
                .accessibilityLabel("Nota")
            Button("Salva") {
                for l in shown where (draft[l] ?? "").trimmingCharacters(in: .whitespacesAndNewlines) != (texts[l] ?? "").trimmingCharacters(in: .whitespacesAndNewlines) {
                    onSave(l, draft[l] ?? "")
                }
                dismiss()
            }
            .buttonStyle(PrimaryButtonStyle(tint: AccentPalette.lime.color))
        }
        .onAppear {
            tab = level == .template && !hasTemplate ? .today : level
            draft = texts
        }
    }
}

// MARK: - Superset

/// Il colore della barra di un superset: un giro dei sei colori dei gruppi muscolari.
func supersetColor(_ n: Int) -> Color {
    let groups: [MuscleGroup] = [.petto, .schiena, .gambe, .spalle, .braccia, .core]
    return groups[(max(n, 1) - 1) % groups.count].tint
}

struct SupersetSheet: View {
    let exercise: UUID
    let items: [TemplateItem]
    let names: [UUID: String]
    let onJoin: ([UUID]) -> Void
    let onLeave: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picked: [UUID] = []

    private var inGroup: Bool { items.first { $0.exercise == exercise }?.superset != nil }

    var body: some View {
        SessionSheet(title: "Superset") {
            Text("Due o più esercizi fatti a giri, uno dopo l'altro, con il recupero alla fine del giro.").font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
            ForEach(items.filter { $0.exercise != exercise }) { i in
                if let name = names[i.exercise] {
                    ChoiceRow(name: i.superset.map { "\(name) · Superset \($0)" } ?? name, selected: picked.contains(i.exercise), action: {
                        if let at = picked.firstIndex(of: i.exercise) { picked.remove(at: at) } else { picked.append(i.exercise) }
                    }) {
                        RoundedRectangle(cornerRadius: 2).fill(i.superset.map(supersetColor) ?? .clear).frame(width: 4, height: 28)
                    }
                }
            }
            Button("Unisci") { onJoin([exercise] + picked); dismiss() }
                .buttonStyle(PrimaryButtonStyle(tint: AccentPalette.lime.color))
                .disabled(picked.isEmpty)
            if inGroup {
                Button("Togli dal superset") { onLeave(); dismiss() }.buttonStyle(SecondaryButtonStyle(tint: Theme.negative))
            }
        }
    }
}

// MARK: - Riordina

/// Si trascinano le maniglie; ogni spostamento si applica subito.
struct ReorderSheet: View {
    let names: [(id: UUID, name: String)]
    let onOrder: ([UUID]) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @State private var list: [(id: UUID, name: String)] = []

    var body: some View {
        NavigationStack {
            List {
                ForEach(list, id: \.id) { item in
                    Text(item.name).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).frame(minHeight: 44, alignment: .leading)
                        .listRowBackground(Theme.card)
                }
                .onMove { from, to in
                    list.move(fromOffsets: from, toOffset: to)
                    onOrder(list.map(\.id))
                }
            }
            .environment(\.editMode, .constant(.active))
            .screenBackground(settings.accentColor)
            .navigationTitle("Riordina")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Chiudi") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear { list = names }
    }
}

// MARK: - Come si scrive il peso

struct WeightModeSheet: View {
    let current: SessionWeight.Mode
    let showsArmHint: Bool
    let onPick: (SessionWeight.Mode) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SessionSheet(title: "Come scrivi il peso", detents: [.medium]) {
            ChoiceRow(name: "Totale", text: "Il peso di tutto il carico, sbarra compresa.", selected: current == .total, action: { onPick(.total); dismiss() }) { EmptyView() }
            ChoiceRow(name: "Per lato", text: "Il peso di un lato: il totale è il doppio più la sbarra.", selected: current == .side, action: { onPick(.side); dismiss() }) { EmptyView() }
            ChoiceRow(name: "Solo i dischi", text: "Il totale senza la sbarra.", selected: current == .relative, action: { onPick(.relative); dismiss() }) { EmptyView() }
            if showsArmHint {
                Text("Il selettore «2 | 1» sta accanto al recupero: vale per le serie nuove e per quelle ancora da fare.").font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
            }
        }
    }
}
