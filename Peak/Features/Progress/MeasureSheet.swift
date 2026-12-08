import SwiftUI
import SwiftData
import PhotosUI

/// Aggiungere o correggere una voce delle misure (HEVY 5.1), come `MeasureSheet.svelte`. Tutto facoltativo: un campo vuoto non è
/// misurato e mostra in grigio l'ultimo valore inserito. Si scrive nell'unità scelta; nei dati restano cm, kg e %.
/// Il peso corporeo non sta nella voce: si aggiunge a `BodyWeightEntry` (solo per le voci nuove).
struct MeasureSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    /// nil = voce nuova.
    let entry: BodyMeasurement?

    @Query(sort: \BodyMeasurement.date) private var all: [BodyMeasurement]
    @Query(sort: \BodyWeightEntry.date) private var weighIns: [BodyWeightEntry]

    @State private var text: [String: String] = [:]
    @State private var initial: [String: String] = [:]
    @State private var weight = ""
    @State private var note = ""
    @State private var day = Date()
    @State private var photo = ""
    /// Scelta in questa finestra: se non si salva, la copia sul telefono va tolta.
    @State private var fresh: String?
    @State private var preview: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var showingCamera = false
    @State private var showingDelete = false
    @State private var didLoad = false

    private var lengthUnit: Measurements.LengthUnit { settings.lengthUnit }
    private var last: [String: Double] { Measurements.lastValues(all.map(\.entry)) }

    private func unitText(_ f: String) -> String { f == "bodyFat" ? "%" : (f == "leanMass" ? settings.unit.symbol : lengthUnit.rawValue) }

    private func show(_ f: String, _ v: Double) -> String {
        let n = f == "bodyFat" ? v : (f == "leanMass" ? (settings.unit.fromKilograms(v) * 10).rounded() / 10 : Measurements.lengthShown(v, lengthUnit))
        return n.formatted(.number.precision(.fractionLength(0...2)))
    }

    /// nil = vuoto, .some(nil) = non valido.
    private func parse(_ s: String) -> Double?? {
        let v = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        if v.isEmpty { return .none }
        guard let n = Double(v), n.isFinite else { return .some(nil) }
        return .some(n)
    }

    /// Il valore nei dati (cm, kg, %): nil = vuoto, .some(nil) = fuori dai limiti.
    private func stored(_ f: String, _ s: String) -> Double?? {
        guard let parsed = parse(s) else { return .none }
        guard let n = parsed else { return .some(nil) }
        let v = f == "bodyFat" ? n : (f == "leanMass" ? settings.unit.toKilograms(n) : Measurements.lengthToCm(n, lengthUnit))
        let (lo, hi): (Double, Double) = f == "bodyFat" ? (0, 80) : (f == "leanMass" ? (1, 400) : (5, 300))
        return v >= lo && v <= hi ? .some(v) : .some(nil)
    }

    private func isBad(_ f: String) -> Bool { if case .some(.none) = stored(f, text[f] ?? "") { return true }; return false }

    private var weightKg: Double?? {
        guard let parsed = parse(weight) else { return .none }
        guard let n = parsed else { return .some(nil) }
        let kg = settings.unit.toKilograms(n)
        return kg >= 20 && kg <= 400 ? .some(kg) : .some(nil)
    }
    private var weightBad: Bool { if case .some(.none) = weightKg { return true }; return false }
    private var anyBad: Bool { Measurements.valueFields.contains(where: isBad) || weightBad }

    /// La voce che si scrive: quella che si corregge o, per una voce nuova, quella già presente in quel giorno (una per data).
    private var base: BodyMeasurement? { entry ?? all.first { Calendar.current.isDate($0.date, inSameDayAs: day) } }
    private var sameDay: BodyMeasurement? { entry == nil ? base : nil }

    /// I valori digitati sopra quelli della voce: solo i campi cambiati rispetto al testo iniziale si convertono (rileggere «in» non
    /// sposta i cm salvati). Un campo svuotato in una correzione si toglie; in una voce nuova, vuoto vuol dire «non toccare».
    private func values() -> [String: Double] {
        var out = base?.values ?? [:]
        for f in Measurements.valueFields {
            if entry != nil, text[f] == initial[f] { continue }
            switch stored(f, text[f] ?? "") {
            case .none: if entry != nil { out[f] = nil }
            case .some(.some(let v)): out[f] = v
            case .some(.none): break
            }
        }
        return out
    }

    /// Nota e foto: vuote in una voce nuova non cancellano quelle già presenti quel giorno.
    private var resultNote: String {
        let n = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty && entry == nil ? (base?.note ?? "") : n
    }
    private var resultPhoto: String { photo.isEmpty && entry == nil ? (base?.photoSha ?? "") : photo }

    private var canSave: Bool {
        guard !anyBad else { return false }
        if case .some(.some) = weightKg { return true }
        return Measurements.hasContent(values: values(), photo: resultPhoto, note: resultNote)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.Space.m) {
                    GlassCard {
                        VStack(alignment: .leading, spacing: Theme.Space.m) {
                            DatePicker("Data", selection: $day, in: ...Date(), displayedComponents: .date).font(Theme.Text.subhead)
                            if sameDay != nil {
                                Text("C'è già una voce di questo giorno: i campi che compili la aggiornano.").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                            }
                            if entry == nil { field(label: "Peso", unit: settings.unit.symbol, text: $weight, hint: weighIns.last.map { show("leanMass", $0.weight) } ?? "", bad: weightBad) }
                            HStack(alignment: .top, spacing: Theme.Space.s) {
                                fieldFor("bodyFat")
                                fieldFor("leanMass")
                            }
                        }
                    }
                    GlassCard {
                        VStack(alignment: .leading, spacing: Theme.Space.m) {
                            SectionHeader(title: "Circonferenze")
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.s), GridItem(.flexible())], alignment: .leading, spacing: Theme.Space.s) {
                                ForEach(MeasureNames.singles, id: \.self) { fieldFor($0) }
                            }
                            ForEach(MeasureNames.pairs, id: \.left) { p in
                                VStack(alignment: .leading, spacing: Theme.Space.s) {
                                    Text(verbatim: p.name.tr).font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                                    HStack(alignment: .top, spacing: Theme.Space.s) {
                                        field(label: "Sinistro", unit: unitText(p.left), text: binding(p.left), hint: hint(p.left), bad: isBad(p.left))
                                        field(label: "Destro", unit: unitText(p.right), text: binding(p.right), hint: hint(p.right), bad: isBad(p.right))
                                    }
                                }
                                .accessibilityElement(children: .contain)
                                .accessibilityLabel(p.name.tr)
                            }
                            if anyBad {
                                Text("Un valore è fuori dai limiti: controlla i campi in rosso.").font(Theme.Text.caption).foregroundStyle(Theme.negative)
                            }
                        }
                    }
                    GlassCard {
                        VStack(alignment: .leading, spacing: Theme.Space.s) {
                            SectionHeader(title: "Nota")
                            TextField("Nota", text: $note, axis: .vertical).lineLimit(2...4).font(Theme.Text.body)
                                .onChange(of: note) { _, v in if v.count > 500 { note = String(v.prefix(500)) } }
                        }
                    }
                    photoCard
                    if entry != nil {
                        Button(role: .destructive) { showingDelete = true } label: {
                            Label("Elimina voce", systemImage: "trash").font(Theme.Text.subhead).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.plain).foregroundStyle(Theme.negative)
                    }
                }
                .padding(.horizontal, Theme.Space.l)
                .padding(.bottom, Theme.Space.xl)
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground(settings.accentColor)
            .navigationTitle(entry == nil ? "Aggiungi misure" : "Modifica misure")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Annulla") { close() } }
                ToolbarItem(placement: .topBarTrailing) { Button("Salva") { save() }.font(Theme.Text.headline).disabled(!canSave) }
            }
            .confirmationDialog("Eliminare questa voce? Anche la sua foto.", isPresented: $showingDelete, titleVisibility: .visible) {
                Button("Elimina", role: .destructive) {
                    if let entry { ProgressPhotoActions.delete(entry, in: context) }
                    fresh = nil
                    dismiss()
                }
            }
            .fullScreenCover(isPresented: $showingCamera) { CameraPicker { choose($0) }.ignoresSafeArea() }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { choose(image) }
                    pickerItem = nil
                }
            }
            .onAppear(perform: load)
        }
        .interactiveDismissDisabled(fresh != nil)
    }

    // MARK: Campi

    private func binding(_ f: String) -> Binding<String> { Binding(get: { text[f] ?? "" }, set: { text[f] = $0 }) }
    private func hint(_ f: String) -> String { last[f].map { show(f, $0) } ?? "" }
    private func fieldFor(_ f: String) -> some View { field(label: MeasureNames.name(f), unit: unitText(f), text: binding(f), hint: hint(f), bad: isBad(f)) }

    private func field(label: String, unit: String, text: Binding<String>, hint: String, bad: Bool) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(verbatim: "\(label.tr) \(unit)").font(Theme.Text.caption).foregroundStyle(Theme.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
            TextField(hint, text: text)
                .keyboardType(.decimalPad).font(Theme.Text.body).monospacedDigit()
                .padding(Theme.Space.m)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).strokeBorder(bad ? Theme.negative : Theme.stroke))
                .accessibilityLabel(Text(verbatim: "\(label.tr) \(unit)"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Foto

    private var photoCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionHeader(title: "Foto")
                HStack(alignment: .top, spacing: Theme.Space.m) {
                    Group {
                        if let preview { Image(uiImage: preview).resizable().scaledToFill() } else { Image(systemName: "camera").foregroundStyle(Theme.textTertiary) }
                    }
                    .frame(width: 120, height: 160)
                    .background(Theme.card)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).strokeBorder(Theme.stroke))
                    .accessibilityLabel(photo.isEmpty ? "Nessuna foto".tr : "Foto dei progressi".tr)
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        if CameraPicker.isAvailable {
                            Button { showingCamera = true } label: { Label("Scatta", systemImage: "camera.fill").font(Theme.Text.subhead) }
                                .buttonStyle(.plain).foregroundStyle(settings.accentColor).frame(minHeight: 44)
                        }
                        let tint = settings.accentColor
                        PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                            Label("Dalla libreria", systemImage: "photo.on.rectangle").font(Theme.Text.subhead).foregroundStyle(tint)
                        }
                        .frame(minHeight: 44)
                        if !photo.isEmpty {
                            Button { removePhoto() } label: { Label("Rimuovi", systemImage: "trash").font(Theme.Text.subhead) }
                                .buttonStyle(.plain).foregroundStyle(Theme.negative).frame(minHeight: 44)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func choose(_ image: UIImage) {
        if let fresh { ProgressPhotoActions.dropIfUnused(fresh, in: context) }
        guard let sha = ProgressPhotos.save(image) else { return }
        fresh = sha; photo = sha; preview = ProgressPhotos.image(sha)
        Haptics.commit()
    }

    private func removePhoto() {
        if let fresh { ProgressPhotoActions.dropIfUnused(fresh, in: context) }
        fresh = nil; photo = ""; preview = nil
    }

    // MARK: Azioni

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        var t: [String: String] = [:]
        if let entry {
            for f in Measurements.valueFields { if let v = entry[f] { t[f] = show(f, v) } }
            note = entry.note; day = entry.date; photo = entry.photoSha
            preview = ProgressPhotos.image(photo)
        }
        text = t; initial = t
    }

    /// Chiude senza salvare: la foto scelta qui, che nessuna voce richiama, va tolta.
    private func close() {
        if let fresh { ProgressPhotoActions.dropIfUnused(fresh, in: context) }
        dismiss()
    }

    private func save() {
        if case .some(.some(let kg)) = weightKg {
            context.insert(BodyWeightEntry(weight: kg, date: day))
            if settings.healthSyncEnabled { let when = day; Task { try? await HealthService.saveBodyWeight(kg, date: when) } }
        }
        let vals = values(), note = resultNote, photo = resultPhoto
        let target = base
        let previousPhoto = target?.photoSha ?? ""
        var kept = ""
        if Measurements.hasContent(values: vals, photo: photo, note: note) {
            let t = target ?? { let new = BodyMeasurement(date: day); context.insert(new); return new }()
            for f in Measurements.valueFields { t[f] = vals[f] }
            t.note = note
            t.photoSha = photo
            if entry != nil, !Calendar.current.isDate(t.date, inSameDayAs: day) { t.date = day }
            kept = t.photoSha
        } else if let target {
            context.delete(target)
        }
        try? context.save()
        if previousPhoto != kept { ProgressPhotoActions.dropIfUnused(previousPhoto, in: context) }
        fresh = nil
        Haptics.commit()
        dismiss()
    }
}
