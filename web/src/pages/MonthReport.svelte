<script lang="ts">
	import { MUSCLE_GROUPS } from '@common/docs.ts'
	import { MUSCLES, MUSCLE_INFO, type Muscle } from '@common/muscle-info.ts'
	import { addMonths, monthOf, monthReport, noticeKey, reportMonths } from '@common/reports.ts'
	import { dayKey, localDate } from '@common/statistics.ts'
	import { GROUP_NAMES, V, duration } from '../lib/fmt.ts'
	import { setText } from '../lib/exstats.ts'
	import { lang, locale, t, tn } from '../lib/i18n.ts'
	import { back, go } from '../lib/router.svelte.ts'
	import { celebrated, stagger } from '../lib/fx.ts'
	import type { ShareCard } from '../lib/share-image.ts'
	import { getDigests } from '../lib/statistics.svelte.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import type { SetItem, Wk } from '../lib/types.ts'
	import Icon from '../components/Icon.svelte'
	import MonthBars from '../components/MonthBars.svelte'
	import MonthGrid from '../components/MonthGrid.svelte'
	import Radar from '../components/Radar.svelte'
	import ShareImageSheet from '../components/ShareImageSheet.svelte'
	import Thumb from '../components/Thumb.svelte'
	import type { SharePalette, ShareBox } from '../lib/share-image.ts'

	let { month: asked = '' }: { month?: string } = $props()

	const m = $derived(getModel())
	const ds = $derived(getDigests())
	const now = Date.now()
	const today = dayKey(now)
	const thisMonth = monthOf(today)
	const nf = new Intl.NumberFormat(locale, { maximumFractionDigits: 1 })

	const range = $derived(reportMonths(ds, now))
	const valid = (s: string) => /^\d{4}-(0[1-9]|1[0-2])$/.test(s) && s <= thisMonth
	// di base il mese appena finito se ha allenamenti, altrimenti questo
	const start = (): string => {
		if (valid(asked)) return asked
		const prev = addMonths(thisMonth, -1)
		return getDigests().some((d) => monthOf(d.day) === prev) ? prev : thisMonth
	}
	let month = $state(start())
	const prevOk = $derived(!!range && month > range.first)
	const nextOk = $derived(month < thisMonth)

	// aprire il report di un mese lo segna come visto: l'avviso in «Allenamento» non torna
	$effect(() => { celebrated.markReport(noticeKey('month', month)) })

	const records = $derived(m.exercises.flatMap((e) => e.records))
	const r = $derived(monthReport(ds, records, month, now))
	const cmp = $derived(r.compare)
	const empty = $derived(cmp.current.workouts === 0)

	const monthLong = new Intl.DateTimeFormat(locale, { month: 'long', year: 'numeric' })
	const monthName = new Intl.DateTimeFormat(locale, { month: 'long' })
	const nameOfMonth = (s: string) => monthLong.format(localDate(`${s}-01`))
	const heading = $derived(nameOfMonth(month))
	const prevName = $derived(monthName.format(localDate(`${addMonths(month, -1)}-01`)))

	// ---- barre: gli ultimi 12 mesi, a scelta ----
	type Metric = 'workouts' | 'seconds' | 'volume' | 'sets'
	let metric = $state<Metric>('workouts')
	const METRICS: { id: Metric; name: () => string; label: () => string; format: (n: number) => string }[] = [
		{ id: 'workouts', name: () => t('Allenamenti'), label: () => t('Allenamenti per mese'), format: (n) => String(Math.round(n)) },
		{ id: 'seconds', name: () => t('Durata'), label: () => t('Durata per mese'), format: (n) => duration(n) },
		{ id: 'volume', name: () => t('Volume'), label: () => t('Volume sollevato per mese'), format: (n) => V(n) },
		{ id: 'sets', name: () => t('Serie'), label: () => t('Serie per mese'), format: (n) => nf.format(n) },
	]
	const cur = $derived(METRICS.find((x) => x.id === metric)!)
	const bars = $derived(r.bars.map((b) => ({ month: b.month, value: b[metric] })))
	const barsSummary = $derived(bars.map((b) => `${nameOfMonth(b.month)}: ${cur.format(b.value)}`).join('; '))

	// ---- quattro riquadri con la differenza dal mese prima ----
	const signed = (n: number, f: (x: number) => string) => (n > 0 ? `+${f(n)}` : n < 0 ? `−${f(-n)}` : f(0))
	const tiles = $derived([
		{ name: t('Allenamenti'), value: String(cmp.current.workouts), d: cmp.delta.workouts, diff: signed(cmp.delta.workouts, String) },
		{ name: t('Durata'), value: duration(cmp.current.seconds), d: cmp.delta.seconds, diff: signed(cmp.delta.seconds, duration) },
		{ name: t('Volume'), value: V(cmp.current.volume), d: cmp.delta.volume, diff: signed(cmp.delta.volume, V) },
		{ name: t('Serie'), value: nf.format(cmp.current.sets), d: cmp.delta.sets, diff: signed(cmp.delta.sets, (x) => nf.format(x)) },
	])

	// ---- record ----
	const dayShort = new Intl.DateTimeFormat(locale, { day: 'numeric', month: 'short' })
	const recs = $derived(r.records.flatMap((x) => { const ex = m.exById.get(x.exercise); return ex ? [{ id: x.uuid, ex, date: x.date, text: setText(ex, { weight: x.weight, reps: x.reps, seconds: x.seconds, distance: x.distance, singleArm: false } as SetItem) }] : [] }).reverse())

	// ---- calendario del mese ----
	const finished = $derived(m.workouts.filter((w) => !w.isActive))
	const nameOf = (w: Wk): string => w.name.trim() || w.focus.split(',').filter(Boolean).map((g) => GROUP_NAMES[g] ?? g).join(', ') || t('Allenamento')
	const inMonth = $derived(finished.filter((w) => monthOf(dayKey(w.dateMs)) === month).sort((a, b) => a.dateMs - b.dateMs))
	const names = $derived.by(() => {
		const out = new Map<string, string[]>()
		for (const w of inMonth) { const k = dayKey(w.dateMs); out.set(k, [...(out.get(k) ?? []), nameOf(w)]) }
		return out
	})
	const pick = (day: string) => { const w = inMonth.find((x) => dayKey(x.dateMs) === day); if (w) go(`allenamento/${w.uuid}/dettaglio`) }

	// ---- radar e serie per muscolo ----
	const axes = MUSCLE_GROUPS.map((g) => GROUP_NAMES[g]!)
	const radarSummary = $derived(MUSCLE_GROUPS.map((g) => `${GROUP_NAMES[g]}: ${nf.format(cmp.current.groups[g])} ${t('contro')} ${nf.format(cmp.previous.groups[g])}`).join('; '))
	const muscleName = (mu: string) => MUSCLE_INFO[mu as Muscle]?.[lang] ?? mu
	const colorOf = (mu: string) => `var(--cat-${MUSCLES.indexOf(mu as Muscle) + 1})`
	const muscleList = $derived(Object.entries(r.muscles).sort((a, b) => b[1] - a[1]).map(([id, n]) => ({ id, n })))
	const mtop = $derived(Math.max(1, ...muscleList.map((x) => x.n)))

	// ---- esercizi principali ----
	const top = $derived(r.exercises.flatMap((x) => { const ex = m.exById.get(x.exercise); return ex ? [{ ...x, ex }] : [] }))

	// ---- condividere ----
	let sharing = $state(false)
	const shareCard = $derived<ShareCard>({
		title: heading.charAt(0).toUpperCase() + heading.slice(1),
		subtitle: t('Il mio mese'),
		stats: tiles.map((x) => ({ value: x.value, label: x.name, note: cmp.previous.workouts ? t('{0} su {1}', x.diff, prevName) : undefined })),
		listTitle: t('Esercizi principali'),
		list: top.slice(0, 3).map((x) => ({ label: x.ex.name, value: tn(x.workouts, '1 volta', '{0} volte') })),
		draw: { height: 230, paint: paintBars },
	})
	function paintBars(ctx: CanvasRenderingContext2D, box: ShareBox, p: SharePalette) {
		const vals = r.bars.map((b) => b.workouts), top = Math.max(1, ...vals)
		const gap = 14, w = (box.w - gap * 11) / 12, h = box.h - 30
		r.bars.forEach((b, i) => {
			const bh = b.workouts ? Math.max(8, (b.workouts / top) * h) : 6
			ctx.fillStyle = b.month === month ? p.accent : p.stroke
			ctx.beginPath(); ctx.roundRect(box.x + i * (w + gap), box.y + h - bh, w, bh, 8); ctx.fill()
		})
	}
