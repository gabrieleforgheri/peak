<script lang="ts">
	import { MUSCLE_GROUPS } from '@common/docs.ts'
	import { bestKind, type Metric } from '@common/exercise-stats.ts'
	import type { Measure } from '@common/domain.ts'
	import { entryName, loadCatalog } from '../lib/catalog.ts'
	import { METRIC_NAME, metricText } from '../lib/exstats.ts'
	import { GROUP_NAMES, barFraction, duration, V } from '../lib/fmt.ts'
	import { t } from '../lib/i18n.ts'
	import { back } from '../lib/router.svelte.ts'
	import { PERIODS, getComparison, type Comparison, type CompareSide } from '../lib/social.svelte.ts'
	import { stagger } from '../lib/fx.ts'
	import Icon from '../components/Icon.svelte'
	import Radar from '../components/Radar.svelte'

	/** Tu e un amico a confronto nel periodo scelto: totali, radar dei gruppi muscolari, esercizi in comune con la differenza. */
	let { id }: { id: string } = $props()
	let days = $state<number>(30)
	let c = $state<Comparison | null>(null)
	let failed = $state(false)
	let names = $state(new Map<string, string>())
	const LABEL: Record<number, () => string> = { 7: () => t('7 giorni'), 30: () => t('30 giorni'), 90: () => t('90 giorni'), 365: () => t('1 anno'), 0: () => t('Sempre') }

	$effect(() => {
		const d = days
		c = null; failed = false
		void getComparison(Number(id), d).then((r) => { if (d !== days) return; if (r) c = r; else failed = true })
	})
	void loadCatalog().then((cat) => (names = new Map(cat.map((e) => [e.id, entryName(e)]))))

	const friend = $derived(c ? c.with.name || '@' + c.with.username : '')
	const totals = $derived(c ? [
		{ label: t('Allenamenti'), a: c.me.workouts, b: c.friend.workouts, text: (n: number) => String(n) },
		{ label: t('Tempo'), a: c.me.seconds, b: c.friend.seconds, text: (n: number) => (n ? duration(n) : '–') },
		{ label: t('Volume'), a: c.me.volume, b: c.friend.volume, text: (n: number) => (n ? V(n) : '–') },
		{ label: t('Serie'), a: c.me.sets, b: c.friend.sets, text: (n: number) => String(n) },
	] : [])

	// per ogni esercizio: 1RM, peso massimo (o l'equivalente del tipo), miglior serie, e gli altri record che avete tutti e due
	const ORDER = ['oneRm', 'best', 'bestSetVolume']
	type Line = { label: string; a: string; b: string; fa: number; fb: number; diff: string; sign: number }
	function lines(e: Comparison['exercises'][number]): Line[] {
		const m = e.measure as Measure | undefined
		const metricOf = (k: string): Metric => (k === 'best' ? bestKind(m) : (k as Metric))
		const mine = new Map<string, number>(e.me.records.map((r) => [r.kind, r.value]))
		const his = new Map<string, number>(e.friend.records.map((r) => [r.kind, r.value]))
		const side = (s: CompareSide, map: Map<string, number>) => { if (s.oneRm > 0 && !map.has('oneRm')) map.set('oneRm', s.oneRm) }
		side(e.me, mine); side(e.friend, his)
		const kinds = [...mine.keys()].filter((k) => his.has(k)).sort((x, y) => (ORDER.indexOf(x) + 1 || 9) - (ORDER.indexOf(y) + 1 || 9))
		return kinds.slice(0, 4).map((k) => {
			const a = mine.get(k)!, b = his.get(k)!, metric = metricOf(k)
			const dv = k === 'oneRm' ? e.delta.oneRm : e.delta.records[k] ?? a - b
			const top = Math.max(a, b)
			return { label: METRIC_NAME[metric], a: metricText(metric, a), b: metricText(metric, b), fa: barFraction(a, top), fb: barFraction(b, top), diff: dv === 0 ? '=' : (dv > 0 ? '+' : '−') + metricText(metric, Math.abs(dv)), sign: Math.sign(dv) }
		})
	}
</script>

