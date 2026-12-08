<script lang="ts">
	import { profilePercent } from '@common/onboarding.ts'
	import { onMount } from 'svelte'
	import { medalTotals, type MedalId } from '@common/medals.ts'
	import { weekStart, weeklyGoal, weeklyStreak, type StatWorkout } from '@common/stats.ts'
	import { localDate, weeklyActivity } from '@common/statistics.ts'
	import { V, duration, relDay, wkSeconds } from '../lib/fmt.ts'
	import { MEDAL, TIERS, fmtMedal, medalFrac, medalOrder, medalsAt } from '../lib/medalinfo.ts'
	import { locale, t, tn } from '../lib/i18n.ts'
	import { go } from '../lib/router.svelte.ts'
	import { F, loadFriends } from '../lib/social.svelte.ts'
	import { S, getModel } from '../lib/store.svelte.ts'
	import { getDigests } from '../lib/statistics.svelte.ts'
	import { countUp, stagger } from '../lib/fx.ts'
	import GoalPicker from '../components/GoalPicker.svelte'
	import Icon from '../components/Icon.svelte'
	import Medal from '../components/Medal.svelte'
	import MedalSheet from '../components/MedalSheet.svelte'
	import MonthGroups from '../components/MonthGroups.svelte'
	import WeekBars from '../components/WeekBars.svelte'
	import type { Wk } from '../lib/types.ts'

	const m = $derived(getModel())
	onMount(() => { void loadFriends() })

	const name = $derived(S.user?.name || S.user?.username || 'Peak')
	const finished = $derived(m.workouts.filter((w) => !w.isActive))
	const stat = $derived<StatWorkout[]>(finished.map((w) => ({ date: w.dateMs, sets: w.sets.map((s) => ({ exercise: s.exercise, weight: s.weight, reps: s.reps, isWarmup: s.isWarmup, singleArm: s.singleArm })) })))
	const streak = $derived(weeklyStreak(stat))
	const totalVolume = $derived(finished.reduce((v, w) => v + w.volume, 0))
	const recordCount = $derived(m.exercises.reduce((n, e) => n + e.records.length, 0))
	const friendCount = $derived(F.friends?.friends.length ?? 0)

	// ---- obiettivo della settimana (si cambia qui, come nella Home) ----
	const goal = $derived(m.settings.weeklyGoal)
	const weekCount = $derived(finished.filter((w) => w.dateMs >= weekStart(Date.now())).length)
	let choosing = $state(false)

	// ---- attività: le ultime 12 settimane, a scelta durata, volume o ripetizioni ----
	type Metric = 'seconds' | 'volume' | 'reps'
	let metric = $state<Metric>('volume')
	const weeks = $derived(weeklyActivity(getDigests(), 12))
	const bars = $derived(weeks.map((w) => ({ ws: localDate(w.week).getTime(), value: w[metric] })))
	const FORMAT: Record<Metric, (n: number) => string> = { seconds: (n) => duration(n), volume: (n) => V(n), reps: (n) => String(Math.round(n)) }
	const LABEL: Record<Metric, () => string> = { seconds: () => t('Durata per settimana'), volume: () => t('Volume sollevato per settimana'), reps: () => t('Ripetizioni per settimana') }
	const day = new Intl.DateTimeFormat(locale, { day: 'numeric', month: 'short' })
	const barsSummary = $derived(bars.map((b) => `${day.format(b.ws)}: ${FORMAT[metric](b.value)}`).join('; '))

	// ---- medaglie ----
	const medalList = $derived(medalsAt(m, friendCount))
	const totals = $derived(medalTotals(medalList))
	// le tre più vicine al livello dopo in cima, le altre dietro «Mostra tutte»
	const ordered = $derived(medalOrder(medalList))
	let showAll = $state(false)
	let openId = $state<MedalId | null>(null)
	const openMedal = $derived(openId ? medalList.find((md) => md.id === openId) : undefined)

	// ---- i miei allenamenti, dal più recente ----
	const title = (w: Wk) => w.name.trim() || relDay(w.dateMs)
	const BUTTONS = [
		{ id: 'me/statistiche', icon: 'chart', label: () => t('Statistiche') },
		{ id: 'macchinari', icon: 'machine', label: () => t('Esercizi') },
		{ id: 'me/misure', icon: 'ruler', label: () => t('Misure') },
		{ id: 'me/calendario', icon: 'calendar', label: () => t('Calendario') },
	]
	// «Completa il profilo» (11.8): finché manca qualcosa di sesso, anno, altezza, peso
	const profile = $derived(profilePercent({ sex: m.settings.sex, birthYear: m.settings.birthYear, height: m.settings.height, hasWeight: m.bodyweights.length > 0 }))
