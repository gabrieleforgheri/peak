<script lang="ts">
	import { onMount } from 'svelte'
	import { copyTemplate } from '../lib/actions.ts'
	import { entryName, loadCatalog } from '../lib/catalog.ts'
	import { W, duration, relDay, V } from '../lib/fmt.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { back, go } from '../lib/router.svelte.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import { getProfile, getStats, getWorkouts, removeFriend, type FeedItem, type FriendStats, type Max, type Profile } from '../lib/social.svelte.ts'
	import { setSetting } from '../lib/actions.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import { hasOneRm, oneRepMax } from '@common/domain.ts'
	import { stagger } from '../lib/fx.ts'
	import Icon from '../components/Icon.svelte'
	import MonthGroups from '../components/MonthGroups.svelte'
	import WeekBars from '../components/WeekBars.svelte'

	let { id }: { id: string } = $props()
	let profile = $state<Profile | null>(null)
	let failed = $state(false)
	let names = $state(new Map<string, { name: string; group: string }>())
	const m = $derived(getModel())

	let stats = $state<FriendStats | null>(null)
	let workouts = $state<FeedItem[] | null>(null)
	let next = $state<string | null>(null)
	let metric = $state<'workouts' | 'volume' | 'seconds'>('workouts')
	onMount(async () => {
		void getStats(Number(id)).then((r) => (stats = r))
		void getWorkouts(Number(id), null).then((r) => { workouts = r?.allenamenti ?? []; next = r?.prossimo ?? null })
		const [p, cat] = await Promise.all([getProfile(Number(id)), loadCatalog().catch(() => [])])
		if (!p) failed = true
		profile = p
		names = new Map(cat.map((c) => [c.id, { name: entryName(c), group: c.group }]))
	})
	async function more() {
		const r = await getWorkouts(Number(id), next)
		if (!r) return
		workouts = [...(workouts ?? []), ...r.allenamenti]
		next = r.prossimo
	}
	// le 12 settimane: il lunedì come data locale (il server manda «aaaa-mm-gg»)
	const weekMs = (w: string) => { const [y, mo, d] = w.split('-').map(Number); return new Date(y!, mo! - 1, d).getTime() }
	const FORMAT = { workouts: (n: number) => String(n), volume: (n: number) => V(n), seconds: (n: number) => (n ? duration(n) : '0') }
	const LABEL = { workouts: () => t('Allenamenti'), volume: () => t('Volume'), seconds: () => t('Tempo') }
	const weeks = $derived((stats?.weeks ?? []).map((w) => ({ ws: weekMs(w.week), value: w[metric] })))
	// silenziare: l'impostazione (sincronizzata) che il server legge per non mandarti avvisi di questa persona
	const muted = $derived(profile ? m.settings.mutedFriends.some((u) => u.toLowerCase() === profile!.username.toLowerCase()) : false)
	function mute(on: boolean) {
		const u = profile!.username.toLowerCase()
		const rest = m.settings.mutedFriends.filter((x) => x.toLowerCase() !== u)
		setSetting('mutedFriends', on ? [...rest, profile!.username] : rest)
	}
	const label = (x: { catalog: string; name: string }) => names.get(x.catalog)?.name ?? x.name
	// i tuoi, per confrontare: il migliore 1RM fra i tuoi esercizi con lo stesso id
	const mine = $derived.by(() => {
		const out = new Map<string, number>()
		for (const e of m.exercises) if (e.catalog && !e.isArchived && e.best && hasOneRm(e.measure)) out.set(e.catalog, Math.max(out.get(e.catalog) ?? 0, ...e.records.map((r) => oneRepMax(r.weight, r.reps)), ...e.sets.filter((s) => !s.isWarmup && !s.singleArm).map((s) => oneRepMax(s.weight, s.reps))))
		return out
	})
	// quanto è più forte lui di te (in % sul tuo 1RM stimato)
	const diff = (x: Max) => { const me = x.catalog ? mine.get(x.catalog) : undefined; return me ? Math.round(((x.oneRm - me) / me) * 100) : null }

	async function copy(tpl: Profile['templates'][number]) {
		const idNew = await copyTemplate(tpl)
		toast(t('Scheda copiata fra le tue.'))
		void idNew
		go('allenamento')
	}
	async function unfriend() {
		if (!profile || !confirm(t('Togliere {0} dagli amici?', profile.username))) return
		await removeFriend(profile.id)
		back('amici')
	}
</script>

