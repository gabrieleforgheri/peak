<script lang="ts">
	import { MUSCLE_GROUPS } from '@common/docs.ts'
	import { MUSCLES, MUSCLE_INFO, type Muscle } from '@common/muscle-info.ts'
	import { yearReport, yearReportAvailable } from '@common/reports.ts'
	import { localDate } from '@common/statistics.ts'
	import { GROUP_NAMES, V, duration } from '../lib/fmt.ts'
	import { setText } from '../lib/exstats.ts'
	import { lang, locale, t, tn } from '../lib/i18n.ts'
	import { back } from '../lib/router.svelte.ts'
	import { celebrated } from '../lib/fx.ts'
	import { noticeKey } from '@common/reports.ts'
	import type { ShareBox, ShareCard, SharePalette } from '../lib/share-image.ts'
	import { getDigests } from '../lib/statistics.svelte.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import type { SetItem } from '../lib/types.ts'
	import Icon from '../components/Icon.svelte'
	import MonthBars from '../components/MonthBars.svelte'
	import Radar from '../components/Radar.svelte'
	import ShareImageSheet from '../components/ShareImageSheet.svelte'

	/** «Il tuo anno»: schede a tutto schermo da sfogliare (tocco a sinistra e a destra, trascinamento, frecce), ognuna si salva come immagine. */
	let { year }: { year: number } = $props()

	const m = $derived(getModel())
	const ds = $derived(getDigests())
	const now = Date.now()
	const nf = new Intl.NumberFormat(locale, { maximumFractionDigits: 1 })
	const ok = $derived(yearReportAvailable(ds, year, now))
	const records = $derived(m.exercises.flatMap((e) => e.records))
	const r = $derived(yearReport(ds, records, year, now))

	// aprire il riepilogo lo segna come visto: l'avviso in «Allenamento» non torna
	$effect(() => { if (ok) celebrated.markReport(noticeKey('year', year)) })

	const dayLong = new Intl.DateTimeFormat(locale, { day: 'numeric', month: 'long' })
	const monthLong = new Intl.DateTimeFormat(locale, { month: 'long' })
	const monthYear = new Intl.DateTimeFormat(locale, { month: 'long', year: 'numeric' })
	const weekShort = new Intl.DateTimeFormat(locale, { day: 'numeric', month: 'short' })
	const cap = (s: string) => s.charAt(0).toUpperCase() + s.slice(1)
	const muscleName = (mu: string) => MUSCLE_INFO[mu as Muscle]?.[lang] ?? mu
	const colorOf = (mu: string) => `var(--cat-${MUSCLES.indexOf(mu as Muscle) + 1})`
	const best = $derived(r.bestMonth ? r.months.find((x) => x.month === r.bestMonth)! : null)
	const bestName = $derived(r.bestMonth ? cap(monthLong.format(localDate(`${r.bestMonth}-01`))) : '')
	const streakText = $derived(r.streak && r.streak.weeks > 1 ? t('dal {0} al {1}', weekShort.format(localDate(r.streak.from)), weekShort.format(localDate(r.streak.to))) : '')
	const muscleList = $derived(Object.entries(r.muscles).sort((a, b) => b[1] - a[1]).slice(0, 6).map(([id, n]) => ({ id, n })))
	const mtop = $derived(Math.max(1, ...muscleList.map((x) => x.n)))
	const top = $derived(r.exercises.flatMap((x) => { const ex = m.exById.get(x.exercise); return ex ? [{ ...x, ex }] : [] }))
	const recs = $derived(r.records.flatMap((x) => { const ex = m.exById.get(x.exercise); return ex ? [{ id: x.uuid, name: ex.name, text: setText(ex, { weight: x.weight, reps: x.reps, seconds: x.seconds, distance: x.distance, singleArm: false } as SetItem) }] : [] }).reverse().slice(0, 6))
	const radarSummary = $derived(MUSCLE_GROUPS.map((g) => `${GROUP_NAMES[g]}: ${nf.format(r.groups[g])}`).join('; '))
	const axes = MUSCLE_GROUPS.map((g) => GROUP_NAMES[g]!)

	type Kind = 'intro' | 'totals' | 'days' | 'best' | 'muscles' | 'exercises' | 'records'
	const kinds = $derived<Kind[]>(['intro', 'totals', 'days', 'best', 'muscles', ...(top.length ? ['exercises' as const] : []), ...(recs.length ? ['records' as const] : [])])
	let at = $state(0)
	let dir = $state<'fwd' | 'back'>('fwd')
	const kind = $derived(kinds[Math.min(at, kinds.length - 1)]!)
	const go = (n: number) => { if (n < 0 || n >= kinds.length || n === at) return; dir = n > at ? 'fwd' : 'back'; at = n }
	const close = () => back('me/statistiche')

	// ---- gesti: tocco a sinistra = indietro, altrove = avanti; trascinando in orizzontale si cambia scheda ----
	let down: { x: number; y: number } | null = null
	const onDown = (e: PointerEvent) => { down = { x: e.clientX, y: e.clientY } }
	function onUp(e: PointerEvent) {
		if (!down) return
		const dx = e.clientX - down.x, dy = e.clientY - down.y
		down = null
		if (Math.abs(dx) > 48 && Math.abs(dx) > Math.abs(dy)) return go(at + (dx < 0 ? 1 : -1))
		if (Math.abs(dx) > 10 || Math.abs(dy) > 10) return
		const box = (e.currentTarget as HTMLElement).getBoundingClientRect()
		go(at + (e.clientX - box.left < box.width / 3 ? -1 : 1))
	}
	function onKey(e: KeyboardEvent) {
		if (sharing || e.metaKey || e.ctrlKey || e.altKey) return
		if (e.key === 'ArrowRight') go(at + 1)
		else if (e.key === 'ArrowLeft') go(at - 1)
		else if (e.key === 'Escape') close()
	}

	// ---- condividere la scheda che si vede ----
	let sharing = $state(false)
	const barsPaint = (pick: (b: (typeof r.months)[number]) => number, mark: string | null) => (ctx: CanvasRenderingContext2D, box: ShareBox, p: SharePalette) => {
		const top = Math.max(1, ...r.months.map(pick)), gap = 14, w = (box.w - gap * 11) / 12, h = box.h - 30
		r.months.forEach((b, i) => {
			const v = pick(b), bh = v ? Math.max(8, (v / top) * h) : 6
			ctx.fillStyle = (mark === null ? v > 0 : b.month === mark) ? p.accent : p.stroke
			ctx.beginPath(); ctx.roundRect(box.x + i * (w + gap), box.y + h - bh, w, bh, 8); ctx.fill()
		})
	}
	const first = $derived(r.first ? dayLong.format(localDate(r.first.day)) : '')
	const last = $derived(r.last ? dayLong.format(localDate(r.last.day)) : '')
	const cards = $derived<Record<Kind, ShareCard>>({
		intro: { title: t('Il mio {0}', String(year)), subtitle: t('dal {0} al {1}', first, last), stats: [{ value: String(r.totals.workouts), label: t('Allenamenti') }] },
		totals: { title: t('Il mio {0}', String(year)), stats: [
			{ value: String(r.totals.workouts), label: t('Allenamenti') }, { value: duration(r.totals.seconds), label: t('Durata') },
			{ value: V(r.totals.volume), label: t('Volume') }, { value: nf.format(r.totals.sets), label: t('Serie') }] },
		days: { title: t('Costanza'), subtitle: String(year), stats: [
			{ value: String(r.trainedDays), label: t('Giorni di allenamento') },
			{ value: String(r.streak?.weeks ?? 0), label: t('Settimane di fila'), note: streakText }], draw: { height: 230, paint: barsPaint((b) => b.workouts, null) } },
		best: { title: bestName, subtitle: t('Il mio mese migliore'), stats: best ? [{ value: String(best.workouts), label: t('Allenamenti') }, { value: V(best.volume), label: t('Volume') }] : [], draw: { height: 230, paint: barsPaint((b) => b.workouts, r.bestMonth) } },
		muscles: { title: t('Dove è andato il lavoro'), subtitle: String(year), listTitle: t('Serie per muscolo'), list: muscleList.map((x) => ({ label: muscleName(x.id), value: nf.format(x.n) })) },
		exercises: { title: t('Esercizi principali'), subtitle: String(year), list: top.map((x) => ({ label: x.ex.name, value: tn(x.workouts, '1 volta', '{0} volte') })) },
		records: { title: t('Record'), subtitle: String(year), list: recs.map((x) => ({ label: x.name, value: x.text })) },
	})
