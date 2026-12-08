import SwiftUI
import SwiftData

/// La pagina dopo «Termina» (HEVY 7.1), come `SaveWorkout.svelte`: l'allenamento si chiude solo con «Salva». Per uno già concluso è «Modifica i
/// dettagli». Nome, descrizione, inizio e durata, fino a 3 foto, chi lo vede, Salute e, se la lista è cambiata, se aggiornare il giorno (6.8).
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
    @State private var toHealth = true
    @State private var updateTemplate = false
    @State private var change: (template: WorkoutTemplate, changes: Plan.Changes)?
    /// La prima volta si chiede chi può vedere gli allenamenti; finché non si risponde vale «solo io».
    @State private var asking = false
    @State private var loaded = false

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
                    if workout.isActive, settings.healthSyncEnabled {
                        GlassCard { Toggle("Invia a Salute", isOn: $toHealth).font(Theme.Text.subhead).tint(settings.accentColor) }
                    }
                    if let change {
                        GlassCard {
                            VStack(alignment: .leading, spacing: Theme.Space.s) {
                                Text("Aggiornare il giorno «\(change.template.name)»?").font(Theme.Text.headline)
                                Text(verbatim: Self.line(change.changes)).font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                                Picker("Giorno di partenza", selection: $updateTemplate) {
                                    Text("Tieni l'originale").tag(false)
                                    Text("Aggiorna").tag(true)
                                }
                                .pickerStyle(.segmented)
                            }
                        }
                    }
                    Button("Salva", action: save).buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                }
                .padding(Theme.Space.l)
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground(settings.accentColor)
            .navigationTitle(workout.isActive ? "Salva allenamento" : "Dettagli dell'allenamento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button("Salva", action: save).fontWeight(.bold) }
            }
            .sheet(isPresented: $asking) {
                SessionSheet(title: "Chi può vedere i tuoi allenamenti?", detents: [.medium]) {
                    Text("Lo chiediamo una volta. Il valore vale per quelli nuovi e lo cambi in ogni allenamento; quelli vecchi restano privati.")
                        .font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                    Button { answer(false) } label: { Label("Solo io", systemImage: "person") }.buttonStyle(SecondaryButtonStyle())
                    Button { answer(true) } label: { Label("I miei amici", systemImage: "person.2") }.buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                }
            }
        }
        .interactiveDismissDisabled()
        .onAppear {
            guard workout.isActive, !loaded else { return } // tornando dalla fotocamera non si tocca quello che si è scelto
            loaded = true
            change = WorkoutService.templateChanges(workout, context: context)
            if workout.visibilityRaw == nil, settings.defaultVisibility == "friends" { friends = true }
            // senza account non c'è nessuno a cui farlo vedere
            asking = settings.defaultVisibility.isEmpty && SyncService.shared.isConnected
        }
    }

    private func answer(_ friends: Bool) {
        settings.defaultVisibility = friends ? "friends" : "me"
        self.friends = friends
        asking = false
    }

    /// «Hai aggiunto 2 serie · 1 esercizio in più».
    static func line(_ c: Plan.Changes) -> String {
        [c.extraSets == 1 ? "Hai aggiunto 1 serie" : c.extraSets > 0 ? "Hai aggiunto \(c.extraSets) serie" : "",
         c.added == 1 ? "1 esercizio in più" : c.added > 0 ? "\(c.added) esercizi in più" : "",
         c.removed == 1 ? "1 esercizio in meno" : c.removed > 0 ? "\(c.removed) esercizi in meno" : "",
         c.moved ? "Ordine cambiato" : ""].filter { !$0.isEmpty }.map(\.tr).joined(separator: " · ")
    }

    private func save() {
        let before = Set(workout.photoShas)
        let details = WorkoutService.Details(
            name: name, note: note, photos: photos, friends: friends,
            date: touched == .start ? start : nil, seconds: touched == .duration ? hours * 3600 + minutes * 60 : nil)
        if updateTemplate, let change { WorkoutService.update(change.template, from: workout, context: context) }
        if workout.isActive {
            WorkoutFinisher.shared.finish(workout, context: context, settings: settings, details: details, toHealth: toHealth)
        } else {
            WorkoutService.apply(details, to: workout)
            try? context.save()
            Haptics.commit()
        }
        for sha in before.subtracting(photos) { ProgressPhotoActions.dropIfUnused(sha, in: context) }
        dismiss()
        onSaved()
    }
}
