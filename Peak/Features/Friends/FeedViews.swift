import SwiftUI
import SwiftData

/// Un allenamento di un amico (o tuo, dalle notifiche) da aprire: chi e quale.
struct WorkoutRef: Hashable {
    let owner: Int
    let uuid: String
}

private func whenText(_ d: Date) -> String { "\(Fmt.relativeDay(d)) · \(d.formatted(date: .omitted, time: .shortened))" }

/// I tre numeri di un allenamento: durata, volume, serie.
private struct FeedNumbers: View {
    @Environment(AppSettings.self) private var settings
    let seconds: Int
    let volume: Double
    let sets: Int

    var body: some View {
        HStack(spacing: Theme.Space.xl) {
            cell("Durata", seconds > 0 ? Fmt.duration(seconds: seconds) : "–")
            cell("Volume", volume > 0 ? Fmt.volume(volume, unit: settings.unit) : "–")
            cell("Serie", "\(sets)")
        }
    }

    private func cell(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).mutedCaption()
            Text(verbatim: value).font(Theme.Text.subhead.weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Una foto di un allenamento condiviso: si scarica con l'accesso dell'account, non è un indirizzo pubblico.
struct FeedPhoto: View {
    let owner: Int
    let uuid: String
    let sha: String
    @State private var image: UIImage?

    var body: some View {
        Rectangle().fill(Theme.cardStrong)
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } }
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous))
            .task(id: sha) {
                guard image == nil, let api = SyncService.shared.peakAPI,
                      let data = try? await api.friendPhoto(owner: owner, uuid: uuid, sha: sha) else { return }
                image = UIImage(data: data)
            }
            .accessibilityLabel("Foto dell'allenamento")
    }
}

/// Mi piace subito, poi si allinea alla risposta; se non va torna com'era. Come `setLike` del web.
@MainActor
private func toggleLike(owner: Int, uuid: String, likes: Likes, apply: (Likes) -> Void) async -> Bool {
    let on = !likes.me
    apply(Likes(n: max(0, likes.n + (on ? 1 : -1)), me: on))
    Haptics.tap()
    guard let api = SyncService.shared.peakAPI, let fresh = try? await api.setLike(owner: owner, uuid: uuid, on: on) else { apply(likes); return false }
    apply(fresh)
    return true
}

// MARK: - Il feed

/// Una voce del feed: chi, quando, i numeri, i primi esercizi, le foto; sotto mi piace e commenti. Come `FeedCard.svelte`.
struct FeedCard: View {
    @Environment(AppSettings.self) private var settings
    let item: FeedItem
    let openPerson: () -> Void
    let open: () -> Void
    let comment: () -> Void
    @State private var failed = false

    private var who: String { item.owner.name.isEmpty ? item.owner.username : item.owner.name }

