import SwiftUI

// I campi numerici della tabella delle serie. Quello che si digita non si salva a ogni tasto: resta in `SessionDrafts` e si scrive
// quando si smette di digitare (0,8 s), quando il campo perde il fuoco, alla spunta (prima il valore, poi la spunta), e quando
// l'app o la schermata si chiudono. Così un valore scritto non si perde e il database non lavora per ogni cifra.

/// Il testo di un campo non ancora scritto nel piano. Non è osservato: digitare non ridisegna la schermata.
@MainActor
final class SessionDrafts {
    struct Key: Hashable {
        let exercise: UUID
        let row: UUID
        let field: SessionTable.Field
    }

    /// Chi scrive il testo nel piano (la schermata).
    var commit: ((Key, String) -> Void)?
    private var drafts: [Key: String] = [:]
    private var pending: Task<Void, Never>?

    func set(_ key: Key, _ text: String) {
        drafts[key] = text
        pending?.cancel()
        pending = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            flush()
        }
    }

    /// Scrive tutto ciò che c'è in sospeso, subito.
    func flush() {
        pending?.cancel()
        pending = nil
        let all = drafts
        drafts = [:]
        for (key, text) in all { commit?(key, text) }
    }
}

/// Numeri come si scrivono sul telefono: virgola o punto, e il tempo come m:ss o secondi.
enum SessionNumber {
    static func parse(_ text: String) -> Double? {
        let t = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !t.isEmpty, let v = Double(t), v.isFinite, v >= 0 else { return nil }
        return v
    }

    static func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }

    /// «1:05:00», «1:30» o «90» (secondi).
    static func parseTime(_ text: String) -> Int? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count <= 3 else { return nil }
        var total = 0
        for part in parts {
            guard let n = Int(part), (0...86400).contains(n) else { return nil }
            total = total * 60 + n
        }
        return total
    }

    static func clock(_ seconds: Int) -> String { String(format: "%d:%02d", seconds / 60, seconds % 60) }
}

/// Come si legge il peso nel campo: il totale, un lato (totale = 2 x + sbarra) o solo i dischi (tolta la sbarra), secondo il macchinario.
/// Si salva sempre il totale in kg; `field` e `kilograms` passano da kg al valore nell'unità scelta. Come in AddSetSheet.
struct SessionWeight {
    enum Mode { case total, side, relative }

    let mode: Mode
    /// La sbarra nell'unità scelta.
    let bar: Double
    let unit: WeightUnit

    init(_ exercise: Exercise, settings: AppSettings) {
        unit = settings.unit(for: exercise)
        let plateBase: Double? = {
            guard settings.plateCalculatorEnabled else { return nil }
            let glyph = exercise.glyph ?? .suggested(for: exercise.name, group: exercise.muscleGroup)
            return Plates.barBase(glyph: glyph, name: exercise.name, barWeight: exercise.barWeight, plateLoaded: exercise.plateLoaded)
        }()
        if exercise.perSide {
            mode = .side
            bar = unit.fromKilograms(exercise.barWeight)
        } else if exercise.weightDisplay == "relative", (plateBase ?? 0) > 0 {
            mode = .relative
            bar = unit.fromKilograms(plateBase ?? 0)
        } else {
            mode = .total
            bar = unit.fromKilograms(plateBase ?? 0)
        }
    }

    private func round2(_ v: Double) -> Double { (v * 100).rounded() / 100 }

    func field(_ kilograms: Double) -> Double {
        let u = round2(unit.fromKilograms(kilograms))
        switch mode {
        case .side: return max(0, round2((u - bar) / 2))
        case .relative: return max(0, round2(u - bar))
        case .total: return u
        }
    }

    func kilograms(_ value: Double) -> Double {
        let total = switch mode {
        case .side: round2(value * 2 + bar)
        case .relative: round2(value + bar)
        case .total: value
        }
        // oltre 2000 kg (MAX_WEIGHT in common/docs.ts) il server scarta l'intero documento
        return min(2000, unit.toKilograms(total))
    }

    var tag: String { mode == .side ? "/lato" : mode == .relative ? "dischi" : "" }
}

/// Un campo della riga: grigio (segnaposto) se vuoto, bianco se scritto, verde se la riga è spuntata. Il tipo di tastiera dipende
/// dal campo; «Fine» e la selezione di tutto il testo li mette la schermata.
struct SessionField: View {
    enum Kind { case decimal, integer, time }

    let key: SessionDrafts.Key
    let kind: Kind
    /// Il valore scritto, già come testo ("" = vuoto).
    let value: String
    let placeholder: String
    let ticked: Bool
    let label: String
    let drafts: SessionDrafts
    var focus: FocusState<SessionDrafts.Key?>.Binding

    @State private var text = ""
    private var focused: Bool { focus.wrappedValue == key }

    var body: some View {
        TextField(placeholder, text: $text)
            .font(Theme.Text.subhead.monospacedDigit())
            .multilineTextAlignment(.center)
            .foregroundStyle(ticked ? Theme.positive : Theme.textPrimary)
            .keyboardType(kind == .decimal ? .decimalPad : kind == .integer ? .numberPad : .numbersAndPunctuation)
            .focused(focus, equals: key)
            .submitLabel(.done)
            .frame(minHeight: 44)
            .background(Theme.cardStrong.opacity(ticked ? 0.4 : 1), in: RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous))
            .accessibilityLabel(label)
            .id(key) // per `scrollTo` quando prende il fuoco
            .onAppear { text = value }
            .onChange(of: value) { if !focused { text = value } }
            .onChange(of: text) { if focused { drafts.set(key, text) } }
            .onChange(of: focus.wrappedValue) { old, new in
                // il fuoco è passato altrove: ciò che c'è si scrive subito; il campo torna a mostrare il valore
                if old == key, new != key { drafts.flush(); text = value }
            }
    }
}
