import SwiftUI
import SwiftData

/// Le pagine del profilo (HEVY 11.2-11.3): unità, sesso, anno di nascita, altezza, peso. Le usano il primo avvio e «Completa il profilo»
/// in Me (11.8), come `ProfilePage.svelte`. Qui solo titolo, riga e controllo: i pulsanti in fondo li mette chi le mostra.
enum ProfileStep: String, CaseIterable, Identifiable {
    case units, sex, birth, height, weight
    var id: String { rawValue }

    var title: String {
        switch self {
        case .units: "Le tue unità"
        case .sex: "Sesso"
        case .birth: "Anno di nascita"
        case .height: "Altezza"
        case .weight: "Peso corporeo"
        }
    }

    var subtitle: String {
        switch self {
        case .units: "Le cambi quando vuoi dalle impostazioni."
        case .sex: "Serve a confrontare la tua forza con chi ti somiglia. Resta privato: non esce mai verso gli amici."
        case .birth: "Resta privato: non esce mai verso gli amici."
        case .height: "Resta privata: non esce mai verso gli amici."
        case .weight: "Diventa la prima pesata delle tue misure. Resta privato."
        }
    }

    /// Le pagine che servono a completare il profilo: le unità sempre in testa, poi i dati che mancano.
    static func missing(_ settings: AppSettings, hasWeight: Bool) -> [ProfileStep] {
        let map: [ProfileFacts.Item: ProfileStep] = [.sex: .sex, .birthYear: .birth, .height: .height, .weight: .weight]
        return [.units] + ProfileFacts.missing(sex: settings.sex, birthYear: settings.birthYear, height: settings.height, hasWeight: hasWeight)
            .compactMap { map[$0] }
    }
}

/// I valori che le ruote mostrano prima di salvarli: si scrivono solo con «Continua» (`save`), così «Salta» non lascia niente.
struct ProfileDraft {
    var birthYear: Int
    var height: Int
    /// In kg, come nei dati.
    var weight: Double
    /// Le pagine precompilate da Salute (11.4): mostrano «Preso da Salute».
    var fromHealth: Set<ProfileStep> = []
    /// La pesata già scritta da questa serie di pagine: tornando indietro e avanti si aggiorna, non se ne aggiunge un'altra.
    var savedWeight: BodyWeightEntry?

    static let years = 1930...(Calendar.current.component(.year, from: .now) - 10)

    /// Il primo avvio parte da valori qualsiasi ma plausibili: le impostazioni sono ancora vuote.
    init() { birthYear = 1995; height = 175; weight = 70 }

    init(settings: AppSettings, lastWeight: Double?) {
        birthYear = settings.birthYear == 0 ? 1995 : settings.birthYear
        height = settings.height == 0 ? 175 : settings.height
        weight = lastWeight ?? 70
    }

    /// Scrive il valore della pagina. Il peso diventa una pesata (e va in Salute se la sincronizzazione è accesa e non arriva da lì).
    @MainActor
    mutating func save(_ step: ProfileStep, settings: AppSettings, context: ModelContext) {
        switch step {
        case .birth: settings.birthYear = birthYear
        case .height: settings.height = height
        case .weight:
            guard OnboardingView.validWeight.contains(weight) else { return }
            let fromHealth = self.fromHealth.contains(.weight)
            if let savedWeight { savedWeight.weight = weight } else {
                let entry = BodyWeightEntry(weight: weight, fromHealth: fromHealth)
                context.insert(entry)
                savedWeight = entry
            }
            try? context.save()
            if settings.healthSyncEnabled, !fromHealth { let kg = weight; Task { try? await HealthService.saveBodyWeight(kg, date: .now) } }
        case .units, .sex: break
        }
    }
}

