import SwiftUI
import SwiftData

/// Inserimento di una pesata.
struct BodyWeightSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    let lastWeight: Double?
    /// Se c'è, la sheet corregge (o cancella) questa pesata invece di crearne una.
    var entry: BodyWeightEntry?

    @State private var weight: Double = 75
    @State private var date = Date()
    @State private var didPrefill = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    GlassCard(padding: 18, tint: settings.accentColor) {
                        VStack(spacing: 18) {
                            SectionHeader(title: "Peso")
                            WeightStepper(
                                kilograms: $weight,
                                step: 0,
                                unit: settings.unit,
                                tint: settings.accentColor,
                                nativeStep: settings.unit.bodyWeightStep
                            )
                        }
                    }

                    GlassCard {
                        DatePicker("Data", selection: $date, in: ...Date(), displayedComponents: .date)
                            .font(Theme.rounded(14, .medium))
                    }

                    if settings.healthSyncEnabled, entry == nil {
                        Text("La pesata verrà scritta anche in Salute.")
                            .font(Theme.rounded(11, .medium))
                            .foregroundStyle(Theme.textTertiary)
                    }

                    if let entry {
                        Button(role: .destructive) {
                            context.delete(entry)
                            try? context.save()
                            Haptics.warning()
                            dismiss()
                        } label: {
                            Label("Cancella pesata", systemImage: "trash")
                                .font(Theme.rounded(14, .semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.negative)
                        .padding(.top, Theme.Space.s)
                    }
                }
                .padding(.horizontal, Theme.Space.l)
                .padding(.bottom, Theme.Space.xl)
            }
            .screenBackground(settings.accentColor)
            .navigationTitle(entry == nil ? "Pesata" : "Modifica pesata")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Salva") { save() }
                        .font(Theme.rounded(16, .bold))
                        // i limiti del server: 20-400 kg (fuori, la pesata verrebbe scartata)
                        .disabled(!(20...400).contains(weight))
                }
            }
            .onAppear {
                guard !didPrefill else { return }
                didPrefill = true
                if let lastWeight { weight = lastWeight }
                if let entry { date = entry.date }
            }
        }
    }

    private func save() {
        if let entry {
            entry.weight = weight
            entry.date = date
            try? context.save()
            Haptics.commit()
            dismiss()
            return
        }
        let entry = BodyWeightEntry(weight: weight, date: date)
        context.insert(entry)
        try? context.save()

        if settings.healthSyncEnabled {
            let kilograms = weight
            let when = date
            Task { try? await HealthService.saveBodyWeight(kilograms, date: when) }
        }

        Haptics.commit()
        dismiss()
    }
}
