<script lang="ts">
	import { onMount } from 'svelte'
	import { HEARD_FROM, type HeardFrom } from '@common/onboarding.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { call } from '../lib/sync.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import Icon from '../components/Icon.svelte'
	import Sheet from '../components/Sheet.svelte'

	// «Blu e verde»: due versioni di Peak online insieme. Lo smistatore del server (server/switchboard.ts) decide chi va dove.
	type Slot = 'blu' | 'verde'
	interface SlotInfo { ruolo: 'attivo' | 'nuovo'; su: boolean; commit: string; soggetto: string; secondi: number; riavvii: number; errori5xx: number; erroriClient: number; utenti: number; nomi: string[] }
	interface Stato {
		attivo: Slot; nuovo: Slot; utenti: string[]; percentuale: number; occupato: boolean
		slot: Record<Slot, SlotInfo>; origin: { commit: string; soggetto: string; controllatoAt: number } | null
	}
	const STEPS = [0, 5, 10, 25, 50, 100]
	const NOMI: Record<Slot, string> = { blu: t('Blu'), verde: t('Verde') }

	let st = $state<Stato | null>(null)
	let busy = $state(false)
	let nome = $state('')
	let commit = $state('')
	let confirming = $state(false)

	// «Come ci hai conosciuto?» (11.6): solo i conteggi per risposta, mai chi l'ha data
	let heard = $state<{ risposte: Record<string, number>; utenti: number } | null>(null)
	const HEARD_NAMES: Record<HeardFrom, string> = { friend: t('Da un amico'), social: t('Dai social'), video: t('Da un video'), web: t('Cercando sul web'), altstore: t('Da AltStore'), other: t('Altro') }
	async function load() {
		try { const r = await call('/api/rilascio'); if (r.ok) st = await r.json() } catch { /* offline: resta l'ultimo stato */ }
		try { const r = await call('/api/rilascio/conosciuti'); if (r.ok) heard = await r.json() } catch { /* come sopra */ }
	}
	/** Una POST: la risposta è lo stato nuovo. */
	async function send(path: string, body: unknown = {}): Promise<boolean> {
		busy = true
		try {
			const r = await call(path, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) })
			if (r.ok) { st = await r.json(); return true }
			const e = await r.json().catch(() => ({}))
			toast(typeof e.error === 'string' && r.status !== 404 ? e.error : t('Non è andata: riprova.'))
		} catch { toast(t('Non è andata: riprova.')) }
		finally { busy = false }
		return false
	}
	onMount(() => {
		void load()
		const id = setInterval(() => { if (!busy && document.visibilityState === 'visible') void load() }, 5000)
		return () => clearInterval(id)
	})

	const addName = async () => {
		const n = nome.trim().replace(/^@/, '').toLowerCase()
		if (!n || !st || st.utenti.includes(n)) { nome = ''; return }
		if (await send('/api/rilascio', { utenti: [...st.utenti, n] })) nome = ''
	}
	const removeName = (n: string) => st && send('/api/rilascio', { utenti: st.utenti.filter((x) => x !== n) })
	const setPercent = (p: number) => send('/api/rilascio', { percentuale: p })
	const update = () => send('/api/rilascio/aggiorna', commit.trim() ? { commit: commit.trim() } : {}).then((ok) => { if (ok) commit = '' })
	const promote = async () => { if (await send('/api/rilascio/promuovi')) confirming = false }
	const when = (ms: number) => new Date(ms).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })
	const uptime = (s: number) => (s < 90 ? `${s} s` : s < 5400 ? `${Math.round(s / 60)} min` : `${Math.round(s / 3600)} h`)
</script>