    var body: some View {
        GlassCard(padding: Theme.Space.m) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Button(action: openPerson) {
                    HStack(spacing: Theme.Space.m) {
                        Text(verbatim: String(who.prefix(1)).uppercased()).font(Theme.Text.headline).foregroundStyle(settings.accentColor)
                            .frame(width: 40, height: 40).background(settings.accentColor.opacity(0.16), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: who).font(Theme.Text.subhead.weight(.bold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                            Text(verbatim: whenText(item.ended)).mutedCaption()
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button(action: open) {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        Text(verbatim: item.name).font(Theme.Text.title).foregroundStyle(Theme.textPrimary).multilineTextAlignment(.leading)
                        if let note = item.note, !note.isEmpty {
                            Text(verbatim: note).font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary).lineLimit(4).multilineTextAlignment(.leading)
                        }
                        FeedNumbers(seconds: item.seconds, volume: item.volume, sets: item.sets)
                        if !item.exercises.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(Array(item.exercises.enumerated()), id: \.offset) { _, e in
                                    Text(verbatim: Catalog.entry(id: e.catalog)?.name ?? e.name).lineLimit(1)
                                }
                                if item.more > 0 { Text(verbatim: String(format: "e altri %@".tr, "\(item.more)")).foregroundStyle(Theme.textTertiary) }
                            }
                            .font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                        }
                        if !item.photos.isEmpty {
                            HStack(spacing: Theme.Space.xs) {
                                ForEach(item.photos.prefix(3), id: \.self) { sha in
                                    FeedPhoto(owner: item.owner.id, uuid: item.uuid, sha: sha).aspectRatio(item.photos.count == 1 ? 4 / 3 : 1, contentMode: .fit)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Divider().overlay(Theme.stroke)
                HStack(spacing: Theme.Space.s) {
                    Button {
                        Task {
                            let ok = await toggleLike(owner: item.owner.id, uuid: item.uuid, likes: item.likes) { SocialStore.shared.update(item.id, likes: $0) }
                            failed = !ok
                        }
                    } label: {
                        Label { Text(verbatim: "\(item.likes.n)").monospacedDigit() } icon: { Image(systemName: item.likes.me ? "heart.fill" : "heart") }
                            .foregroundStyle(item.likes.me ? settings.accentColor : Theme.textSecondary)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Mi piace")
                    .accessibilityAddTraits(item.likes.me ? .isSelected : [])
                    Button(action: comment) {
                        Label { Text(verbatim: "\(item.commentCount)").monospacedDigit() } icon: { Image(systemName: "bubble.left") }
                            .foregroundStyle(Theme.textSecondary)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(Text(verbatim: (item.commentCount == 1 ? "1 commento" : "\(item.commentCount) commenti").tr))
                    Spacer()
                }
                .buttonStyle(.plain)
                .font(Theme.Text.subhead)
            }
        }
        .alert("Non è andata: riprova.", isPresented: $failed) { Button("Ok", role: .cancel) {} }
    }
}

// MARK: - Commenti

/// I commenti di un allenamento (dal più vecchio) e la riga per scriverne uno. Come `Comments.svelte`.
struct CommentsList: View {
    @Environment(AppSettings.self) private var settings
    let owner: Int
    let uuid: String
    @Binding var comments: [FeedComment]
    let changed: (Int) -> Void
    @State private var text = ""
    @State private var busy = false
    @State private var error: String?
    @State private var deleting: FeedComment?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if comments.isEmpty {
                Text("Ancora nessun commento.").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary).frame(maxWidth: .infinity)
            }
            ForEach(comments) { c in
                HStack(alignment: .top, spacing: Theme.Space.s) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: Theme.Space.s) {
                            Text(verbatim: c.user.name.isEmpty ? c.user.username : c.user.name).font(Theme.Text.subhead.weight(.bold)).lineLimit(1)
                            Text(verbatim: whenText(c.when)).mutedCaption()
                        }
                        Text(verbatim: c.text).font(Theme.Text.body).foregroundStyle(Theme.textPrimary)
                    }
                    Spacer(minLength: 0)
                    if c.canDelete {
                        Button { deleting = c } label: { Image(systemName: "trash").frame(minWidth: 44, minHeight: 44) }
                            .buttonStyle(.plain).foregroundStyle(Theme.textTertiary)
                            .accessibilityLabel("Elimina il commento")
                    }
                }
            }
            HStack(alignment: .bottom, spacing: Theme.Space.s) {
                TextField("Scrivi un commento", text: $text, axis: .vertical)
                    .lineLimit(1...4)
                    .padding(Theme.Space.s)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous))
                    .onChange(of: text) { _, v in if v.count > 500 { text = String(v.prefix(500)) } }
                Button("Invia") { Task { await send() } }
                    .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor, fullWidth: false, compact: true))
                    .fixedSize()
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || busy)
            }
        }
        .alert(error ?? "", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("Ok", role: .cancel) {} }
        .confirmationDialog("Eliminare questo commento?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Elimina", role: .destructive) { if let c = deleting { Task { await remove(c) } } }
            Button("Annulla", role: .cancel) {}
        }
    }

    private func send() async {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, !busy, let api = SyncService.shared.peakAPI else { return }
        busy = true
        defer { busy = false }
        do {
            let c = try await api.addComment(owner: owner, uuid: uuid, text: body)
            text = ""
            comments.append(c)
            changed(comments.count)
            Haptics.tap()
        } catch PeakAPIError.offline {
            error = "Serve la connessione.".tr
        } catch PeakAPIError.server(429), PeakAPIError.accountNotEmpty {
            error = "Troppi commenti: riprova fra poco.".tr // 429 e 409: troppi commenti
        } catch {
            self.error = "Non è andata: riprova.".tr
        }
    }

    private func remove(_ c: FeedComment) async {
        guard let api = SyncService.shared.peakAPI, (try? await api.deleteComment(owner: owner, uuid: uuid, id: c.id)) != nil else {
            error = "Non è andata: riprova.".tr
            return
        }
        comments.removeAll { $0.id == c.id }
        changed(comments.count)
    }
}

