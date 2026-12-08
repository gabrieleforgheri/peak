<script lang="ts">
	import { onMount } from 'svelte'
	import { HEARD_FROM, type HeardFrom } from '@common/onboarding.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { call } from '../lib/sync.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import Icon from '../components/Icon.svelte'
	import Sheet from '../components/Sheet.svelte'

	// «Blu e verde»: due versioni di Peak online insieme. Lo smistatore del server (server/switchboard.ts) decide chi va dove.
	type Slot = 'blue' | 'green'
	interface SlotInfo { role: 'active' | 'new'; up: boolean; commit: string; subject: string; seconds: number; restarts: number; errors5xx: number; clientErrors: number; users: number; names: string[] }
	interface Status {
		active: Slot; new: Slot; users: string[]; percent: number; busy: boolean
		slots: Record<Slot, SlotInfo>; origin: { commit: string; subject: string; checkedAt: number } | null
	}
	const STEPS = [0, 5, 10, 25, 50, 100]
	const NAMES: Record<Slot, string> = { blue: t('Blu'), green: t('Verde') }

	let st = $state<Status | null>(null)
	let busy = $state(false)
	let typed = $state('')
	let commit = $state('')
	let confirming = $state(false)

	// «Come ci hai conosciuto?» (11.6): solo i conteggi per risposta, mai chi l'ha data
	let heard = $state<{ answers: Record<string, number>; users: number } | null>(null)
	const HEARD_NAMES: Record<HeardFrom, string> = { friend: t('Da un amico'), social: t('Dai social'), video: t('Da un video'), web: t('Cercando sul web'), altstore: t('Da AltStore'), other: t('Altro') }
	async function load() {
		try { const r = await call('/api/release'); if (r.ok) st = await r.json() } catch { /* offline: resta l'ultimo stato */ }
		try { const r = await call('/api/release/heard-from'); if (r.ok) heard = await r.json() } catch { /* come sopra */ }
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
		const n = typed.trim().replace(/^@/, '').toLowerCase()
		if (!n || !st || st.users.includes(n)) { typed = ''; return }
		if (await send('/api/release', { users: [...st.users, n] })) typed = ''
	}
	const removeName = (n: string) => st && send('/api/release', { users: st.users.filter((x) => x !== n) })
	const setPercent = (p: number) => send('/api/release', { percent: p })
	const update = () => send('/api/release/update', commit.trim() ? { commit: commit.trim() } : {}).then((ok) => { if (ok) commit = '' })
	const promote = async () => { if (await send('/api/release/promote')) confirming = false }
	const when = (ms: number) => new Date(ms).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })
	const uptime = (s: number) => (s < 90 ? `${s} s` : s < 5400 ? `${Math.round(s / 60)} min` : `${Math.round(s / 3600)} h`)
</script>

{#if !st}
	<div class="empty">…</div>
{:else}
	{@const fresh = st.slots[st.new]}
	<div class="stack">
		{#each [st.active, st.new] as s (s)}
			{@const x = st.slots[s]}
			<div class="card stack">
				<div class="row between">
					<b>{NAMES[s]}</b>
					<span class="badge" class:accent={x.role === 'active'}>{x.role === 'active' ? t('Attiva') : t('Nuova')}</span>
				</div>
				<div class="row between">
					<span class="small {x.up ? 'pos' : 'neg'}">{x.up ? t('In piedi da {0}', uptime(x.seconds)) : t('Giù')}</span>
					<span class="small muted">{tn(x.users, '1 persona', '{0} persone')}</span>
				</div>
				<div class="small muted ellipsis">{x.commit || '—'}{x.subject ? ` · ${x.subject}` : ''}</div>
				<div class="small muted">{t('Ultima ora: {0} errori del server, {1} dell\'app', x.errors5xx, x.clientErrors)}{x.restarts ? ' · ' + tn(x.restarts, '1 riavvio', '{0} riavvii') : ''}</div>
			</div>
		{/each}

		{#if heard}
			{@const answered = HEARD_FROM.reduce((n, id) => n + (heard!.answers[id] ?? 0), 0)}
			<div class="sec-title">{t('Come ci hanno conosciuto')}</div>
			<div class="card list">
				{#each HEARD_FROM as id}<div class="item"><span class="grow">{HEARD_NAMES[id]}</span><b class="num">{heard.answers[id] ?? 0}</b></div>{/each}
				<div class="item"><span class="grow muted">{t('Senza risposta')}</span><b class="num muted">{Math.max(0, heard.users - answered)}</b></div>
			</div>
		{/if}

		<div class="sec-title">{t('Chi prova la versione nuova')}</div>
		<div class="card stack">
			{#if st.users.length}
				<div class="chips">
					{#each st.users as n (n)}
						<button class="chip on names" onclick={() => removeName(n)} disabled={busy} aria-label={t('Togli {0}', n)}>{n}<Icon name="x" size={14} /></button>
					{/each}
				</div>
			{/if}
			<form class="row" onsubmit={(e) => { e.preventDefault(); void addName() }}>
				<input class="input" placeholder={t('Nome utente yG')} bind:value={typed} autocapitalize="none" autocomplete="off" />
				<button class="btn" type="submit" disabled={busy || !typed.trim()}>{t('Aggiungi')}</button>
			</form>
			<div class="small muted">{t('Poi una parte di tutti gli altri:')} <b>{st.percent}%</b></div>
			<div class="seg">{#each STEPS as p}<button class="step" class:on={st.percent === p} disabled={busy} onclick={() => setPercent(p)}>{p}%</button>{/each}</div>
			<div class="small muted">{t('Chi ci entra ci resta: alzare la percentuale aggiunge persone, non ne sposta mai fuori.')}</div>
		</div>

		<div class="sec-title">{t('Versione nuova')}</div>
		<div class="card stack">
			<div class="small muted">
				{#if st.origin}{t('Su GitHub (main): {0} · {1}', st.origin.commit, st.origin.subject)} <span class="faint">({when(st.origin.checkedAt)})</span>
				{:else}{t('Ancora non controllato cosa c\'è su GitHub.')}{/if}
			</div>
			<button class="btn block" onclick={() => send('/api/release/check')} disabled={busy || st.busy}>{t('Controlla GitHub')}</button>
			<input class="input" placeholder={t('Un commit preciso (facoltativo)')} bind:value={commit} autocapitalize="none" autocomplete="off" spellcheck="false" />
			{#if st.users.length || st.percent > 0}
				<div class="banner warn">{t('Ci sono persone sulla versione nuova: mentre si riavvia (pochi secondi) passano alla attiva.')}</div>
			{/if}
			<button class="btn primary block" onclick={update} disabled={busy || st.busy}>{t('Aggiorna la versione nuova')}</button>
		</div>

		<div class="card stack">
			<button class="btn block" onclick={() => send('/api/release/rollback')} disabled={busy || (!st.users.length && st.percent === 0)}>{t('Torna tutti alla versione attiva')}</button>
			<button class="btn danger block" onclick={() => (confirming = true)} disabled={busy || !fresh.up}>{t('Rendi attiva la nuova')}</button>
		</div>
	</div>

	{#if confirming}
		<Sheet title={t('Rendi attiva la nuova')} onclose={() => (confirming = false)}>
			<div class="stack">
				<p>{t('{0} diventa la versione attiva per tutti, e {1} la nuova. La lista e la percentuale tornano a zero.', NAMES[st.new], NAMES[st.active])}</p>
				<p class="small muted">{fresh.commit}{fresh.subject ? ` · ${fresh.subject}` : ''}</p>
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
