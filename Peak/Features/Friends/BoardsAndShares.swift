import SwiftUI

/// Le classifiche per esercizio fra te e i tuoi amici (HEVY 9.6): il periodo, l'elenco degli esercizi e per ognuno chi è in testa.
/// Il record si apre sull'allenamento da cui viene, se lo vedi. Come `Leaderboards.svelte`.
struct LeaderboardsView: View {
    @Environment(AppSettings.self) private var settings
    @State private var days = 30
    @State private var items: [BoardItem]?
    @State private var open = ""
    @State private var board: [BoardEntry]?

    private static let periods: [(Int, String)] = [(7, "7 giorni"), (30, "30 giorni"), (90, "90 giorni"), (365, "1 anno"), (0, "Sempre")]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Picker("Periodo", selection: $days) {
                    ForEach(Self.periods, id: \.0) { Text($0.1.tr).tag($0.0) }
                }
                .pickerStyle(.segmented)
                if let items {
                    if SocialStore.shared.friendCount == 0 {
                        empty("Aggiungi un amico per fare le classifiche.")
                    } else if items.isEmpty {
                        empty("Nessun risultato in questo periodo.")
                    } else {
                        ForEach(items) { x in row(x) }
                    }
                } else {
                    ProgressView().tint(settings.accentColor).frame(maxWidth: .infinity).padding(.top, Theme.Space.xl)
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
        .screenBackground(settings.accentColor)
        .navigationTitle("Classifiche")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: days) {
            items = nil
            items = (try? await SyncService.shared.peakAPI?.boards(days: days)) ?? []
        }
        .task(id: "\(days)-\(open)") {
            board = nil
            guard !open.isEmpty else { return }
            board = (try? await SyncService.shared.peakAPI?.board(catalog: open, days: days)) ?? []
        }
    }

    private func empty(_ text: LocalizedStringKey) -> some View {
        Text(text).mutedCaption(Theme.Text.footnote).frame(maxWidth: .infinity).padding(.top, Theme.Space.l)
    }

    private func row(_ x: BoardItem) -> some View {
        GlassCard(padding: Theme.Space.m) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Button { withAnimation(.snappy) { open = open == x.catalog ? "" : x.catalog } } label: {
                    HStack(spacing: Theme.Space.s) {
                        Text(verbatim: Catalog.entry(id: x.catalog)?.name ?? x.name).font(Theme.Text.subhead.weight(.bold)).lineLimit(1)
                        Spacer(minLength: Theme.Space.s)
                        Text(verbatim: (x.participants == 1 ? "1 persona" : "\(x.participants) persone").tr + (x.me ? "" : " · " + "non ci sei".tr)).mutedCaption()
                        Image(systemName: "chevron.right").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                            .rotationEffect(.degrees(open == x.catalog ? 90 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(open == x.catalog ? .isSelected : [])
                if open == x.catalog {
                    if let board { entries(board) } else { ProgressView().frame(maxWidth: .infinity) }
                }
            }
        }
    }

    @ViewBuilder
    private func entries(_ rows: [BoardEntry]) -> some View {
        let top = max(1, rows.map(\.oneRm).max() ?? 1)
        ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
            let line = VStack(alignment: .leading, spacing: Theme.Space.xs) {
                HStack(spacing: Theme.Space.s) {
                    Text(verbatim: "\(i + 1)").font(Theme.Text.footnote.monospacedDigit()).foregroundStyle(i == 0 ? settings.accentColor : Theme.textTertiary).frame(width: 18)
                    Text(verbatim: r.you ? "Tu".tr : "@" + r.username).font(r.you ? Theme.Text.subhead.weight(.heavy) : Theme.Text.subhead)
                    Spacer(minLength: Theme.Space.s)
                    Text(verbatim: Fmt.weight(r.oneRm, unit: settings.unit)).font(Theme.Text.subhead.weight(.bold).monospacedDigit())
                    Text(verbatim: Fmt.setLine(weight: r.weight, reps: r.reps, unit: settings.unit)).mutedCaption()
                    if r.workout != nil { Image(systemName: "chevron.right").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary) }
                }
                ProgressBar(fraction: r.oneRm / top, tint: r.you ? settings.accentColor : Theme.textTertiary)
            }
            .frame(minHeight: 44)
            if let w = r.workout {
                NavigationLink { FriendWorkoutView(ref: WorkoutRef(owner: r.id, uuid: w)) } label: { line.contentShape(Rectangle()) }.buttonStyle(.plain)
            } else if !r.you, let friend = SocialStore.shared.friends?.friends.first(where: { $0.id == r.id }) {
                NavigationLink { FriendProfileView(person: friend) } label: { line.contentShape(Rectangle()) }.buttonStyle(.plain)
            } else {
                line
            }
        }
        Text("1RM stimato dalle serie migliori. Dove c'è la freccia si apre l'allenamento del record.").mutedCaption()
    }
}