/// I commenti di una voce del feed: si leggono all'apertura (il feed porta solo il conto). Come `CommentsSheet.svelte`.
struct CommentsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    let item: FeedItem
    @State private var comments: [FeedComment]?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                Group {
                    if comments != nil {
                        CommentsList(owner: item.owner.id, uuid: item.uuid, comments: Binding(get: { comments ?? [] }, set: { comments = $0 })) {
                            SocialStore.shared.update(item.id, comments: $0)
                        }
                    } else if failed {
                        Text("Non riesco a caricare i commenti.").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary).frame(maxWidth: .infinity)
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .padding(Theme.Space.l)
            }
            .screenBackground(settings.accentColor)
            .navigationTitle("Commenti")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Chiudi") { dismiss() } } }
            .task {
                do { comments = try await SyncService.shared.peakAPI?.friendWorkout(owner: item.owner.id, uuid: item.uuid).comments } catch { failed = true }
                if comments == nil { failed = true }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Allenamento di un amico (9.3)

/// Un allenamento che un amico ha scelto di mostrare (o uno tuo, dalle notifiche): numeri, foto, esercizi, record, muscoli,
/// mi piace e commenti, «Salva come scheda». Come `FriendWorkout.svelte`.
struct FriendWorkoutView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    let ref: WorkoutRef
    @State private var d: FriendWorkout?
    @State private var failed = false
    @State private var saved = 0
    @State private var likeFailed = false
    @State private var photo: String?
    private struct PhotoID: Identifiable { let id: String }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                if let d { content(d) } else if failed {
                    Text("Questo allenamento non c'è più o non è visibile.").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                        .frame(maxWidth: .infinity).padding(.top, Theme.Space.xl)
                } else {
                    ProgressView().tint(settings.accentColor).frame(maxWidth: .infinity).padding(.top, Theme.Space.xxl)
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
        .screenBackground(settings.accentColor)
        .navigationTitle(Text(verbatim: d.map { $0.owner.name.isEmpty ? $0.owner.username : $0.owner.name } ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do { d = try await SyncService.shared.peakAPI?.friendWorkout(owner: ref.owner, uuid: ref.uuid) } catch { failed = true }
            if d == nil { failed = true }
        }
        .celebrationToast("Salvato fra le tue schede.".tr, symbol: "checkmark", trigger: saved)
        .alert("Non è andata: riprova.", isPresented: $likeFailed) { Button("Ok", role: .cancel) {} }
        .sheet(item: Binding(get: { photo.map(PhotoID.init) }, set: { photo = $0?.id })) { p in
            FeedPhoto(owner: ref.owner, uuid: ref.uuid, sha: p.id).aspectRatio(contentMode: .fit).padding(Theme.Space.l)
                .presentationDetents([.large])
        }
    }

    @ViewBuilder
    private func content(_ d: FriendWorkout) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: d.name).font(Theme.Text.title)
                    Text(verbatim: whenText(d.ended)).mutedCaption()
                }
                if let note = d.note, !note.isEmpty { Text(verbatim: note).font(Theme.Text.body).foregroundStyle(Theme.textSecondary) }
                FeedNumbers(seconds: d.seconds, volume: d.volume, sets: d.sets)
                if !d.photos.isEmpty {
                    HStack(spacing: Theme.Space.xs) {
                        ForEach(d.photos, id: \.self) { sha in
                            Button { photo = sha } label: { FeedPhoto(owner: ref.owner, uuid: ref.uuid, sha: sha).aspectRatio(1, contentMode: .fit) }
                                .buttonStyle(.plain).accessibilityLabel("Apri la foto")
                        }
                    }
                }
            }
        }
        .appear(0)

        Button {
            Programs.copyShared(name: d.copy.name, rows: d.copy.rows, context: context, settings: settings)
            Haptics.success()
            saved += 1
        } label: { Label("Salva come scheda", systemImage: "plus") }
            .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
            .disabled(d.copy.rows.isEmpty)

        if !d.records.isEmpty {
            SectionHeader(title: "Record")
            GlassCard(padding: Theme.Space.m) {
                VStack(spacing: Theme.Space.s) {
                    ForEach(Array(d.records.enumerated()), id: \.offset) { _, r in
                        let ex = d.exercises.first { $0.catalog == r.catalog }
                        HStack(spacing: Theme.Space.m) {
                            Image(systemName: "trophy.fill").foregroundStyle(Theme.gold)
                            Text(verbatim: Catalog.entry(id: r.catalog)?.name ?? r.name).font(Theme.Text.subhead.weight(.bold)).lineLimit(1)
                            Spacer(minLength: Theme.Space.s)
                            Text(verbatim: line(ex, weight: r.weight, reps: r.reps, seconds: r.seconds, distance: r.distance, singleArm: false))
                                .font(Theme.Text.footnote.monospacedDigit())
                        }
                    }
                }
            }
        }

        SectionHeader(title: "Esercizi")
        ForEach(Array(d.exercises.enumerated()), id: \.offset) { _, e in
            let group = MuscleGroup(rawValue: e.group) ?? .petto
            GlassCard(padding: Theme.Space.m) {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(verbatim: Catalog.entry(id: e.catalog)?.name ?? e.name).font(Theme.Text.subhead.weight(.bold)).foregroundStyle(group.tint)
                    ForEach(Array(e.sets.enumerated()), id: \.offset) { i, s in
                        HStack(spacing: Theme.Space.s) {
                            Text(verbatim: "\(i + 1)").foregroundStyle(Theme.textTertiary).frame(width: 20, alignment: .leading)
                            Text(verbatim: (s.warmup == true ? "Riscaldamento".tr + " · " : "")
                                 + line(e, weight: s.weight, reps: s.reps, seconds: s.seconds, distance: s.distance, singleArm: s.singleArm == true))
                                .foregroundStyle(s.warmup == true ? Theme.textTertiary : Theme.textPrimary)
                            Spacer(minLength: 0)
                            if s.record == true { Image(systemName: "trophy.fill").foregroundStyle(Theme.gold).accessibilityLabel("Record") }
                        }
                        .font(Theme.Text.footnote.monospacedDigit())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        if d.groups.values.contains(where: { $0 > 0 }) {
            SectionHeader(title: "Muscoli")
            GlassCard {
                RadarChart(axes: MuscleGroup.allCases.map { $0.title.tr }, current: MuscleGroup.allCases.map { d.groups[$0.rawValue] ?? 0 },
                           colors: MuscleGroup.allCases.map(\.tint), tint: settings.accentColor, summary: "Serie per gruppo muscolare".tr)
                    .frame(height: 240)
            }
        }

        SectionHeader(title: "Mi piace e commenti")
        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                HStack {
                    Button {
                        Task {
                            let ok = await toggleLike(owner: d.owner.id, uuid: d.uuid, likes: d.likes) { l in
                                self.d?.likes = l
                                SocialStore.shared.update("\(d.owner.id)-\(d.uuid)", likes: l)
                            }
                            likeFailed = !ok
                        }
                    } label: {
                        Label(d.likes.me ? "Non mi piace più" : "Mi piace", systemImage: d.likes.me ? "heart.fill" : "heart")
                            .foregroundStyle(d.likes.me ? settings.accentColor : Theme.textSecondary)
                    }
                    .buttonStyle(SecondaryButtonStyle(fullWidth: false))
                    .fixedSize()
                    Spacer()
                    Text(verbatim: (d.likes.n == 1 ? "1 mi piace" : "\(d.likes.n) mi piace").tr).mutedCaption(Theme.Text.footnote)
                }
                if !d.recentLikes.isEmpty {
                    let more = d.likes.n - d.recentLikes.count
                    Text(verbatim: d.recentLikes.map(\.shown).joined(separator: ", ") + (more > 0 ? " " + String(format: "e altri %@".tr, "\(more)") : ""))
                        .mutedCaption(Theme.Text.footnote)
                }
                CommentsList(owner: d.owner.id, uuid: d.uuid, comments: Binding(get: { self.d?.comments ?? [] }, set: { self.d?.comments = $0 })) { n in
                    self.d?.commentCount = n
                    SocialStore.shared.update("\(d.owner.id)-\(d.uuid)", comments: n)
                }
            }
        }
    }

    private func line(_ e: FriendWorkout.Exercise?, weight: Double, reps: Int, seconds: Int?, distance: Double?, singleArm: Bool) -> String {
        guard let e else { return Fmt.setLine(weight: weight, reps: reps, unit: settings.unit) }
        return ExerciseText.set(Measure(raw: e.measure), group: MuscleGroup(rawValue: e.group) ?? .petto, weight: weight, reps: reps,
                                seconds: seconds, distance: distance, singleArm: singleArm, unit: settings.unit)
    }
}