<main class="screen no-tabs wide" use:stagger={c || failed}>
	<div class="bar">
		<button class="icon-btn" onclick={() => back(`amici/${id}`)} aria-label={t('Indietro')}><Icon name="left" /></button>
		<h1 class="small">{t('Confronto')}</h1>
		<span style="width:40px"></span>
	</div>
	<div class="chips scroll">{#each PERIODS as p}<button class="chip" class:on={days === p} onclick={() => (days = p)}>{LABEL[p]!()}</button>{/each}</div>

	{#if failed}<div class="empty">{t('Non riesco a caricare il confronto.')}</div>
	{:else if !c}<div class="empty">…</div>
	{:else}
		<div class="stack">
			<div class="legend small">
				<span class="row" style="gap:var(--s-s)"><i class="sw me"></i>{t('Tu')}</span>
				<span class="row" style="gap:var(--s-s)"><i class="sw fr"></i><span class="ellipsis">{friend}</span></span>
			</div>
			{#if c.with.shared < 3}<p class="small muted">{c.with.shared === 0 ? t('{0} non ha ancora condiviso allenamenti: i suoi numeri sono a zero.', friend) : c.with.shared === 1 ? t('{0} ha condiviso 1 allenamento: i suoi numeri vengono solo da quello.', friend) : t('{0} ha condiviso {1} allenamenti: i suoi numeri vengono solo da quelli.', friend, c.with.shared)}</p>{/if}

			<div class="card stack">
				{#each totals as x}
					<div>
						<div class="tiny muted" style="margin-bottom:var(--s-xs)">{x.label}</div>
						<div class="pair"><b class="num">{x.text(x.a)}</b><div class="hbar"><div style="width:{barFraction(x.a, Math.max(x.a, x.b)) * 100}%;background:var(--accent)"></div></div></div>
						<div class="pair"><b class="num">{x.text(x.b)}</b><div class="hbar"><div style="width:{barFraction(x.b, Math.max(x.a, x.b)) * 100}%;background:var(--text-3)"></div></div></div>
					</div>
				{/each}
			</div>

			<div>
				<div class="sec-title">{t('Serie per gruppo')}</div>
				<div class="card">
					<Radar axes={MUSCLE_GROUPS.map((g) => GROUP_NAMES[g]!)} current={MUSCLE_GROUPS.map((g) => c!.me.groups[g] ?? 0)} previous={MUSCLE_GROUPS.map((g) => c!.friend.groups[g] ?? 0)} colors={MUSCLE_GROUPS.map((g) => `var(--${g})`)}
						label={t('Serie per gruppo muscolare: tu e {0}', friend)} />
					<p class="tiny faint" style="text-align:center">{t('Linea piena: tu. Tratteggiata: {0}.', friend)}</p>
				</div>
			</div>

			<div>
				<div class="sec-title">{t('Esercizi in comune')}</div>
				{#if !c.exercises.length}<div class="empty">{t('Nessun esercizio fatto da tutti e due in questo periodo.')}</div>
				{:else}
					<div class="stack">
						{#each c.exercises as e (e.catalog)}
							<div class="card stack">
								<b>{names.get(e.catalog) ?? e.name}</b>
								{#each lines(e) as l}
									<div>
										<div class="row between small"><span class="muted">{l.label}</span><b class="num" class:up={l.sign > 0} class:down={l.sign < 0}>{l.diff}</b></div>
										<div class="pair"><span class="num v">{l.a}</span><div class="hbar"><div style="width:{l.fa * 100}%;background:var(--accent)"></div></div></div>
										<div class="pair"><span class="num v">{l.b}</span><div class="hbar"><div style="width:{l.fb * 100}%;background:var(--text-3)"></div></div></div>
									</div>
								{/each}
							</div>
						{/each}
					</div>
				{/if}
			</div>
		</div>
	{/if}
</main>

<style>
	.chips.scroll { flex-wrap: nowrap; overflow-x: auto; scrollbar-width: none; margin: 0 calc(-1 * var(--s-xs)) var(--s-m); padding: 0 var(--s-xs); }
	.legend { display: flex; gap: var(--s-l); justify-content: center; }
	.sw { width: 18px; height: 0; border-top: 3px solid var(--accent); }
	.sw.fr { border-top: 3px dashed var(--text-3); }
	.pair { display: flex; align-items: center; gap: var(--s-m); margin-top: var(--s-xs); }
	.pair > :first-child { width: 96px; flex: none; text-align: right; }
	.pair .hbar { flex: 1; }
	.up { color: var(--pos); }
	.down { color: var(--neg); }
</style>
