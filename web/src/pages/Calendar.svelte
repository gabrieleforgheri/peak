<script lang="ts">
	import { startPastWorkout } from '../lib/actions.ts'
	import { weeklyStreak } from '@common/stats.ts'
	import { dayKey, restDays, workoutsByDay, yearOverview } from '@common/statistics.ts'
	import { GROUP_NAMES, V, timeOnly } from '../lib/fmt.ts'
	import { locale, t, tn } from '../lib/i18n.ts'
	import { back, go } from '../lib/router.svelte.ts'
	import { stagger } from '../lib/fx.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import type { Wk } from '../lib/types.ts'
	import Heatmap from '../components/Heatmap.svelte'
	import Icon from '../components/Icon.svelte'
	import MonthGrid from '../components/MonthGrid.svelte'
	import Sheet from '../components/Sheet.svelte'

	const m = $derived(getModel())
	const first = $derived(m.settings.weekStart)
	const finished = $derived(m.workouts.filter((w) => !w.isActive))
	const today = dayKey(Date.now())

	// il nome sul calendario: quello dato, altrimenti i gruppi allenati, altrimenti «Allenamento»
	const nameOf = (w: Wk): string => w.name.trim() || w.focus.split(',').filter(Boolean).map((g) => GROUP_NAMES[g] ?? g).join(', ') || t('Allenamento')
	// calcolati una volta per modifica del modello, non a ogni ridisegno
	const byDay = $derived(workoutsByDay(finished.map((w) => ({ date: w.dateMs, wk: w }))))
	const names = $derived(new Map([...byDay].map(([d, list]) => [d, list.map((x) => nameOf(x.wk))])))
	const years = $derived(yearOverview(finished.map((w) => ({ date: w.dateMs }))))
	const streak = $derived(weeklyStreak(finished.map((w) => ({ date: w.dateMs }))))
	const rest = $derived(restDays(finished.map((w) => ({ date: w.dateMs }))))
	const perDay = $derived.by(() => {
		const out = new Map<string, number>()
		for (const w of finished) {
			const d = new Date(w.dateMs)
			const k = `${d.getFullYear()}-${d.getMonth()}-${d.getDate()}`
			out.set(k, (out.get(k) ?? 0) + w.workingSets)
		}
		return out
	})
	const last98 = $derived(finished.filter((w) => w.dateMs >= Date.now() - 98 * 86_400_000).length)

	type View = 'month' | 'year' | 'years'
	let view = $state<View>('month')
	const thisYear = Number(today.slice(0, 4)), thisMonth = Number(today.slice(5, 7))
	let year = $state(thisYear)
	let month = $state(thisMonth)
	// non si va oltre il mese di oggi né prima del primo allenamento (o dell'anno in corso se non ce ne sono)
	const firstYear = $derived(years.at(-1)?.year ?? thisYear)
	const prevOk = $derived(view === 'month' ? year * 12 + month > firstYear * 12 + 1 : year > firstYear)
	const nextOk = $derived(view === 'month' ? year * 12 + month < thisYear * 12 + thisMonth : year < thisYear)
	function shift(d: number) {
		if (view === 'month') { const n = year * 12 + (month - 1) + d; year = Math.floor(n / 12); month = (n % 12) + 1 } else year += d
	}
	const heading = $derived(view === 'month' ? new Intl.DateTimeFormat(locale, { month: 'long', year: 'numeric' }).format(new Date(year, month - 1, 1)) : String(year))

	let choosing = $state<{ day: string; list: { id: string; name: string; time: number; volume: number; sets: number }[] } | null>(null)
	function pick(day: string) {
		const list = byDay.get(day) ?? []
		if (list.length === 1) go(`allenamento/${list[0]!.wk.uuid}/dettaglio`)
		else if (list.length > 1) choosing = { day, list: list.map((x) => ({ id: x.wk.uuid, name: nameOf(x.wk), time: x.date, volume: x.wk.volume, sets: x.wk.workingSets })) }
	}
	// 4.2: un giorno vuoto (fino a oggi) si tocca per registrarci un allenamento già fatto; si chiede, perché un tocco per sbaglio non lasci un allenamento vuoto
	function add(day: string) {
		if (!confirm(t('Aggiungere un allenamento il {0}?', dayTitle(day)))) return
		go(`allenamento/${startPastWorkout(new Date(Number(day.slice(0, 4)), Number(day.slice(5, 7)) - 1, Number(day.slice(8))))}`)
	}
	const dayLong = new Intl.DateTimeFormat(locale, { weekday: 'long', day: 'numeric', month: 'long' })
	const dayTitle = (day: string) => dayLong.format(new Date(Number(day.slice(0, 4)), Number(day.slice(5, 7)) - 1, Number(day.slice(8))))
</script>