</script>

<main class="screen page" use:stagger>
	<header class="head span">
		<div class="av">{name.slice(0, 1).toUpperCase()}</div>
		<div class="grow">
			<h1 class="ellipsis">{name}</h1>
			{#if S.user?.username}<div class="small muted">@{S.user.username}</div>{/if}
		</div>
		<button class="icon-btn" onclick={() => go('impostazioni')} aria-label={t('Impostazioni')}><Icon name="settings" /></button>
	</header>

	<div class="row friends span">
		<button class="btn block grow" onclick={() => go('amici')}><Icon name="users" size={18} />{friendCount ? tn(friendCount, '1 amico', '{0} amici') : t('Aggiungi amici')}</button>
	</div>

	{#if profile < 100}
		<button class="card profile span" onclick={() => go('me/profilo')}>
			<div class="grow"><b>{t('Profilo completo al {0}%', profile)}</b><div class="small muted">{t('Sesso, anno di nascita, altezza e peso: restano privati.')}</div>
				<div class="hbar" style="margin-top:var(--s-s)"><div style="width:{profile}%;background:var(--accent)"></div></div></div>
			<Icon name="right" size={20} />
		</button>
	{/if}

	<div class="blk">
		<div class="sec-title">{t('Panoramica')}</div>
		<div class="card ov">
			<div><Icon name="flame" size={22} /><div><b class="num" use:countUp={{ value: streak, from: 0, follow: true, delay: 200, ms: 600 }}></b><span class="small muted">{t('Settimane di fila')}</span></div></div>
			<div><Icon name="dumbbell" size={22} /><div><b class="num" use:countUp={{ value: finished.length, from: 0, follow: true, delay: 260, ms: 600 }}></b><span class="small muted">{t('Allenamenti')}</span></div></div>
			<div><Icon name="scale" size={22} /><div><b class="num" use:countUp={{ value: totalVolume, format: V, from: 0, follow: true, delay: 320, ms: 600 }}></b><span class="small muted">{t('Sollevati')}</span></div></div>
			<div><Icon name="trophy" size={22} /><div><b class="num" use:countUp={{ value: recordCount, from: 0, follow: true, delay: 380, ms: 600 }}></b><span class="small muted">{t('Record')}</span></div></div>
		</div>
		<button class="card goal" onclick={() => (choosing = true)} aria-label={goal ? t('Obiettivo: {0} su {1} questa settimana. Cambia', weekCount, goal) : t('Scegli un obiettivo settimanale')}>
			<Icon name="target" size={22} />
			<span class="grow">
				<b>{goal ? t('Obiettivo della settimana') : t('Scegli un obiettivo settimanale')}</b>
				{#if goal}<span class="gsegs" aria-hidden="true">{#each Array(goal) as _, k}<i class:f={k < weekCount}></i>{/each}</span>{/if}
			</span>
			{#if goal}<b class="num">{weekCount} / {goal}</b>{/if}
			<Icon name="right" size={20} />
		</button>
	</div>

	<div class="blk">
		<div class="row between sec-row"><div class="sec-title">{t('Medaglie')}</div><span class="small muted num">{totals.earned} / {totals.total}</span></div>
		<div class="card mlist" data-tour="medals">
			{#snippet mrow(md: (typeof medalList)[number], i: number, first: boolean)}
				<button class="mrow" class:first onclick={() => (openId = md.id)} style="--i:{i}">
					<Medal medal={md} icon={MEDAL[md.id].icon} progress={medalFrac(md)} />
					<span class="mbody">
						<span class="mtop"><b class="ellipsis">{MEDAL[md.id].title}</b><span class="mtier" class:none={md.tier === 0} data-tier={['', 'bronze', 'silver', 'gold'][md.tier]}>{TIERS[md.tier]}</span></span>
						<span class="mbar"><i style="transform:scaleX({medalFrac(md)})"></i></span>
						<span class="tiny muted num">{md.next === null ? fmtMedal(md.id, md.value) : `${fmtMedal(md.id, md.value)} / ${fmtMedal(md.id, md.next)}`}</span>
					</span>
				</button>
			{/snippet}
			{#each ordered.slice(0, 3) as md, i (md.id)}{@render mrow(md, 0, i === 0)}{/each}
			<!-- le altre: l'altezza si apre in dolcezza, le righe salgono una dopo l'altra -->
			<div class="more" class:open={showAll}>
				<div class="more-in" inert={!showAll}>
					{#each ordered.slice(3) as md, i (md.id)}{@render mrow(md, i, false)}{/each}
				</div>
			</div>
			{#if ordered.length > 3}
				<button class="mtoggle" onclick={() => (showAll = !showAll)} aria-expanded={showAll}>{showAll ? t('Mostra meno') : t('Mostra tutte ({0})', ordered.length)}</button>
			{/if}
		</div>
	</div>

	<div class="blk">
		<div class="sec-title">{t('Attività')}</div>
		<div class="card">
			<div class="seg" role="group" aria-label={t('Cosa mostrare')} style="margin-bottom:12px">
				<button class:on={metric === 'seconds'} aria-pressed={metric === 'seconds'} onclick={() => (metric = 'seconds')}>{t('Durata')}</button>
				<button class:on={metric === 'volume'} aria-pressed={metric === 'volume'} onclick={() => (metric = 'volume')}>{t('Volume')}</button>
				<button class:on={metric === 'reps'} aria-pressed={metric === 'reps'} onclick={() => (metric = 'reps')}>{t('Ripetizioni')}</button>
			</div>
			{#if finished.length}
				<WeekBars weeks={bars} format={FORMAT[metric]} label={LABEL[metric]()} summary={barsSummary} />
			{:else}
				<p class="small muted center" style="padding:20px 0">{t('Quando concludi gli allenamenti, qui vedrai come va settimana per settimana.')}</p>
			{/if}
		</div>
	</div>

	<div class="btns span" role="group" aria-label={t('Sezioni del profilo')}>
		{#each BUTTONS as b (b.id)}
			<button class="card nav" onclick={() => go(b.id)}><Icon name={b.icon} size={24} /><span class="grow ellipsis">{b.label()}</span></button>
		{/each}
	</div>

	<div class="blk span">
		<div class="sec-title">{t('Allenamenti')}</div>
		{#if finished.length === 0}
			<div class="empty">{t('Qui compariranno gli allenamenti conclusi.')}</div>
		{:else}
			<MonthGroups items={finished} dateOf={(w) => w.dateMs} body="stack cells" count={(n) => tn(n, '1 allenamento', '{0} allenamenti')}>
				{#snippet row(w)}
					<button class="card hist" onclick={() => go(`allenamento/${w.uuid}/dettaglio`)}>
						<div class="row between">
							<b class="ellipsis">{title(w)}</b>
							<span class="row" style="gap:6px">{#if w.prCount}<span class="badge pos">{w.prCount} PR</span>{/if}<span class="small muted num">{w.endedMs ? duration(wkSeconds(w)) : ''}</span></span>
						</div>
						<div class="small muted" style="margin-top:6px">{tn(w.workingSets, '1 serie', '{0} serie')} · {V(w.volume)}</div>
					</button>
				{/snippet}
			</MonthGroups>
		{/if}
	</div>
</main>

{#if openMedal}<MedalSheet md={openMedal} friends={friendCount} onclose={() => (openId = null)} />{/if}
{#if choosing}<GoalPicker current={goal} suggested={weeklyGoal(stat)} onclose={() => (choosing = false)} />{/if}

<style>
	.profile { display: flex; align-items: center; gap: var(--s-m); padding: var(--s-m) var(--s-l); text-align: left; color: inherit; width: 100%; }
	.head { display: flex; align-items: center; gap: var(--s-m); }
	.head h1 { margin: 0; font-size: 26px; }
	.av { width: 64px; height: 64px; border-radius: 50%; display: grid; place-items: center; font-size: 28px; font-weight: 800; color: var(--on-accent); background: linear-gradient(135deg, var(--accent), rgba(var(--accent-rgb), .55)); box-shadow: 0 6px 18px rgba(var(--accent-rgb), .35); flex: none; }
	.ov { display: grid; grid-template-columns: 1fr 1fr; gap: 18px 12px; }
	.ov > div { display: flex; align-items: center; gap: 12px; color: var(--accent); }
	.ov b { display: block; font-size: var(--fs-title); color: var(--text); letter-spacing: -0.02em; }
	.ov span { display: block; }
	.goal { display: flex; align-items: center; gap: var(--s-m); width: 100%; margin-top: var(--s-m); color: var(--accent); text-align: left; font: inherit; }
	.goal b { color: var(--text); }
	.goal .grow b { display: block; font-size: var(--fs-subhead); }
	.gsegs { display: flex; gap: var(--s-xs); margin-top: var(--s-s); }
	.gsegs i { flex: 1; max-width: 40px; height: 6px; border-radius: 3px; background: var(--card-strong); }
	.gsegs i.f { background: var(--accent); }
	.friends { margin: 14px 0 4px; gap: 10px; }
	@media (min-width: 900px) { .friends { margin: 0; } .friends > .btn { flex: none; width: auto; min-width: 240px; } }
	/* i quattro pulsanti: due per riga; sul portatile in fila */
	.btns { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: var(--s-m); margin-top: var(--s-m); }
	.btns .nav { display: flex; align-items: center; gap: var(--s-m); min-height: 56px; margin: 0; color: var(--text); text-align: left; font: inherit; font-weight: 700; }
	.btns .nav :global(svg:first-child) { color: var(--accent); flex: none; }
	@media (min-width: 900px) { .btns { grid-template-columns: repeat(4, 1fr); } }
	.hist { text-align: left; color: inherit; display: block; width: 100%; }
	/* medaglie: righe-pulsante dentro una card */
	.mlist { padding: 0 var(--pad); }
	.mrow { display: flex; align-items: center; gap: 14px; width: 100%; min-height: 44px; padding: 12px 0; border: 0; border-top: 1px solid var(--stroke); background: none; color: inherit; text-align: left; font: inherit; touch-action: manipulation; }
	.mrow.first { border-top: 0; }
	.mrow:focus-visible, .mtoggle:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; border-radius: 12px; }
	.mbody { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 5px; }
	.mtop { display: flex; align-items: baseline; justify-content: space-between; gap: 10px; }
	.mtop b { font-size: 15px; min-width: 0; }
	.mtier { flex: none; font-size: 12px; font-weight: 800; color: var(--tint); }
	.mtier.none { color: var(--text-3); font-weight: 600; }
	.mtier[data-tier='bronze'] { --tint: var(--bronze); }
	.mtier[data-tier='silver'] { --tint: var(--silver); }
	.mtier[data-tier='gold'] { --tint: var(--gold); }
	.mbar { display: block; height: 4px; border-radius: 2px; background: var(--stroke); overflow: hidden; }
	.mbar i { display: block; height: 100%; background: var(--accent); transform-origin: left; animation: mfill 500ms var(--ease-out) backwards; }
	.mtoggle { display: block; width: 100%; min-height: 44px; border: 0; border-top: 1px solid var(--stroke); background: none; color: var(--text-2); font: inherit; font-size: 14px; font-weight: 600; touch-action: manipulation; }
	.mtoggle:active { opacity: 0.6; }
	.more { display: grid; grid-template-rows: 0fr; transition: grid-template-rows 300ms var(--ease-out); }
	.more.open { grid-template-rows: 1fr; }
	.more-in { min-height: 0; overflow: hidden; }
	.more .mrow { opacity: 0; transform: translateY(8px); transition: opacity 200ms var(--ease-out), transform 200ms var(--ease-out); }
	.more.open .mrow { opacity: 1; transform: none; transition-duration: 280ms; transition-delay: calc(var(--i) * 35ms + 60ms); }
	@media (hover: hover) and (pointer: fine) { .mrow:hover b, .mtoggle:hover { color: var(--text); } }
	.mrow:active { opacity: .7; }
	@keyframes mfill { from { transform: scaleX(0); } }
</style>