// MARK: - Notifiche (9.2)

/// I mi piace e i commenti sui tuoi allenamenti arrivati dopo l'ultima lettura, uno per allenamento. Come `Notifications.svelte`.
/// Gli avvisi sul telefono a schermo bloccato ci sono solo sul web (notifiche push del browser).
struct NoticesView: View {
    @Environment(AppSettings.self) private var settings
    let open: (WorkoutRef) -> Void
    @State private var list: [FeedNotice]?
    @State private var failed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                if let list {
                    if list.isEmpty {
                        Text("Nessuna novità sui tuoi allenamenti.").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                            .frame(maxWidth: .infinity).padding(.top, Theme.Space.xl)
                    } else {
                        ForEach(list) { n in
                            Button { open(WorkoutRef(owner: n.owner, uuid: n.workout)) } label: { row(n) }.buttonStyle(PressStyle())
                        }
                        Button { Task { await read() } } label: { Label("Segna come lette", systemImage: "checkmark") }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                } else {
                    ProgressView().tint(settings.accentColor).frame(maxWidth: .infinity).padding(.top, Theme.Space.xxl)
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
        .screenBackground(settings.accentColor)
        .navigationTitle("Notifiche")
        .navigationBarTitleDisplayMode(.inline)
        .task { list = (try? await SyncService.shared.peakAPI?.notices()) ?? [] }
        .alert("Non è andata: riprova.", isPresented: $failed) { Button("Ok", role: .cancel) {} }
    }

    private func row(_ n: FeedNotice) -> some View {
        let what = [n.likes > 0 ? (n.likes == 1 ? "1 mi piace" : "\(n.likes) mi piace").tr : "",
                    n.comments > 0 ? (n.comments == 1 ? "1 commento" : "\(n.comments) commenti").tr : ""].filter { !$0.isEmpty }.joined(separator: " · ")
        return GlassCard(padding: Theme.Space.m) {
            HStack(spacing: Theme.Space.m) {
                Image(systemName: n.comments > 0 ? "bubble.left.fill" : "heart.fill").foregroundStyle(settings.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: n.people.map(\.shown).joined(separator: ", ")).font(Theme.Text.subhead.weight(.bold)).lineLimit(1)
                    Text(verbatim: "\(what) · \(n.name)").font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary).lineLimit(1)
                    Text(verbatim: whenText(n.when)).mutedCaption()
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func read() async {
        guard let api = SyncService.shared.peakAPI, (try? await api.markNoticesRead()) != nil else { failed = true; return }
        list = []
        SocialStore.shared.noticesRead()
    }
}
