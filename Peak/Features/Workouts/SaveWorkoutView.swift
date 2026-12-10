import SwiftUI
import SwiftData

/// «Modifica i dettagli» di un allenamento concluso, come `SaveWorkout.svelte`: nome, descrizione, inizio e durata, fino a 3 foto, chi lo vede.
/// Appena finito, «Termina» chiude e salva da solo e nome e foto si cambiano nel riepilogo (`WorkoutSummaryView`).
struct SaveWorkoutView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    let workout: Workout
    var onSaved: () -> Void = {}

    private enum Touched { case start, duration }
    @State private var name: String
    @State private var note: String
    @State private var photos: [String]
    @State private var friends: Bool
    @State private var start: Date
    @State private var hours: Int
    @State private var minutes: Int
    @State private var touched: Touched?

    init(workout: Workout, onSaved: @escaping () -> Void = {}) {
        self.workout = workout
        self.onSaved = onSaved
        let seconds = workout.seconds()
        _name = State(initialValue: workout.name)
        _note = State(initialValue: workout.note)
        _photos = State(initialValue: workout.photoShas)
        _friends = State(initialValue: workout.visibilityRaw == "friends")
        _start = State(initialValue: workout.date)
        _hours = State(initialValue: min(48, seconds / 3600))
        _minutes = State(initialValue: (seconds % 3600) / 60)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.Space.m) {
                    GlassCard {
                        VStack(alignment: .leading, spacing: Theme.Space.m) {
                            TextField(text: $name) { Text(verbatim: Fmt.dateTime(workout.date)) }
                                .font(Theme.Text.headline).textInputAutocapitalization(.sentences).submitLabel(.done).accessibilityLabel("Nome")
                                .onChange(of: name) { if name.count > 80 { name = String(name.prefix(80)) } }
                            Divider()
                            TextField("Com'è andata?", text: $note, axis: .vertical)
                                .font(Theme.Text.body).lineLimit(2...8).accessibilityLabel("Descrizione")
                                .onChange(of: note) { if note.count > 2000 { note = String(note.prefix(2000)) } }
                        }
                    }
                    GlassCard {
                        HStack(spacing: Theme.Space.xl) {
                            MiniStat(value: Fmt.volume(workout.totalVolume, unit: settings.unit), label: "volume")
                            MiniStat(value: "\(workout.workingSetCount)", label: "serie")
                        }
                    }
                    GlassCard {
                        VStack(alignment: .leading, spacing: Theme.Space.s) {
                            DatePicker(selection: $start, in: ...Date.now) { Text("Inizio") }.onChange(of: start) { touched = .start }
                            Stepper(value: $hours, in: 0...48) { Text(verbatim: "\("Durata".tr): \(hours) h").monospacedDigit() }.onChange(of: hours) { touched = .duration }
                            Stepper(value: $minutes, in: 0...59) { Text(verbatim: "\(minutes) min").monospacedDigit() }.onChange(of: minutes) { touched = .duration }
                        }
                        .font(Theme.Text.subhead)
                        .tint(settings.accentColor)
                    }
                    StatsSection(title: "Foto") { WorkoutPhotosRow(photos: photos) { photos = $0 } }
                    StatsSection(title: "Chi può vederlo") {
                        Picker("Chi può vederlo", selection: $friends) {
                            Text("Solo io").tag(false)
                            Text("Amici").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                }
                .padding(Theme.Space.l)
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground(settings.accentColor)
            .navigationTitle("Dettagli dell'allenamento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button("Salva", action: save).fontWeight(.bold) }
            }
        }
        .interactiveDismissDisabled()
    }

    private func save() {
        let before = Set(workout.photoShas)
        let details = WorkoutService.Details(
            name: name, note: note, photos: photos, friends: friends,
            date: touched == .start ? start : nil, seconds: touched == .duration ? hours * 3600 + minutes * 60 : nil)
        WorkoutService.apply(details, to: workout)
        try? context.save()
        Haptics.commit()
        for sha in before.subtracting(photos) { ProgressPhotoActions.dropIfUnused(sha, in: context) }
        dismiss()
        onSaved()
    }
}