<main class="screen no-tabs wide page two" use:stagger={profile || failed}>
	<div class="bar span">
		<button class="icon-btn" onclick={() => back('amici')} aria-label={t('Indietro')}><Icon name="left" /></button>
		<h1 class="small">{profile ? '@' + profile.username : ''}</h1>
		<span style="width:40px"></span>
	</div>
	{#if failed}
		<div class="empty span">{t('Non riesco a caricare questo profilo.')}</div>
	{:else if !profile}
		<div class="empty span">…</div>
	{:else}
		<div class="blk span">
			{#if stats}
				<div class="card stack">
					<div class="nums">
						<span><span class="tiny muted">{t('Allenamenti condivisi')}</span><b class="num">{stats.shared.workouts}</b></span>
						<span><span class="tiny muted">{t('Serie')}</span><b class="num">{stats.shared.sets}</b></span>
						<span><span class="tiny muted">{t('Ultimo')}</span><b class="num">{stats.shared.last ? relDay(stats.shared.last) : '–'}</b></span>
					</div>
					<div class="chips">{#each ['workouts', 'volume', 'seconds'] as k}<button class="chip" class:on={metric === k} onclick={() => (metric = k as typeof metric)}>{LABEL[k as typeof metric]()}</button>{/each}</div>
					<WeekBars {weeks} format={FORMAT[metric]} label={t('Attività delle ultime 12 settimane')} />
				</div>
			{/if}
			<button class="btn block" style="margin-top:var(--s-m)" onclick={() => go(`amici/${profile!.id}/confronto`)}><Icon name="chart" size={20} />{t('Confronta')}</button>
			<label class="card row between" style="margin-top:var(--s-m)"><span>{t('Silenzia gli avvisi')}<br /><span class="small muted">{t('Niente avvisi per i suoi mi piace e commenti.')}</span></span>
				<input class="toggle" type="checkbox" checked={muted} onchange={(e) => mute(e.currentTarget.checked)} /></label>
		</div>

		<div class="blk">
		<div class="sec-title">{t('Allenamenti')}</div>
		{#if workouts === null}<div class="empty">…</div>
		{:else if !workouts.length}<div class="empty">{t('Nessun allenamento condiviso.')}</div>
		{:else}
			<MonthGroups items={workouts} dateOf={(w) => Date.parse(w.endedAt)} count={(n) => tn(n, '1 allenamento', '{0} allenamenti')}>
				{#snippet row(w)}
					<button class="item" onclick={() => go(`amici/${profile!.id}/allenamenti/${w.uuid}`)}>
						<div class="grow" style="min-width:0"><b class="ellipsis" style="display:block">{w.name}</b><div class="small muted ellipsis">{relDay(Date.parse(w.endedAt))} · {tn(w.sets, '1 serie', '{0} serie')}{w.volume ? ' · ' + V(w.volume) : ''}</div></div>
						<span class="small muted num"><Icon name="heart" size={14} /> {w.likes.n}</span>
						<Icon name="right" size={20} />
					</button>
				{/snippet}
			</MonthGroups>
			{#if next}<button class="btn block" style="margin-top:var(--s-m)" onclick={more}>{t('Carica altri')}</button>{/if}
		{/if}
		</div>

		<div class="blk">
		<div class="sec-title">{t('Massimali')}</div>
		{#if !profile.maxes.length}<div class="empty">{t('Ancora nessun massimale.')}</div>{:else}
			<div class="card list">
				{#each profile.maxes as x (x.catalog + x.name)}
					{@const d = diff(x)}
					<div class="item">
						<span style="width:10px;height:10px;border-radius:50%;flex:none;background:var(--{names.get(x.catalog)?.group ?? 'core'})"></span>
						<div class="grow" style="min-width:0"><b class="ellipsis" style="display:block">{label(x)}</b><div class="small muted ellipsis">{x.catalog && label(x) !== x.name ? x.name + ' · ' : ''}{relDay(x.date)}</div></div>
						<div style="text-align:right;flex:none"><b class="num">{W(x.weight)} × {x.reps}</b>{#if d !== null && d !== 0}<div class="small num muted">{d > 0 ? t('{0}% sopra di te', d) : t('{0}% sotto di te', -d)}</div>{/if}</div>
					</div>
				{/each}
			</div>
		{/if}

		</div>

		<div class="blk">
		<div class="sec-title">{t('Schede')}</div>
		{#if !profile.templates.length}<div class="empty">{t('Nessuna scheda condivisa.')}</div>{:else}
			<div class="stack">
				{#each profile.templates as tpl (tpl.uuid)}
					<div class="card">
						<div class="row between"><b>{tpl.name}</b><span class="small muted">{tn(tpl.rows.length, '1 esercizio', '{0} esercizi')}</span></div>
						<div class="stack" style="gap:4px;margin:8px 0 12px">
							{#each tpl.rows as r}
								<div class="row between small"><span class="ellipsis">{label(r)}</span><span class="muted num">{r.sets ? r.sets + '×' : ''}{r.repsMax ? (r.repsMin === r.repsMax ? r.repsMax : r.repsMin + '–' + r.repsMax) : ''}</span></div>
							{/each}
						</div>
						<button class="btn block" onclick={() => copy(tpl)}>{t('Copia nelle mie schede')}</button>
					</div>
				{/each}
			</div>
		{/if}

		</div>

		<button class="btn danger block span out" onclick={unfriend}>{t('Togli dagli amici')}</button>
	{/if}
</main>

<style>
	.nums { display: flex; gap: var(--s-xl); }
	.nums > span { display: flex; flex-direction: column; }
	.btn.out { margin-top: 20px; }
	/* a schermo largo il bottone non si stira su tutta la riga */
	@media (min-width: 900px) { .btn.out { width: auto; min-width: 260px; justify-self: start; margin-top: 0; } }
</style>