</script>

<main class="screen no-tabs wide page" use:stagger>
	<div class="bar span">
		<button class="icon-btn" onclick={() => back('me/statistiche')} aria-label={t('Indietro')}><Icon name="left" /></button>
		<h1 class="small">{t('Report del mese')}</h1>
		{#if !empty}<button class="icon-btn" onclick={() => (sharing = true)} aria-label={t('Condividi')}><Icon name="share" /></button>{:else}<span style="width:40px"></span>{/if}
	</div>

	{#if !range}
		<div class="empty span">
			<div class="mid">{t('Ancora nessun report')}</div>
			{t('Concludi il primo allenamento: a fine mese qui troverai i numeri del mese.')}
			<div style="margin-top:16px"><button class="btn primary" onclick={() => go('allenamento')}>{t('Vai agli allenamenti')}</button></div>
		</div>
	{:else}
		<div class="row between nav span">
			<button class="icon-btn" onclick={() => (month = addMonths(month, -1))} disabled={!prevOk} aria-label={t('Mese precedente')}><Icon name="left" /></button>
			<div class="center" aria-live="polite"><b class="cap">{heading}</b>{#if r.partial}<div class="tiny faint">{t('Mese in corso')}</div>{/if}</div>
			<button class="icon-btn" onclick={() => (month = addMonths(month, 1))} disabled={!nextOk} aria-label={t('Mese successivo')}><Icon name="right" /></button>
		</div>

		<div class="blk">
			<div class="sec-title">{t('Ultimi 12 mesi')}</div>
			<div class="card">
				<div class="chips scroll" role="group" aria-label={t('Cosa mostrare')} style="margin-bottom:var(--s-m)">
					{#each METRICS as x (x.id)}<button class="chip" class:on={metric === x.id} aria-pressed={metric === x.id} onclick={() => (metric = x.id)}>{x.name()}</button>{/each}
				</div>
				<MonthBars months={bars} selected={month} format={cur.format} label={cur.label()} summary={barsSummary} onpick={(mo) => (month = mo)} />
			</div>
		</div>

		{#if empty}
			<div class="empty span">
				<div class="mid">{t('Nessun allenamento in {0}', heading)}</div>
				{t('Scegli un altro mese, o tocca una barra.')}
			</div>
		{:else}
			<div class="blk">
				<div class="sec-title">{t('Il mese in numeri')}</div>
				<div class="card">
					<div class="tiles">
						{#each tiles as x (x.name)}
							<div class="tile2"><span class="small muted">{x.name}</span><b class="num">{x.value}</b><span class="badge" class:pos={x.d > 0}>{x.diff}</span></div>
						{/each}
					</div>
					<p class="tiny faint center" style="margin:var(--s-m) 0 0">{cmp.previous.workouts ? t('La differenza è con {0}.', prevName) : t('Il mese prima non hai fatto allenamenti.')}</p>
				</div>
			</div>

			<div class="blk">
				<div class="sec-title">{t('Record')}</div>
				<div class="card">
					{#if recs.length}
						<div class="list">
							{#each recs as x (x.id)}
								<button class="item" onclick={() => go(`macchinari/${x.ex.uuid}`)}><span class="trophy"><Icon name="trophy" size={18} /></span><div class="grow ellipsis"><b>{x.ex.name}</b><div class="small muted">{dayShort.format(x.date)}</div></div><b class="num">{x.text}</b></button>
							{/each}
						</div>
					{:else}
						<p class="small muted center" style="padding:var(--s-m) 0 0">{t('Nessun record questo mese.')}</p>
					{/if}
				</div>
			</div>

			<div class="blk">
				<div class="sec-title">{t('Calendario')}</div>
				<div class="card">
					<MonthGrid year={Number(month.slice(0, 4))} month={Number(month.slice(5))} first={m.settings.weekStart} {names} {today} onpick={pick} />
					<p class="small muted center" style="margin:var(--s-m) 0 0">{tn(r.days.length, '1 giorno di allenamento', '{0} giorni di allenamento')}</p>
				</div>
			</div>

			<div class="blk">
				<div class="sec-title">{t('Dove è andato il lavoro')}</div>
				<div class="card">
					<Radar {axes} current={MUSCLE_GROUPS.map((g) => cmp.current.groups[g])} previous={MUSCLE_GROUPS.map((g) => cmp.previous.groups[g])} colors={MUSCLE_GROUPS.map((g) => `var(--${g})`)}
						label={t('Serie per gruppo muscolare, mese contro mese prima')} summary={radarSummary} />
					<div class="row small muted" style="justify-content:center;gap:var(--s-l)"><span class="key cur"></span>{nameOfMonth(month)}<span class="key prev"></span>{prevName}</div>
				</div>
			</div>

			<div class="blk">
				<div class="sec-title">{t('Serie per muscolo')}</div>
				<div class="card">
					{#if muscleList.length}
						<div class="list">
							{#each muscleList as x (x.id)}
								<div class="item mrow"><i class="dot" style="background:{colorOf(x.id)}"></i><span class="mname ellipsis">{muscleName(x.id)}</span><span class="mbar" aria-hidden="true"><i style="width:{(x.n / mtop) * 100}%;background:{colorOf(x.id)}"></i></span><b class="num mval">{nf.format(x.n)}</b></div>
							{/each}
						</div>
					{:else}
						<p class="small muted center">{t('Nessuna serie in questo mese.')}</p>
					{/if}
				</div>
			</div>

			<div class="blk">
				<div class="sec-title">{t('Esercizi principali')}</div>
				<div class="card">
					{#if top.length}
						<div class="list">
							{#each top as x (x.exercise)}
								<button class="item" onclick={() => go(`macchinari/${x.exercise}`)}><Thumb ex={x.ex} /><div class="grow ellipsis" style="font-weight:600">{x.ex.name}</div><span class="small muted num">{tn(x.workouts, '1 volta', '{0} volte')}</span><Icon name="right" size={20} /></button>
							{/each}
						</div>
					{:else}
						<p class="small muted center">{t('Nessun esercizio in questo mese.')}</p>
					{/if}
				</div>
			</div>

			<div class="span"><button class="btn primary block" onclick={() => (sharing = true)}><Icon name="share" size={20} />{t('Condividi il report')}</button></div>
		{/if}
	{/if}
</main>

{#if sharing}<ShareImageSheet card={shareCard} filename="peak-{month}" onclose={() => (sharing = false)} />{/if}

<style>
	.nav { margin: var(--s-xs) 0; }
	.cap { display: inline-block; font-size: var(--fs-subhead); }
	.cap::first-letter { text-transform: uppercase; }
	.icon-btn[disabled] { opacity: 0.35; pointer-events: none; }
	.tile2 { display: flex; flex-direction: column; gap: 2px; align-items: flex-start; padding: var(--s-m); border-radius: var(--r-s); background: var(--card); border: 1px solid var(--stroke); }
	.tile2 b { font-size: var(--fs-title); letter-spacing: -0.02em; }
	.trophy { width: 34px; height: 34px; border-radius: 10px; display: grid; place-items: center; background: var(--card-strong); color: var(--gold); flex: none; }
	.key { width: 18px; height: 0; border-top: 3px solid var(--accent); display: inline-block; }
	.key.prev { border-top: 2px dashed var(--text-3); }
	.dot { width: 10px; height: 10px; border-radius: 50%; display: inline-block; flex: none; }
	.mrow { min-height: 40px; }
	.mname { flex: 0 0 34%; }
	.mbar { flex: 1; height: 8px; border-radius: 4px; background: var(--card-strong); overflow: hidden; }
	.mbar i { display: block; height: 100%; border-radius: 4px; }
	.mval { min-width: 2.5em; text-align: right; }
</style>