{#if !st}
	<div class="empty">…</div>
{:else}
	{@const nuova = st.slot[st.nuovo]}
	<div class="stack">
		{#each [st.attivo, st.nuovo] as s (s)}
			{@const x = st.slot[s]}
			<div class="card stack">
				<div class="row between">
					<b>{NOMI[s]}</b>
					<span class="badge" class:accent={x.ruolo === 'attivo'}>{x.ruolo === 'attivo' ? t('Attiva') : t('Nuova')}</span>
				</div>
				<div class="row between">
					<span class="small {x.su ? 'pos' : 'neg'}">{x.su ? t('In piedi da {0}', uptime(x.secondi)) : t('Giù')}</span>
					<span class="small muted">{tn(x.utenti, '1 persona', '{0} persone')}</span>
				</div>
				<div class="small muted ellipsis">{x.commit || '—'}{x.soggetto ? ` · ${x.soggetto}` : ''}</div>
				<div class="small muted">{t('Ultima ora: {0} errori del server, {1} dell\'app', x.errori5xx, x.erroriClient)}{x.riavvii ? ' · ' + tn(x.riavvii, '1 riavvio', '{0} riavvii') : ''}</div>
			</div>
		{/each}

		{#if heard}
			{@const answered = HEARD_FROM.reduce((n, id) => n + (heard!.risposte[id] ?? 0), 0)}
			<div class="sec-title">{t('Come ci hanno conosciuto')}</div>
			<div class="card list">
				{#each HEARD_FROM as id}<div class="item"><span class="grow">{HEARD_NAMES[id]}</span><b class="num">{heard.risposte[id] ?? 0}</b></div>{/each}
				<div class="item"><span class="grow muted">{t('Senza risposta')}</span><b class="num muted">{Math.max(0, heard.utenti - answered)}</b></div>
			</div>
		{/if}

		<div class="sec-title">{t('Chi prova la versione nuova')}</div>
		<div class="card stack">
			{#if st.utenti.length}
				<div class="chips">
					{#each st.utenti as n (n)}
						<button class="chip on names" onclick={() => removeName(n)} disabled={busy} aria-label={t('Togli {0}', n)}>{n}<Icon name="x" size={14} /></button>
					{/each}
				</div>
			{/if}
			<form class="row" onsubmit={(e) => { e.preventDefault(); void addName() }}>
				<input class="input" placeholder={t('Nome utente yG')} bind:value={nome} autocapitalize="none" autocomplete="off" />
				<button class="btn" type="submit" disabled={busy || !nome.trim()}>{t('Aggiungi')}</button>
			</form>
			<div class="small muted">{t('Poi una parte di tutti gli altri:')} <b>{st.percentuale}%</b></div>
			<div class="seg">{#each STEPS as p}<button class="step" class:on={st.percentuale === p} disabled={busy} onclick={() => setPercent(p)}>{p}%</button>{/each}</div>
			<div class="small muted">{t('Chi ci entra ci resta: alzare la percentuale aggiunge persone, non ne sposta mai fuori.')}</div>
		</div>

		<div class="sec-title">{t('Versione nuova')}</div>
		<div class="card stack">
			<div class="small muted">
				{#if st.origin}{t('Su GitHub (main): {0} · {1}', st.origin.commit, st.origin.soggetto)} <span class="faint">({when(st.origin.controllatoAt)})</span>
				{:else}{t('Ancora non controllato cosa c\'è su GitHub.')}{/if}
			</div>
			<button class="btn block" onclick={() => send('/api/rilascio/controlla')} disabled={busy || st.occupato}>{t('Controlla GitHub')}</button>
			<input class="input" placeholder={t('Un commit preciso (facoltativo)')} bind:value={commit} autocapitalize="none" autocomplete="off" spellcheck="false" />
			{#if st.utenti.length || st.percentuale > 0}
				<div class="banner warn">{t('Ci sono persone sulla versione nuova: mentre si riavvia (pochi secondi) passano alla attiva.')}</div>
			{/if}
			<button class="btn primary block" onclick={update} disabled={busy || st.occupato}>{t('Aggiorna la versione nuova')}</button>
		</div>

		<div class="card stack">
			<button class="btn block" onclick={() => send('/api/rilascio/indietro')} disabled={busy || (!st.utenti.length && st.percentuale === 0)}>{t('Torna tutti alla versione attiva')}</button>
			<button class="btn danger block" onclick={() => (confirming = true)} disabled={busy || !nuova.su}>{t('Rendi attiva la nuova')}</button>
		</div>
	</div>

	{#if confirming}
		<Sheet title={t('Rendi attiva la nuova')} onclose={() => (confirming = false)}>
			<div class="stack">
				<p>{t('{0} diventa la versione attiva per tutti, e {1} la nuova. La lista e la percentuale tornano a zero.', NOMI[st.nuovo], NOMI[st.attivo])}</p>
				<p class="small muted">{nuova.commit}{nuova.soggetto ? ` · ${nuova.soggetto}` : ''}</p>
				<button class="btn danger block" onclick={promote} disabled={busy}>{t('Rendi attiva')}</button>
				<button class="btn block" onclick={() => (confirming = false)}>{t('Annulla')}</button>
			</div>
		</Sheet>
	{/if}
{/if}

<style>
	/* bersagli da 44 px: i bottoni di app.css ne hanno 48, qui le pillole e i passi della percentuale */
	.names, .step { min-height: var(--tap, 44px); }
	.names { display: inline-flex; align-items: center; gap: var(--s-s); }
	.step { flex: 1; border: 0; border-radius: var(--r-xs); background: none; color: var(--text-2); font-weight: 600; font-size: var(--fs-subhead); }
	.step.on { background: var(--card-strong); color: var(--text); }
	.row .input { flex: 1; }
</style>