/// Il controllo di una pagina. Unità e sesso si salvano al tocco (il sesso chiama `onPick` per andare avanti).
struct ProfilePageControl: View {
    let step: ProfileStep
    @Binding var draft: ProfileDraft
    var onPick: () -> Void = {}
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        VStack(spacing: Theme.Space.m) {
            switch step {
            case .units:
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text("Peso").font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                    Picker("Peso", selection: $settings.unit) {
                        ForEach(WeightUnit.allCases) { Text(verbatim: $0.symbol).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text("Misure del corpo").font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary).padding(.top, Theme.Space.s)
                    Picker("Misure del corpo", selection: $settings.lengthUnit) {
                        ForEach(Measurements.LengthUnit.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            case .sex:
                ForEach([("m", "Uomo"), ("f", "Donna")], id: \.0) { value, name in
                    Button(name) { settings.sex = value; Haptics.tap(); onPick() }
                        .buttonStyle(SexChoiceStyle(on: settings.sex == value, tint: settings.accentColor))
                        .accessibilityAddTraits(settings.sex == value ? .isSelected : [])
                }
            case .birth:
                Picker("Anno di nascita", selection: $draft.birthYear) {
                    ForEach(ProfileDraft.years.reversed(), id: \.self) { Text(verbatim: String($0)).tag($0) }
                }
                .pickerStyle(.wheel)
            case .height:
                if settings.lengthUnit == .in {
                    HStack(spacing: 0) {
                        Picker("ft", selection: feet) { ForEach(3...8, id: \.self) { Text(verbatim: "\($0) ft").tag($0) } }
                        Picker("in", selection: inches) { ForEach(0...11, id: \.self) { Text(verbatim: "\($0) in").tag($0) } }
                    }
                    .pickerStyle(.wheel)
                } else {
                    Picker("Altezza", selection: $draft.height) {
                        ForEach(120...220, id: \.self) { Text(verbatim: "\($0) cm").tag($0) }
                    }
                    .pickerStyle(.wheel)
                }
            case .weight:
                WeightStepper(kilograms: $draft.weight, step: 0, unit: settings.unit, tint: settings.accentColor, nativeStep: settings.unit.bodyWeightStep)
            }
            if draft.fromHealth.contains(step) {
                Label("Preso da Salute", systemImage: "heart.fill").font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var feet: Binding<Int> {
        Binding(get: { ProfileFacts.feetInches(draft.height).ft },
                set: { draft.height = ProfileFacts.centimeters(ft: $0, inch: ProfileFacts.feetInches(draft.height).inch) })
    }
    private var inches: Binding<Int> {
        Binding(get: { ProfileFacts.feetInches(draft.height).inch },
                set: { draft.height = ProfileFacts.centimeters(ft: ProfileFacts.feetInches(draft.height).ft, inch: $0) })
    }
}

/// Una scelta grande (sesso, «Come ci hai conosciuto?»): piena dell'accento se scelta.
struct SexChoiceStyle: ButtonStyle {
    let on: Bool
    let tint: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Text.headline)
            .foregroundStyle(on ? Theme.bg : Theme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(on ? tint : Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).strokeBorder(on ? tint : Theme.strokeStrong, lineWidth: 1.5))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// «Completa il profilo» da Me (11.8): le stesse pagine, solo per quello che manca.
struct ProfileSetupView: View {
    let steps: [ProfileStep]
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var draft: ProfileDraft

    init(steps: [ProfileStep], draft: ProfileDraft) {
        self.steps = steps
        _draft = State(initialValue: draft)
    }

    var body: some View {
        let step = steps[min(index, steps.count - 1)]
        NavigationStack {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text(step.title).font(Theme.Text.display).accessibilityAddTraits(.isHeader)
                Text(step.subtitle).font(Theme.Text.subhead).foregroundStyle(Theme.textSecondary)
                ProfilePageControl(step: step, draft: $draft, onPick: next)
                    .padding(.top, Theme.Space.l)
                Spacer()
                if step != .sex {
                    Button("Continua") { draft.save(step, settings: settings, context: context); next() }
                        .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                }
                if step != .units {
                    Button("Salta") { next() }.buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(Theme.Space.xl)
            .screenBackground(settings.accentColor)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Chiudi") { dismiss() } }
                ToolbarItem(placement: .principal) {
                    Text("Pagina \(index + 1) di \(steps.count)").font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    private func next() {
        if index + 1 < steps.count { index += 1 } else { dismiss() }
    }
}
