<script lang="ts">
	import { onMount } from 'svelte'
	import { entryName, loadCatalog } from '../lib/catalog.ts'
	import { weekdayName } from '../lib/fmt.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { go } from '../lib/router.svelte.ts'
	import { getSharedPlan, importSharedPlan, type SharedPlan } from '../lib/social.svelte.ts'
	import { S } from '../lib/store.svelte.ts'
	import { syncNow } from '../lib/sync.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import { stagger } from '../lib/fx.ts'
	import Icon from '../components/Icon.svelte'

	/** La pagina di un link a una scheda o a un giorno: il piano, e il tasto per aggiungerlo alle proprie schede (o l'accesso, se la sessione è scaduta). */
	let { token }: { token: string } = $props()
	let plan = $state<SharedPlan | null>(null)
	let phase = $state<'wait' | 'ok' | 'gone' | 'busy'>('wait')
	let names = $state(new Map<string, string>())
	let importing = $state(false)
	onMount(async () => {
		void loadCatalog().then((c) => (names = new Map(c.map((e) => [e.id, entryName(e)]))))
		const r = await getSharedPlan(token)
		if (r.ok) { plan = r.data; phase = 'ok' } else phase = r.status === 429 ? 'busy' : 'gone'
	})
	const reps = (r: { repsMin: number; repsMax: number }) => (!r.repsMax ? '' : r.repsMin === r.repsMax ? String(r.repsMax) : `${r.repsMin}–${r.repsMax}`)

	async function add() {
		if (importing) return
		importing = true
		const r = await importSharedPlan(token)
		if (!r.ok) {
			importing = false
			return void toast(r.status === 429 ? t('Troppi tentativi: riprova fra poco.') : r.status === 404 ? t('Questo link non vale più.') : r.status === 0 ? t('Serve la connessione.') : t('Non è andata: riprova.'))
		}
		// i documenti nuovi sono sul server: si scaricano ora, così le schede ci sono subito
		await syncNow().catch(() => {})
		toast(t('Aggiunto alle tue schede.'))
		go('allenamento', true)
	}
</script>

<main class="screen no-tabs wide" use:stagger={plan || phase}>
	<div class="bar">
		<button class="icon-btn" onclick={() => go('allenamento', true)} aria-label={t('Indietro')}><Icon name="left" /></button>
		<h1 class="small">{plan ? plan.name : ''}</h1>
		<span style="width:40px"></span>
	</div>

	{#if phase === 'wait'}<div class="empty">…</div>
	{:else if phase === 'busy'}<div class="empty">{t('Troppe richieste: riprova fra un minuto.')}</div>
	{:else if phase === 'gone' || !plan}
		<div class="empty"><div class="mid">{t('Questo link non vale più.')}</div>{t('È stato revocato o la scheda non c\'è più. Chiedi un link nuovo.')}</div>
	{:else}
		<div class="stack">
			<p class="muted">{plan.kind === 'program' ? t('Una scheda condivisa da {0}.', plan.from) : t('Un giorno di allenamento condiviso da {0}.', plan.from)}</p>
			{#each plan.days as d}
				<div class="card">
					<div class="row between" style="margin-bottom:var(--s-s)">
						<b>{d.name}</b>
						<span class="small muted">{plan.useDays && d.weekday >= 0 ? weekdayName(d.weekday) + ' · ' : ''}{tn(d.rows.length, '1 esercizio', '{0} esercizi')}</span>
					</div>
					<div class="stack" style="gap:var(--s-xs)">
						{#each d.rows as r}
							<div class="row between small"><span class="ellipsis" style="color:var(--{r.group})">{names.get(r.catalog) ?? r.name}</span><span class="muted num">{r.sets ? r.sets + '×' : ''}{reps(r)}</span></div>
						{/each}
					</div>
				</div>
			{/each}
			<p class="small muted">{t('Niente pesi né note: i carichi li scegli tu. Gli esercizi che non hai si aggiungono da soli.')}</p>
			{#if S.auth === 'expired'}
				<a class="btn primary block" href="/auth/login">{t('Accedi per aggiungerla')}</a>
			{:else}
				<button class="btn primary block" onclick={add} disabled={importing}><Icon name="plus" size={20} />{importing ? '…' : t('Aggiungi alle mie schede')}</button>
			{/if}
		</div>
	{/if}
</main>