<main class="screen no-tabs wide page" use:stagger>
	<div class="bar span">
		<button class="icon-btn" onclick={() => back('me')} aria-label={t('Indietro')}><Icon name="left" /></button>
		<h1 class="small">{t('Calendario')}</h1>
		<span style="width:40px"></span>
	</div>

	<div class="card ov span" aria-label={t('Costanza')}>
		<div><Icon name="flame" size={22} /><div><b class="num">{streak}</b><span class="small muted">{t('Settimane di fila')}</span></div></div>
		<div><Icon name="timer" size={22} /><div><b class="num">{rest === null ? '–' : rest}</b><span class="small muted">{rest === 0 ? t('Ti sei allenato oggi') : tn(rest ?? 0, 'Giorno di riposo', 'Giorni di riposo')}</span></div></div>
	</div>

	<div class="blk">
		<div class="seg" role="tablist" aria-label={t('Vista')}>
			<button role="tab" aria-selected={view === 'month'} class:on={view === 'month'} onclick={() => (view = 'month')}>{t('Mese')}</button>
			<button role="tab" aria-selected={view === 'year'} class:on={view === 'year'} onclick={() => (view = 'year')}>{t('Anno')}</button>
			<button role="tab" aria-selected={view === 'years'} class:on={view === 'years'} onclick={() => (view = 'years')}>{t('Anni')}</button>
		</div>

		{#if view !== 'years'}
			<div class="row between nav">
				<button class="icon-btn" onclick={() => shift(-1)} disabled={!prevOk} aria-label={view === 'month' ? t('Mese precedente') : t('Anno precedente')}><Icon name="left" /></button>
				<b class="cap" aria-live="polite">{heading}</b>
				<button class="icon-btn" onclick={() => shift(1)} disabled={!nextOk} aria-label={view === 'month' ? t('Mese successivo') : t('Anno successivo')}><Icon name="right" /></button>
			</div>
		{/if}

		{#if view === 'month'}
			<div class="card"><MonthGrid {year} {month} {first} {names} {today} onpick={pick} onadd={add} /></div>
			{#if !finished.length}<p class="small muted center" style="margin-top:12px">{t('Quando concludi un allenamento comparirà qui, nel suo giorno.')}</p>{/if}
		{:else if view === 'year'}
			<div class="year">
				{#each Array.from({ length: 12 }, (_, i) => i + 1) as mo (mo)}
					<div class="card mini"><MonthGrid {year} month={mo} {first} {names} {today} compact onpick={pick} ontitle={() => { month = mo; view = 'month' }} /></div>
				{/each}
			</div>
		{:else}
			{#if years.length}
				<div class="card list" style="margin-top:12px">
					{#each years as y (y.year)}
						<button class="item" onclick={() => { year = y.year; view = 'year' }}>
							<b class="num yr">{y.year}</b>
							<div class="grow">
								<div class="small muted">{tn(y.workouts, '1 allenamento', '{0} allenamenti')} · {tn(y.trainedDays, '1 giorno', '{0} giorni')}</div>
								<div class="mbars" aria-hidden="true">{#each y.months as n}<i style="height:{n ? 3 + Math.min(1, n / Math.max(...y.months)) * 21 : 3}px" class:on={n > 0}></i>{/each}</div>
							</div>
							<Icon name="right" size={20} />
						</button>
					{/each}
				</div>
			{:else}
				<p class="small muted center" style="margin-top:12px">{t('Quando concludi un allenamento comparirà qui, nel suo giorno.')}</p>
			{/if}
		{/if}

		<p class="small muted center link-row"><button class="link" onclick={() => go('impostazioni/generale')}>{t('Cambia il primo giorno della settimana')}</button></p>
	</div>

	<div class="blk">
		<div class="sec-title">{t('Attività')}</div>
		<div class="card">
			<Heatmap sets={perDay} />
			<div class="row between small muted" style="margin-top:10px"><span>{tn(last98, '1 allenamento in 14 settimane', '{0} allenamenti in 14 settimane')}</span></div>
		</div>
	</div>
</main>

{#if choosing}
	<Sheet title={dayTitle(choosing.day)} onclose={() => (choosing = null)}>
		<div class="card list">
			{#each choosing.list as w (w.id)}
				<button class="item" onclick={() => { go(`allenamento/${w.id}/dettaglio`); choosing = null }}>
					<div class="grow"><b class="ellipsis" style="display:block">{w.name}</b><span class="small muted num">{timeOnly(w.time)} · {tn(w.sets, '1 serie', '{0} serie')} · {V(w.volume)}</span></div>
					<Icon name="right" size={20} />
				</button>
			{/each}
		</div>
	</Sheet>
{/if}

<style>
	.ov { margin-bottom: var(--s-m); display: grid; grid-template-columns: 1fr 1fr; gap: var(--s-m); }
	.ov > div { display: flex; align-items: center; gap: var(--s-m); color: var(--accent); }
	.ov b { display: block; font-size: var(--fs-title); color: var(--text); letter-spacing: -0.02em; }
	.ov span { display: block; }
	.nav { margin: var(--s-m) 0; }
	.cap { display: inline-block; font-size: var(--fs-subhead); }
	.cap::first-letter { text-transform: uppercase; }
	.icon-btn[disabled] { opacity: 0.35; pointer-events: none; }
	.year { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: var(--s-s); }
	.year .mini { padding: var(--s-s); margin: 0; }
	@media (min-width: 640px) { .year { grid-template-columns: repeat(3, minmax(0, 1fr)); } }
	@media (min-width: 1200px) { .year { grid-template-columns: repeat(4, minmax(0, 1fr)); } }
	.yr { font-size: var(--fs-title); min-width: 3.2em; }
	.mbars { display: flex; align-items: flex-end; gap: 3px; height: 24px; margin-top: var(--s-xs); }
	.mbars i { flex: 1; border-radius: 2px; background: var(--card-strong); }
	.mbars i.on { background: var(--accent); }
	.link-row { margin-top: var(--s-m); }
</style>
