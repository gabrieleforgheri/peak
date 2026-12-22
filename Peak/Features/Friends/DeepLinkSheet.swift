import SwiftUI

/// Un link `peak://` aperto da fuori: un invito (aprirlo vale come un sì, si diventa amici) o una scheda condivisa da aggiungere alle
/// proprie. Come `Invite.svelte` e `SharedPlan.svelte`. Senza account yG prima si collega, poi il link va avanti da solo.
struct DeepLinkSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    let link: DeepLink

    private enum Phase { case wait, friend(FriendPerson), plan(SharedPlan), failed(String, retry: Bool) }
    @State private var phase: Phase = .wait
    @State private var connecting = false
    @State private var importing = false
    @State private var message: String?

    private let sync = SyncService.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.Space.l) {
                    if sync.state != .connected { connect } else { content }
                }
                .frame(maxWidth: .infinity)
                .padding(Theme.Space.l)
            }
            .screenBackground(settings.accentColor)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Chiudi") { dismiss() } } }
            .sheet(isPresented: $connecting) { ConnectSheet() }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("Ok", role: .cancel) {} }
        }
        .task(id: sync.state) { await load() }
    }

    private var connect: some View {
        VStack(spacing: Theme.Space.m) {
            Text("Collega Peak a yG per aprire questo link.").font(Theme.Text.headline).multilineTextAlignment(.center)
            Button { connecting = true } label: { Label("Collega a yG", systemImage: "person.crop.circle.badge.checkmark") }
                .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
        }
        .padding(.top, Theme.Space.xl)
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .wait:
            ProgressView().tint(settings.accentColor).padding(.top, Theme.Space.xl)
        case .friend(let friend):
            VStack(spacing: Theme.Space.m) {
                Text("Ora siete amici.").font(Theme.Text.title)
                Text(verbatim: "@\(friend.username)").mutedCaption(Theme.Text.subhead)
                NavigationLink { FriendProfileView(person: friend) } label: { Text("Vedi il suo profilo") }
                    .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
            }
            .padding(.top, Theme.Space.xl)
        case .plan(let plan):
            planView(plan)
        case .failed(let text, let retry):
            VStack(spacing: Theme.Space.m) {
                Text(verbatim: text).font(Theme.Text.headline).multilineTextAlignment(.center)
                if retry {
                    Button("Riprova") { phase = .wait; Task { await load() } }.buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(.top, Theme.Space.xl)
        }
    }

    private func planView(_ plan: SharedPlan) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Text(verbatim: plan.name).font(Theme.Text.title)
            Text(verbatim: String(format: (plan.kind == "program" ? "Una scheda condivisa da %@." : "Un giorno di allenamento condiviso da %@.").tr, plan.from))
                .mutedCaption(Theme.Text.footnote)
            ForEach(Array(plan.days.enumerated()), id: \.offset) { _, day in
                GlassCard {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        Text(verbatim: day.name).font(Theme.Text.headline)
                        ForEach(Array(day.rows.enumerated()), id: \.offset) { _, row in
                            HStack {
                                Text(verbatim: Catalog.entry(id: row.catalog)?.name ?? row.name).font(Theme.Text.footnote)
                                Spacer()
                                Text(verbatim: row.target).mutedCaption(Theme.Text.footnote)
                            }
                        }
                    }
                }
            }
            Text("Niente pesi né note: i carichi li scegli tu. Gli esercizi che non hai si aggiungono da soli.").mutedCaption(Theme.Text.footnote)
            Button { Task { await add() } } label: { Label("Aggiungi alle mie schede", systemImage: "plus") }
                .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                .disabled(importing)
        }
    }

    /// Solo dalla fase di attesa: tornando dal profilo il codice, monouso, non si usa una seconda volta.
    private func load() async {
        guard case .wait = phase, sync.state == .connected, let api = sync.peakAPI else { return }
        do {
            switch link {
            case .invite(let code):
                phase = .friend(try await api.useInvite(code))
                Haptics.success()
                await SocialStore.shared.reload()
            case .shared(let token):
                phase = .plan(try await api.sharedPlan(token))
            }
        } catch PeakAPIError.server(404) {
            if case .invite = link {
                phase = .failed("È già stato usato, è scaduto o è il tuo. Chiedi un link nuovo.".tr, retry: false)
            } else {
                phase = .failed("Questo link non vale più.".tr, retry: false)
            }
        } catch {
            phase = .failed(text(for: error), retry: true)
        }
    }

    private func add() async {
        guard let api = sync.peakAPI, case .shared(let token) = link else { return }
        importing = true
        defer { importing = false }
        do {
            // prima salgono gli esercizi di qui: il server riusa quelli che conosce invece di crearne di doppi
            await sync.syncNow()
            try await api.importSharedPlan(token)
        } catch {
            if case PeakAPIError.server(404) = error { message = "Questo link non vale più.".tr } else { message = text(for: error) }
            return
        }
        // un giro già in corso non vedrebbe la scheda nuova: se ne chiede un altro
        if sync.isSyncing { sync.requestSync() } else { await sync.syncNow() }
        Haptics.success()
        AppNav.shared.tab = .workouts
        dismiss()
    }

    private func text(for error: Error) -> String {
        switch error {
        case PeakAPIError.offline: "Serve la connessione. Riprova.".tr
        case PeakAPIError.server(429): "Troppi tentativi: riprova fra poco.".tr
        default: "Non è andata: riprova.".tr
        }
    }
}
