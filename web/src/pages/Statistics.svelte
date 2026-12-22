<script lang="ts">
	import { setText } from '../lib/exstats.ts'
	import { MUSCLE_GROUPS } from '@common/docs.ts'
	import { MUSCLES, MUSCLE_INFO, type Muscle } from '@common/muscle-info.ts'
	import {
		RECOMMENDED_WEEKLY_SETS, addDays, comparePeriods, dayKey, daysBetween, exerciseProgress, lastDays, localDate, recommendedBand, setsOverTime, startOfWeek, topExercises, weekMuscles,
		type Bucket,
	} from '@common/statistics.ts'
	import { reportMonths, yearReportYears } from '@common/reports.ts'
	import { GROUP_NAMES, V, W, duration, relDay } from '../lib/fmt.ts'
	import { lang, locale, t, tn } from '../lib/i18n.ts'
	import { back, go } from '../lib/router.svelte.ts'
	import { stagger } from '../lib/fx.ts'
	import { getDigests } from '../lib/statistics.svelte.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import BodyMap from '../components/BodyMap.svelte'
	import Icon from '../components/Icon.svelte'
	import MultiLineChart from '../components/MultiLineChart.svelte'
	import Radar from '../components/Radar.svelte'
	import Sparkline from '../components/Sparkline.svelte'
	import Thumb from '../components/Thumb.svelte'

	const m = $derived(getModel())
	// i riassunti si ricalcolano a ogni modifica del modello (statistics.svelte.ts), non a ogni ridisegno
	const ds = $derived(getDigests())
	const now = Date.now()
	const today = dayKey(now)

	const nf = new Intl.NumberFormat(locale, { maximumFractionDigits: 1 })
	const muscleName = (mu: string) => MUSCLE_INFO[mu as Muscle]?.[lang] ?? mu
	const colorOf = (mu: string) => `var(--cat-${MUSCLES.indexOf(mu as Muscle) + 1})`
	const dayShort = new Intl.DateTimeFormat(locale, { day: 'numeric', month: 'short' })
	const shortOf = (day: string) => dayShort.format(localDate(day))
	/** «Petto 3,5 · Spalle 1» per chi non vede la figura. */
	const muscleText = (sets: Record<string, number>) => Object.entries(sets).sort((a, b) => b[1] - a[1]).map(([mu, n]) => `${muscleName(mu)} ${nf.format(n)}`).join(', ')

	// ---- 7.4, 7.5 report del mese e riepilogo dell'anno ----
	const months = $derived(reportMonths(ds, now))
	const years = $derived(yearReportYears(ds, now))

	// ---- 3.2 ultimi 7 giorni ----
	const week7 = $derived(lastDays(ds, 7, now))
	const letter = new Intl.DateTimeFormat(locale, { weekday: 'narrow' })
	const dayLabel = new Intl.DateTimeFormat(locale, { weekday: 'long', day: 'numeric', month: 'long' })
	const trained7 = $derived(week7.days.filter((d) => d.workouts > 0).length)
	const sets7 = $derived(week7.days.reduce((n, d) => n + d.sets, 0))

	// ---- 3.3 serie per muscolo ----
	type Span = '3m' | '6m' | '1y' | 'all'
	let span = $state<Span>('3m')
	let bucket = $state<Bucket>('week')
	const SPAN_DAYS: Record<Exclude<Span, 'all'>, number> = { '3m': 90, '6m': 180, '1y': 365 }
	const over = $derived(setsOverTime(ds, bucket, span === 'all' ? null : addDays(today, -SPAN_DAYS[span]), now))
	const list = $derived(Object.entries(over.totals).sort((a, b) => b[1] - a[1]).map(([id, total]) => ({ id, total })))
	// di base i tre più lavorati; appena tocchi una casella la scelta è tua
	let picked = $state<string[] | null>(null)
	const chosen = $derived(picked ?? list.slice(0, 3).map((x) => x.id))
	const toggle = (id: string) => { picked = chosen.includes(id) ? chosen.filter((x) => x !== id) : [...chosen, id] }
	const bucketLabel = (start: string) => bucket === 'year' ? start.slice(0, 4) : bucket === 'month' ? new Intl.DateTimeFormat(locale, { month: 'short', year: '2-digit' }).format(localDate(start)) : shortOf(start)
	const labels = $derived(over.buckets.map(bucketLabel))
	const lines = $derived(chosen.filter((id) => over.series[id]).map((id) => ({ id, name: muscleName(id), color: colorOf(id), values: over.series[id]! })))
	const band = $derived(over.buckets.map((b) => recommendedBand(b, bucket)))
	const linesSummary = $derived(lines.map((l) => t('{0}: {1} serie in tutto', l.name, nf.format(over.totals[l.id] ?? 0))).join('; '))

	// ---- 3.4 radar ----
	let rdays = $state(30)
	const cmp = $derived(comparePeriods(ds, rdays, now))
	const axes = MUSCLE_GROUPS.map((g) => GROUP_NAMES[g]!)
	const radarSummary = $derived(MUSCLE_GROUPS.map((g) => `${GROUP_NAMES[g]}: ${nf.format(cmp.current.groups[g])} ${t('contro')} ${nf.format(cmp.previous.groups[g])}`).join('; '))
	const signed = (n: number, f: (x: number) => string) => (n > 0 ? `+${f(n)}` : n < 0 ? `−${f(-n)}` : f(0))
	const tiles = $derived([
		{ name: t('Allenamenti'), value: String(cmp.current.workouts), d: cmp.delta.workouts, diff: signed(cmp.delta.workouts, String) },
		{ name: t('Durata'), value: duration(cmp.current.seconds), d: cmp.delta.seconds, diff: signed(cmp.delta.seconds, duration) },
		{ name: t('Volume'), value: V(cmp.current.volume), d: cmp.delta.volume, diff: signed(cmp.delta.volume, V) },
		{ name: t('Serie'), value: nf.format(cmp.current.sets), d: cmp.delta.sets, diff: signed(cmp.delta.sets, (x) => nf.format(x)) },
	])

	// ---- 3.5 mappa del corpo per settimana ----
	let weeksBack = $state(0)
	const week = $derived(addDays(startOfWeek(today), -7 * weeksBack))
	const oldest = $derived(ds.reduce((o, d) => (d.day < o ? d.day : o), today))
	const maxBack = $derived(daysBetween(startOfWeek(oldest), startOfWeek(today)) / 7)
	const wsets = $derived(weekMuscles(ds, week))
	const wlist = $derived(Object.entries(wsets).sort((a, b) => b[1] - a[1]))

	// ---- 3.6 esercizi principali ----
	let tdays = $state<number | null>(30)
	const top = $derived(topExercises(ds, tdays, 20, now).filter((x) => m.exById.has(x.exercise)).slice(0, 5))

	// ---- 3.7 progressi per esercizio ----
	const progress = $derived(exerciseProgress(ds, now).filter((p) => m.exById.has(p.exercise)))
	let allProgress = $state(false)

	// ---- record recenti (stavano in «Me») ----
	const latest = $derived(m.exercises.flatMap((e) => e.records.map((r) => ({ ...r, name: e.name, text: setText(e, r) }))).sort((a, b) => b.date - a.date).slice(0, 4))