/// I link di una scheda o di un giorno (HEVY 9.7): chi li apre vede il piano (senza pesi né note) e lo può aggiungere alle sue schede.
/// Il link in chiaro si vede una volta sola, appena creato; dopo resta solo la data, e si può revocare. Come `ShareLinkSheet.svelte`.
struct ShareLinkSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    /// "template" (un giorno) o "program" (una scheda).
    let kind: String
    let uuid: String
    let title: String
    @State private var mine: [ShareLinkInfo]?
    @State private var fresh: URL?
    @State private var busy = false
    @State private var message: String?
    @State private var revoking: ShareLinkInfo?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    Text("Chiunque abbia il link vede esercizi, serie e ripetizioni, mai i tuoi pesi o le tue note, e può aggiungerlo alle sue schede.")
                        .mutedCaption(Theme.Text.footnote)
                    if let fresh {
                        GlassCard {
                            VStack(alignment: .leading, spacing: Theme.Space.m) {
                                Text("Il link nuovo. Si vede solo adesso: copialo o mandalo.").mutedCaption(Theme.Text.footnote)
                                Text(verbatim: fresh.absoluteString).font(Theme.Text.footnote.monospaced()).textSelection(.enabled)
                                ShareLink(item: fresh, subject: Text(verbatim: title), message: Text(verbatim: title)) { Label("Condividi", systemImage: "square.and.arrow.up") }
                                    .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                                Button("Copia il link") { UIPasteboard.general.url = fresh; message = "Link copiato.".tr }
                                    .buttonStyle(SecondaryButtonStyle())
                            }
                        }
                    } else {
                        Button { Task { await create() } } label: { Label("Crea un link", systemImage: "plus") }
                            .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                            .disabled(busy)
                    }
                    if let mine, !mine.isEmpty {
                        SectionHeader(title: "Link attivi")
                        ForEach(mine) { s in
                            GlassCard(padding: Theme.Space.m) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(verbatim: s.name.isEmpty ? title : s.name).font(Theme.Text.subhead.weight(.bold))
                                        Text(verbatim: String(format: "Creato il %@".tr, Fmt.dateTime(Date(timeIntervalSince1970: s.createdAt / 1000)))).mutedCaption()
                                    }
                                    Spacer()
                                    Button("Revoca", role: .destructive) { revoking = s }.buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                }
                .padding(Theme.Space.l)
            }
            .screenBackground(settings.accentColor)
            .navigationTitle("Condividi con un link")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Chiudi") { dismiss() } } }
            .task { await load() }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("Ok", role: .cancel) {} }
            .confirmationDialog("Revocare questo link? Chi lo ha non potrà più aprirlo.", isPresented: Binding(get: { revoking != nil }, set: { if !$0 { revoking = nil } }), titleVisibility: .visible) {
                Button("Revoca", role: .destructive) { if let s = revoking { Task { await revoke(s) } } }
                Button("Annulla", role: .cancel) {}
            }
        }
    }

    private func load() async {
        guard let api = SyncService.shared.peakAPI else { return }
        mine = (try? await api.shares())?.filter { $0.kind == kind && $0.uuid.lowercased() == uuid.lowercased() }
    }

    private func create() async {
        guard let api = SyncService.shared.peakAPI else { return }
        busy = true
        defer { busy = false }
        do {
            fresh = try await api.createShare(kind: kind, uuid: uuid)
            Haptics.success()
            await load()
        } catch PeakAPIError.accountNotEmpty {
            message = "Hai troppi link: revocane qualcuno.".tr // 409
        } catch PeakAPIError.server(429) {
            message = "Troppi link in poco tempo: riprova fra un po'.".tr
        } catch PeakAPIError.offline {
            message = "Serve la connessione.".tr
        } catch {
            message = "Non è andata: riprova.".tr
        }
    }

    private func revoke(_ s: ShareLinkInfo) async {
        guard let api = SyncService.shared.peakAPI, (try? await api.revokeShare(s.id)) != nil else { message = "Non è andata: riprova.".tr; return }
        message = "Link revocato.".tr
        await load()
    }
}