</script>

<svelte:window onkeydown={onKey} />

{#if !ok}
	<main class="screen no-tabs wide page">
		<div class="bar span">
			<button class="icon-btn" onclick={close} aria-label={t('Indietro')}><Icon name="left" /></button>
			<h1 class="small">{t('Il tuo anno')}</h1>
			<span class="sp"></span>
		</div>
		<div class="empty span">
			<div class="mid">{t('Il riepilogo del {0} non c\'è ancora', String(year))}</div>
			{t('Serve almeno {0} allenamenti nell\'anno; il riepilogo dell\'anno in corso arriva a dicembre.', '12')}
		</div>
	</main>
{:else}
	<div class="yr" role="region" aria-label={t('Il tuo anno')}>
		<div class="top">
			<div class="prog" role="progressbar" aria-valuemin={1} aria-valuemax={kinds.length} aria-valuenow={at + 1} aria-label={t('Scheda {0} di {1}', String(at + 1), String(kinds.length))}>
				{#each kinds as k, i (k)}<i class:done={i <= at}></i>{/each}
			</div>
			<div class="head">
				<b>{t('Il tuo {0}', String(year))}</b>
				<button class="icon-btn" onclick={close} aria-label={t('Chiudi')}><Icon name="x" /></button>
			</div>
		</div>

		<!-- svelte-ignore a11y_no_static_element_interactions -->
		<div class="stage" onpointerdown={onDown} onpointerup={onUp} onpointercancel={() => (down = null)}>
			{#key kind}
				<section class="slide {dir}" aria-live="polite">
					{#if kind === 'intro'}
						<div class="kicker">{t('Il tuo anno in allenamento')}</div>
						<div class="huge">{year}</div>
						<div class="big num">{tn(r.totals.workouts, '1 allenamento', '{0} allenamenti')}</div>
						<p class="muted">{t('Dal {0} al {1}', first, last)}</p>
					{:else if kind === 'totals'}
						<div class="kicker">{t('In tutto')}</div>
						<div class="tiles">
							{#each cards.totals.stats ?? [] as x (x.label)}<div class="tile"><b class="num">{x.value}</b><span class="muted">{x.label}</span></div>{/each}
						</div>
					{:else if kind === 'days'}
						<div class="kicker">{t('Costanza')}</div>
						<div class="huge">{r.trainedDays}</div>
						<div class="big">{tn(r.trainedDays, 'giorno di allenamento', 'giorni di allenamento')}</div>
						{#if r.streak}<p class="muted">{tn(r.streak.weeks, 'Al massimo 1 settimana di fila', 'Al massimo {0} settimane di fila')}{streakText ? `, ${streakText}` : ''}</p>{/if}
						<div class="mbars"><MonthBars months={r.months.map((x) => ({ month: x.month, value: x.workouts }))} selected="" format={(n) => String(Math.round(n))} label={t('Allenamenti per mese')} /></div>
					{:else if kind === 'best'}
						<div class="kicker">{t('Il mese migliore')}</div>
						<div class="huge small">{bestName}</div>
						{#if best}<div class="big num">{tn(best.workouts, '1 allenamento', '{0} allenamenti')}</div><p class="muted">{V(best.volume)} · {duration(best.seconds)}</p>{/if}
						<div class="mbars"><MonthBars months={r.months.map((x) => ({ month: x.month, value: x.workouts }))} selected={r.bestMonth ?? ''} format={(n) => String(Math.round(n))} label={t('Allenamenti per mese')} /></div>
					{:else if kind === 'muscles'}
						<div class="kicker">{t('Dove è andato il lavoro')}</div>
						<Radar {axes} current={MUSCLE_GROUPS.map((g) => r.groups[g])} colors={MUSCLE_GROUPS.map((g) => `var(--${g})`)} label={t('Serie per gruppo muscolare')} summary={radarSummary} />
						<div class="list">
							{#each muscleList as x (x.id)}
								<div class="mrow"><i class="dot" style="background:{colorOf(x.id)}"></i><span class="ellipsis">{muscleName(x.id)}</span><span class="mbar" aria-hidden="true"><i style="width:{(x.n / mtop) * 100}%;background:{colorOf(x.id)}"></i></span><b class="num">{nf.format(x.n)}</b></div>
							{/each}
						</div>
					{:else if kind === 'exercises'}
						<div class="kicker">{t('Esercizi principali')}</div>
						<ol class="rank">
							{#each top as x, i (x.exercise)}<li><span class="pos num">{i + 1}</span><span class="ellipsis grow">{x.ex.name}</span><span class="muted num">{tn(x.workouts, '1 volta', '{0} volte')}</span></li>{/each}
						</ol>
					{:else}
						<div class="kicker">{t('Record')}</div>
						<div class="huge">{r.records.length}</div>
						<ol class="rank">
							{#each recs as x (x.id)}<li><span class="trophy"><Icon name="trophy" size={18} /></span><span class="ellipsis grow">{x.name}</span><b class="num">{x.text}</b></li>{/each}
						</ol>
					{/if}
				</section>
			{/key}
		</div>

		<div class="foot">
			<button class="btn block" onclick={() => (sharing = true)}><Icon name="share" size={20} />{t('Salva come immagine')}</button>
		</div>
	</div>
	{#if sharing}<ShareImageSheet card={cards[kind]} filename="peak-{year}-{kind}" onclose={() => (sharing = false)} />{/if}
{/if}

<style>
	.sp { width: var(--s-xxl); }
	.yr { position: fixed; inset: 0; z-index: 30; display: flex; flex-direction: column; background: radial-gradient(circle at 50% 0%, color-mix(in srgb, var(--accent) 16%, transparent), transparent 70%), var(--bg); padding: env(safe-area-inset-top) max(var(--pad), env(safe-area-inset-right)) env(safe-area-inset-bottom) max(var(--pad), env(safe-area-inset-left)); }
	.top { padding-top: var(--s-m); }
	.prog { display: flex; gap: var(--s-xs); }
	.prog i { flex: 1; height: var(--s-xs); border-radius: var(--s-xs); background: var(--card-strong); transition: background-color var(--dur-2) var(--ease-out); }
	.prog i.done { background: var(--accent); }
	.head { display: flex; align-items: center; justify-content: space-between; margin: var(--s-s) 0; }
	.stage { flex: 1; min-height: 0; overflow-x: hidden; overflow-y: auto; display: flex; align-items: safe center; touch-action: pan-y; user-select: none; -webkit-user-select: none; cursor: pointer; width: 100%; max-width: 560px; margin: 0 auto; }
	.slide { width: 100%; display: flex; flex-direction: column; gap: var(--s-m); animation: slide-fwd var(--dur-3) var(--ease-out); }
	.slide.back { animation-name: slide-back; }
	@keyframes slide-fwd { from { opacity: 0; transform: translateX(var(--s-xl)); } to { opacity: 1; transform: none; } }
	@keyframes slide-back { from { opacity: 0; transform: translateX(calc(var(--s-xl) * -1)); } to { opacity: 1; transform: none; } }
	.kicker { font-size: var(--fs-footnote); font-weight: 800; letter-spacing: 0.08em; text-transform: uppercase; color: var(--accent); }
	.huge { font-size: calc(var(--fs-display) * 2.6); font-weight: 800; line-height: 1; letter-spacing: -0.03em; }
	.huge.small { font-size: calc(var(--fs-display) * 1.5); text-transform: capitalize; }
	.big { font-size: var(--fs-title); font-weight: 700; }
	p { margin: 0; }
	.tiles { gap: var(--s-l); }
	.tile { display: flex; flex-direction: column; gap: var(--s-xs); padding: var(--s-l); border-radius: var(--r-s); background: var(--card); border: 1px solid var(--stroke); }
	.tile b { font-size: calc(var(--fs-display) * 1.2); letter-spacing: -0.02em; line-height: 1.1; overflow-wrap: anywhere; }
	.mbars { margin-top: var(--s-m); pointer-events: none; }
	.list { display: flex; flex-direction: column; gap: var(--s-s); }
	.mrow { display: flex; align-items: center; gap: var(--s-s); }
	.mrow > span:first-of-type { flex: 0 0 34%; }
	.dot { width: var(--s-s); height: var(--s-s); border-radius: 50%; flex: none; }
	.mbar { flex: 1; height: var(--s-s); border-radius: var(--s-xs); background: var(--card-strong); overflow: hidden; }
	.mbar i { display: block; height: 100%; border-radius: var(--s-xs); }
	.rank { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: var(--s-s); }
	.rank li { display: flex; align-items: center; gap: var(--s-m); padding: var(--s-m) var(--s-l); border-radius: var(--r-s); background: var(--card); border: 1px solid var(--stroke); font-weight: 600; }
	.pos { width: var(--s-xl); color: var(--accent); font-weight: 800; }
	.trophy { color: var(--gold); display: grid; place-items: center; flex: none; }
	.grow { flex: 1; min-width: 0; }
	.foot { padding: var(--s-m) 0 var(--s-l); width: 100%; max-width: 560px; margin: 0 auto; }
	@media (prefers-reduced-motion: reduce) { .slide { animation: none; } .prog i { transition: none; } }
</style>