</script>

<main class="screen no-tabs wide page" use:stagger>
	<div class="bar span">
		<button class="icon-btn" onclick={() => back('me')} aria-label={t('Indietro')}><Icon name="left" /></button>
		<h1 class="small">{t('Statistiche')}</h1>
		<span style="width:40px"></span>
	</div>

	{#if !ds.length}
		<div class="empty span">
			<div class="mid">{t('Ancora nessuna statistica')}</div>
			{t('Concludi il primo allenamento: qui vedrai le serie per muscolo, i progressi e come si distribuisce il lavoro.')}
			<div style="margin-top:16px"><button class="btn primary" onclick={() => go('allenamento')}>{t('Vai agli allenamenti')}</button></div>
		</div>
	{:else}
		<div class="blk">
			<div class="sec-title">{t('Report')}</div>
			<div class="card list">
				{#if months}<button class="item" onclick={() => go('me/statistiche/mese')}><Icon name="chart" size={22} /><div class="grow"><b>{t('Report del mese')}</b><div class="small muted">{t('Numeri, record e muscoli di un mese')}</div></div><Icon name="right" size={20} /></button>{/if}
				<button class="item" onclick={() => go('amici/classifiche')}><Icon name="users" size={22} /><div class="grow"><b>{t('Classifiche con gli amici')}</b><div class="small muted">{t('Gli esercizi in classifica fra te e i tuoi amici')}</div></div><Icon name="right" size={20} /></button>
				{#each years as y (y)}<button class="item" onclick={() => go(`me/statistiche/anno/${y}`)}><Icon name="trophy" size={22} /><div class="grow"><b>{t('Il tuo {0}', String(y))}</b><div class="small muted">{t('Il riepilogo dell\'anno, da sfogliare')}</div></div><Icon name="right" size={20} /></button>{/each}
			</div>
		</div>

		<div class="blk">
			<div class="sec-title">{t('Ultimi 7 giorni')}</div>
			<div class="card">
				<div class="strip">
					{#each week7.days as d (d.day)}
						<div class="sd" class:today={d.day === today} role="img" aria-label="{dayLabel.format(localDate(d.day))}: {d.workouts ? tn(d.workouts, '1 allenamento', '{0} allenamenti') : t('riposo')}">
							<span class="tiny faint">{letter.format(localDate(d.day))}</span>
							<i class:on={d.workouts > 0}>{#if d.workouts > 0}<Icon name="check" size={16} />{/if}</i>
						</div>
					{/each}
				</div>
				<div class="small muted center" style="margin:12px 0">{tn(trained7, '1 giorno di allenamento', '{0} giorni di allenamento')} · {tn(sets7, '1 serie', '{0} serie')}</div>
				<BodyMap sets={week7.muscles} label="{t('Muscoli allenati negli ultimi 7 giorni')}: {muscleText(week7.muscles) || t('nessuno')}" />
			</div>
		</div>

		<div class="blk">
			<div class="sec-title">{t('Serie per muscolo')}</div>
			<div class="card">
				<div class="seg" role="group" aria-label={t('Periodo')}>
					<button class:on={span === '3m'} aria-pressed={span === '3m'} onclick={() => (span = '3m')}>{t('3 mesi')}</button>
					<button class:on={span === '6m'} aria-pressed={span === '6m'} onclick={() => (span = '6m')}>{t('6 mesi')}</button>
					<button class:on={span === '1y'} aria-pressed={span === '1y'} onclick={() => (span = '1y')}>{t('1 anno')}</button>
					<button class:on={span === 'all'} aria-pressed={span === 'all'} onclick={() => (span = 'all')}>{t('Tutto')}</button>
				</div>
				<div class="seg" role="group" aria-label={t('Raggruppa per')} style="margin-top:8px">
					<button class:on={bucket === 'week'} aria-pressed={bucket === 'week'} onclick={() => (bucket = 'week')}>{t('Settimana')}</button>
					<button class:on={bucket === 'month'} aria-pressed={bucket === 'month'} onclick={() => (bucket = 'month')}>{t('Mese')}</button>
					<button class:on={bucket === 'year'} aria-pressed={bucket === 'year'} onclick={() => (bucket = 'year')}>{t('Anno')}</button>
				</div>
				{#if over.buckets.length >= 2 && list.length}
					<div style="margin-top:14px">
						<MultiLineChart {labels} series={lines} {band} format={(n) => nf.format(n)} label={t('Serie per muscolo nel tempo')} summary={linesSummary} />
					</div>
					<div class="small muted legend"><i class="bandkey"></i>{t('Fascia consigliata: {0}-{1} serie a settimana', RECOMMENDED_WEEKLY_SETS[0], RECOMMENDED_WEEKLY_SETS[1])}</div>
					<div class="list mlist">
						{#each list as x (x.id)}
							<label class="item mrow"><input class="chk" type="checkbox" checked={chosen.includes(x.id)} onchange={() => toggle(x.id)} />
								<i class="dot" style="background:{colorOf(x.id)}"></i><span class="grow ellipsis">{muscleName(x.id)}</span><b class="num">{nf.format(x.total)}</b></label>
						{/each}
					</div>
				{:else}
					<p class="small muted center" style="padding:24px 0 8px">{t('Servono almeno due periodi con serie: prova un intervallo più lungo o raggruppa per settimana.')}</p>
				{/if}
			</div>
		</div>

		<div class="blk">
			<div class="sec-title">{t('Dove va il lavoro')}</div>
			<div class="card">
				<div class="seg" role="group" aria-label={t('Periodo')}>
					{#each [[7, t('7 giorni')], [30, t('30 giorni')], [90, t('3 mesi')], [365, t('1 anno')]] as [d, name] (d)}
						<button class:on={rdays === d} aria-pressed={rdays === d} onclick={() => (rdays = d as number)}>{name}</button>
					{/each}
				</div>
				<div style="margin-top:8px">
					<Radar {axes} current={MUSCLE_GROUPS.map((g) => cmp.current.groups[g])} previous={MUSCLE_GROUPS.map((g) => cmp.previous.groups[g])} colors={MUSCLE_GROUPS.map((g) => `var(--${g})`)}
						label={t('Serie per gruppo muscolare, periodo attuale contro precedente')} summary={radarSummary} />
				</div>
				<div class="row small muted" style="justify-content:center;gap:var(--s-l)"><span class="key cur"></span>{t('Periodo attuale')}<span class="key prev"></span>{t('Precedente')}</div>
				<div class="tiles" style="margin-top:14px">
					{#each tiles as x (x.name)}
						<div class="tile2"><span class="small muted">{x.name}</span><b class="num">{x.value}</b><span class="badge" class:pos={x.d > 0}>{x.diff}</span></div>
					{/each}
				</div>
			</div>
		</div>

		<div class="blk">
			<div class="sec-title">{t('Mappa del corpo')}</div>
			<div class="card">
				<div class="row between">
					<button class="icon-btn" onclick={() => weeksBack++} disabled={weeksBack >= maxBack} aria-label={t('Settimana precedente')}><Icon name="left" /></button>
					<div class="center" aria-live="polite"><b>{weeksBack === 0 ? t('Questa settimana') : t('Settimana dal {0}', shortOf(week))}</b>{#if weeksBack > 0}<div class="tiny faint">{tn(weeksBack, '1 settimana fa', '{0} settimane fa')}</div>{/if}</div>
					<button class="icon-btn" onclick={() => weeksBack--} disabled={weeksBack <= 0} aria-label={t('Settimana successiva')}><Icon name="right" /></button>
				</div>
				<div style="margin:12px 0"><BodyMap sets={wsets} label="{t('Muscoli allenati in questa settimana')}: {muscleText(wsets) || t('nessuno')}" /></div>
				{#if wlist.length}
					<div class="list">
						{#each wlist as [mu, n] (mu)}
							<div class="item"><i class="dot" style="background:{colorOf(mu)}"></i><span class="grow ellipsis">{muscleName(mu)}</span><b class="num">{n === 1 ? t('1 serie') : t('{0} serie', nf.format(n))}</b></div>
						{/each}
					</div>
				{:else}
					<p class="small muted center">{t('Nessuna serie in questa settimana.')}</p>
				{/if}
			</div>
		</div>

		<div class="blk">
			<div class="sec-title">{t('Esercizi principali')}</div>
			<div class="card">
				<div class="seg" role="group" aria-label={t('Periodo')}>
					<button class:on={tdays === 30} aria-pressed={tdays === 30} onclick={() => (tdays = 30)}>{t('30 giorni')}</button>
					<button class:on={tdays === 90} aria-pressed={tdays === 90} onclick={() => (tdays = 90)}>{t('3 mesi')}</button>
					<button class:on={tdays === null} aria-pressed={tdays === null} onclick={() => (tdays = null)}>{t('Sempre')}</button>
				</div>
				{#if top.length}
					<div class="list" style="margin-top:var(--s-m)">
						{#each top as x (x.exercise)}
							{@const ex = m.exById.get(x.exercise)!}
							<button class="item" onclick={() => go(`macchinari/${x.exercise}`)}><Thumb {ex} /><div class="grow ellipsis" style="font-weight:600">{ex.name}</div><span class="small muted num">{tn(x.workouts, '1 volta', '{0} volte')}</span><Icon name="right" size={20} /></button>
						{/each}
					</div>
				{:else}
					<p class="small muted center" style="padding:16px 0 4px">{t('Nessun esercizio in questo periodo.')}</p>
				{/if}
			</div>
		</div>

		<div class="blk">
			<div class="sec-title">{t('Progressi per esercizio')}</div>
			<div class="card">
				{#if progress.length}
					<div class="small muted" style="margin-bottom:8px">{t('Ultime 4 settimane contro le 8 prima.')}</div>
					<div class="list">
						{#each allProgress ? progress : progress.slice(0, 6) as p (p.exercise)}
							{@const ex = m.exById.get(p.exercise)!}
							<button class="item" onclick={() => go(`macchinari/${p.exercise}`)} aria-label="{ex.name}{p.label ? ', ' + (p.label === 'growing' ? t('in crescita') : t('stabile')) : ''}">
								<div class="grow ellipsis" style="font-weight:600">{ex.name}</div>
								<Sparkline points={p.points} label={t('Andamento')} />
								{#if p.label}<span class="badge" class:pos={p.label === 'growing'}>{p.label === 'growing' ? t('In crescita') : t('Stabile')}</span>{:else}<span class="badge ph"></span>{/if}
							</button>
						{/each}
					</div>
					{#if progress.length > 6}<button class="btn block" style="margin-top:12px" onclick={() => (allProgress = !allProgress)} aria-expanded={allProgress}>{allProgress ? t('Mostra meno') : t('Mostra tutti ({0})', progress.length)}</button>{/if}
				{:else}
					<p class="small muted center" style="padding:16px 0 4px">{t('Nessun esercizio nelle ultime 12 settimane.')}</p>
				{/if}
			</div>
		</div>

		{#if latest.length}
			<div class="blk">
				<div class="sec-title">{t('Record recenti')}</div>
				<div class="card list">
					{#each latest as r (r.uuid)}
						<div class="item"><span class="trophy"><Icon name="trophy" size={18} /></span><div class="grow ellipsis"><b>{r.name}</b><div class="small muted">{relDay(r.date)}</div></div><b class="num">{r.text}</b></div>
					{/each}
				</div>
			</div>
		{/if}
	{/if}
</main>

<style>
	.strip { display: flex; justify-content: space-between; gap: var(--s-xs); }
	.sd { flex: 1; display: flex; flex-direction: column; align-items: center; gap: var(--s-xs); }
	.sd i { width: 32px; height: 32px; border-radius: 50%; display: grid; place-items: center; background: var(--card-strong); color: var(--on-accent); }
	.sd i.on { background: var(--accent); }
	.sd.today i { box-shadow: 0 0 0 2px var(--bg), 0 0 0 4px var(--text-3); }
	.sd.today i.on { box-shadow: 0 0 0 2px var(--bg), 0 0 0 4px var(--accent); }
	.legend { display: flex; align-items: center; gap: var(--s-s); margin-top: var(--s-m); }
	.bandkey { width: 18px; height: 10px; border-radius: 3px; background: var(--band); border: 1px dashed var(--band-edge); flex: none; }
	.mlist { margin-top: var(--s-s); }
	.mrow { min-height: 44px; cursor: pointer; }
	.chk { width: 20px; height: 20px; accent-color: var(--accent); flex: none; margin: 0; }
	.dot { width: 10px; height: 10px; border-radius: 50%; display: inline-block; flex: none; }
	.key { width: 18px; height: 0; border-top: 3px solid var(--accent); display: inline-block; }
	.key.prev { border-top: 2px dashed var(--text-3); }
	.tile2 { display: flex; flex-direction: column; gap: 2px; align-items: flex-start; padding: var(--s-m); border-radius: var(--r-s); background: var(--card); border: 1px solid var(--stroke); }
	.tile2 b { font-size: var(--fs-title); letter-spacing: -0.02em; }
	.icon-btn[disabled] { opacity: 0.35; pointer-events: none; }
	.trophy { width: 34px; height: 34px; border-radius: 10px; display: grid; place-items: center; background: var(--card-strong); color: var(--gold); flex: none; }
	.badge.ph { background: none; min-width: 78px; }
</style>
