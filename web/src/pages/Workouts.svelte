<script lang="ts">
	import { onDestroy, untrack } from 'svelte'
	import { weekStart, weeklyGoal, weeklyStreak, type StatWorkout } from '@common/stats.ts'
	import { deleteWorkout, duplicateProgram, duplicateTemplate, moveTemplate, placeTemplates, setActiveProgram, startWorkout } from '../lib/actions.ts'
	import { activeProgram, daysOf, todayDay } from '../lib/derive.ts'
	import { V, relDay, weekdayName } from '../lib/fmt.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { go } from '../lib/router.svelte.ts'
	import { stopRest } from '../lib/timer.svelte.ts'
	import { S, getModel } from '../lib/store.svelte.ts'
	import { celebrated, confetti, sequence, stagger } from '../lib/fx.ts'
	import { play, playDay } from '../lib/sound.ts'
	import type { Prg, Tpl, Wk } from '../lib/types.ts'
	import GoalPicker from '../components/GoalPicker.svelte'
	import InstallBanner from '../components/InstallBanner.svelte'
	import ReportNotice from '../components/ReportNotice.svelte'
	import SummitHero from '../components/SummitHero.svelte'
	import CoachCard from '../components/CoachCard.svelte'
	import Icon from '../components/Icon.svelte'
	import TemplateIconView from '../components/TemplateIcon.svelte'
	import ProgramEditor from '../components/ProgramEditor.svelte'
	import ReorderSheet from '../components/ReorderSheet.svelte'
	import Sheet from '../components/Sheet.svelte'
	import ShareLinkSheet from '../components/ShareLinkSheet.svelte'
	import TemplateEditor from '../components/TemplateEditor.svelte'

	const m = $derived(getModel())
	const active = $derived(m.workouts.find((w) => w.isActive))
	const prog = $derived(activeProgram(m))
	const history = $derived(m.workouts.filter((w) => !w.isActive))
	// null = chiuso, 'new' = giorno/scheda nuovi; `where`: la scheda in cui nasce un giorno nuovo
	let editingProg = $state<Prg | 'new' | null>(null)
	let editing = $state<{ tpl: Tpl | null; where?: string } | null>(null)

	const title = (w: Wk) => w.name.trim() || relDay(w.dateMs)
	const exCount = (w: Wk) => new Set(w.sets.map((s) => s.exercise).filter(Boolean)).size

	// ---- le schede: quella in uso per prima e aperta; le altre chiuse finché non si aprono (si ricorda quali) ----
	// senza nessuna scheda i giorni di prima (senza scheda) stanno da soli
	const blocks = $derived<(Prg | null)[]>(m.programs.length ? [...(prog ? [prog] : []), ...m.programs.filter((p) => p.uuid !== prog?.uuid)] : daysOf(m, null).length ? [null] : [])
	// con giorni fissi si elencano in ordine di settimana
	const daysIn = (p: Prg | null): Tpl[] => { const d = daysOf(m, p); return p?.useDays ? [...d].sort((a, b) => (a.weekday < 0 ? 9 : a.weekday) - (b.weekday < 0 ? 9 : b.weekday)) : d }
	const OPEN_KEY = 'peak.progOpen'
	let openMap = $state<Record<string, boolean>>((() => { try { return JSON.parse(localStorage.getItem(OPEN_KEY) ?? '{}') } catch { return {} } })())
	const isOpen = (p: Prg | null) => !p || (openMap[p.uuid] ?? p.uuid === prog?.uuid)
	function toggle(p: Prg) {
		openMap = { ...openMap, [p.uuid]: !isOpen(p) }
		try { localStorage.setItem(OPEN_KEY, JSON.stringify(openMap)) } catch { /* vale finché la pagina è aperta */ }
	}
	const lineOf = (d: Tpl) => d.items.flatMap((i) => m.exById.get(i.exercise)?.name ?? []).join(', ')
	const startDay = (d: Tpl) => go(`allenamento/${startWorkout('', [], d)}`)

	let progMenu = $state<Prg | null>(null)
	let dayMenu = $state<Tpl | null>(null)
	let movingDay = $state<Tpl | null>(null)
	let sharing = $state<{ kind: 'template' | 'program'; uuid: string; name: string } | null>(null)
	let reordering = $state(false)
	// «Workout» (le tue schede) o «Trainer» (il programma dell'allenatore), come il titolo con la freccia di Hevy; si ricorda quale
	const MODE_KEY = 'peak.workoutMode'
	let mode = $state<'workout' | 'trainer'>((() => { try { return localStorage.getItem(MODE_KEY) === 'trainer' ? 'trainer' : 'workout' } catch { return 'workout' } })())
	let modeMenu = $state(false)
	function setMode(v: 'workout' | 'trainer') {
		mode = v; modeMenu = false
		try { localStorage.setItem(MODE_KEY, v) } catch { /* vale finché la pagina è aperta */ }
	}
	const coachProg = $derived(m.settings.coach ? m.programs.find((p) => p.uuid === m.settings.coach!.program) ?? null : null)
	// l'elenco piatto che si trascina: ogni scheda con i suoi giorni; le intestazioni non si spostano (vedi `placeDays`)
	const flat = $derived(blocks.flatMap((p) => (p ? [{ id: p.uuid, name: p.name }, ...daysIn(p).map((d) => ({ id: d.uuid, name: d.name }))] : [])))

	// ---- la montagna in cima: chi sei e come va la settimana ----
	const hour = new Date().getHours()
	const greeting = hour < 12 ? t('Buongiorno') : hour < 18 ? t('Buon pomeriggio') : t('Buonasera')
	const first = $derived((S.user?.name ?? '').split(' ')[0] || S.user?.username || '')
	let choosing = $state(false)
	const today = $derived(todayDay(m))
	// il tutorial punta al primo giorno visibile (un allenamento da un giorno ha già gli esercizi su cui aggiungere la serie); senza giorni, a «Avvia allenamento vuoto»
	const tourDay = $derived(today || !blocks.length || !isOpen(blocks[0]!) ? '' : (daysIn(blocks[0]!)[0]?.uuid ?? ''))
	const stat = $derived<StatWorkout[]>(history.map((w) => ({ date: w.dateMs, sets: w.sets.map((s) => ({ exercise: s.exercise, weight: s.weight, reps: s.reps, isWarmup: s.isWarmup, singleArm: s.singleArm })) })))
	const streak = $derived(weeklyStreak(stat))
	const weekCount = $derived(history.filter((w) => w.dateMs >= weekStart(Date.now())).length)
	const goalN = $derived(m.settings.weeklyGoal || weeklyGoal(stat))

	// ---- festa: quello che è salito da quando l'hai visto l'ultima volta (un allenamento fatto sull'iPhone e arrivato con la sincronizzazione) ----
	// Il confronto è con ciò che Riepilogo o questa stessa pagina hanno già festeggiato (celebrated); la prima volta si salva in silenzio.
	let shown = $state<number | null>(null) // segmenti mostrati mentre si festeggia (null: quelli veri)
	let roll = $state<{ from: number; delay: number } | undefined>() // la serie sale da `from`
	let heroBox = $state<HTMLElement>()
	const tl = sequence()
	onDestroy(tl.stop) // uscendo da qui non resta nessun suono in coda
	// $effect.pre: il confronto avviene prima che il DOM mostri i numeri nuovi, così non c'è il lampo del valore finale
	$effect.pre(() => {
		if (!S.synced) return
		const n = weekCount, s = streak, g = goalN, ws = weekStart(Date.now())
		untrack(() => {
			const cw = celebrated.week(), cs = celebrated.streak()
			celebrated.setWeek(ws, n)
			celebrated.setStreak(s)
			const base = cw ? (cw.ws === ws ? cw.n : 0) : n // un'altra settimana: si riparte da zero
			const streakUp = cs !== null && s > cs
			if (n <= base && !streakUp) return
			tl.stop()
			let t = 500
			if (n > base) {
				shown = base
				for (let k = base; k < n; k++, t += 160) tl.at(t, () => { shown = k + 1; playDay(k) }) // un segmento e una nota alla volta
				if (n >= g && base < g) { tl.at(t, () => { play('goal'); confetti(heroBox) }); t += 450 }
			}
			if (streakUp) {
				roll = { from: cs, delay: t }
				tl.at(t, () => { play('streak') })
				t += 900
			}
			tl.at(t, () => { shown = null; roll = undefined })
		})
	})
</script>

{#snippet dayRow(d: Tpl, p: Prg | null)}
	<div class="card day">
		<button class="dmain" onclick={() => (editing = { tpl: d })}>
			<span class="ti"><TemplateIconView icon={d.icon} name={d.name} size={22} /></span>
			<span class="grow dtxt">
				<span class="row between"><b class="ellipsis">{d.name}</b>{#if p?.useDays}{#if d.weekday >= 0}<span class="badge accent">{weekdayName(d.weekday)}</span>{:else}<span class="small faint">{t('Nessuno')}</span>{/if}{/if}</span>
				<span class="small muted line">{lineOf(d) || tn(0, '1 esercizio', '{0} esercizi')}</span>
			</span>
		</button>
		<button class="btn small primary" onclick={() => startDay(d)} disabled={!!active} aria-label={t('Avvia {0}', d.name)} data-tour={tourDay && d.uuid === tourDay ? 'start' : undefined}>{t('Inizia')}</button>
		<button class="icon-btn" onclick={() => (dayMenu = d)} aria-label={t('Altro')}><Icon name="more" /></button>
	</div>
{/snippet}

<main class="screen page split" use:stagger>
	<div class="modebar">
		<button class="mode" onclick={() => (modeMenu = true)} aria-haspopup="dialog" aria-label={t('Cambia modo')}>
			<h1 class="mode-t">{mode === 'trainer' ? t('Trainer') : t('Workout')}</h1><Icon name="down" size={22} />
		</button>
	</div>

	{#if mode === 'trainer'}
		<div class="blk">
			{#if m.settings.coach}
				<CoachCard />
				{#if today && !active}
					<button class="next" onclick={() => startDay(today)}>
						<span class="ni"><TemplateIconView icon={today.icon} name={today.name} size={26} /></span>
						<span class="nt"><b>{t('Avvia {0}', today.name)}</b><span class="small muted">{tn(today.items.filter((i) => m.exById.has(i.exercise)).length, '1 esercizio', '{0} esercizi')}</span></span>
						<Icon name="right" size={20} />
					</button>
				{/if}
				{#if active}<button class="btn primary block" style="margin-top:12px" onclick={() => go(`allenamento/${active.uuid}`)}>{t('Riprendi allenamento')}</button>{/if}
			{:else}
				<div class="card intro">
					<b>{t('Segui un programma guidato con progressione.')}</b>
					<div><b>{t('Programma personalizzato')}</b><span class="small muted">{t('Generato in base alle tue preferenze.')}</span></div>
					<div><b>{t('Sovraccarico progressivo')}</b><span class="small muted">{t('I pesi aumentano man mano che migliori.')}</span></div>
					<div><b>{t('Consigli dell\'allenatore')}</b><span class="small muted">{t('Suggerimenti su quando cambiare o sostituire gli esercizi.')}</span></div>
				</div>
				<button class="btn primary block" style="margin-top:12px" onclick={() => go('allenamento/allenatore/domande')}>{t('Inizia con il Trainer')}</button>
				<button class="btn block" style="margin-top:8px" onclick={() => setMode('workout')}>{t('Creo io i miei allenamenti')}</button>
			{/if}
		</div>
		{#if coachProg}
			<div class="blk">
				<div class="sec-title">{t('Giorni del programma')}</div>
				<div class="stack days">
					{#each daysIn(coachProg) as d (d.uuid)}{@render dayRow(d, coachProg)}{/each}
				</div>
			</div>
		{/if}
	{:else}

	<!-- a schermo largo: a sinistra la montagna e cosa fare adesso, a destra le schede -->
	<div class="blk">
		<div bind:this={heroBox}><SummitHero compact {greeting} name={first || 'Peak'} {streak} weekSessions={shown ?? weekCount} goal={goalN} {roll} onchangegoal={() => (choosing = true)} onavatar={() => go('me')} /></div>
		<InstallBanner />
		<ReportNotice />
		{#if choosing}<GoalPicker current={m.settings.weeklyGoal} suggested={weeklyGoal(stat)} onclose={() => (choosing = false)} />{/if}

		{#if active}
			<div class="card" style="margin-top:12px;border-color:rgba(var(--accent-rgb),.4)">
				<div class="tiny" style="color:var(--accent);font-weight:800;letter-spacing:.08em">{t('SESSIONE IN CORSO')}</div>
				<div class="mid" style="margin:4px 0">{title(active)}</div>
				<div class="small muted">{tn(active.workingSets, '1 serie', '{0} serie')} · {V(active.volume)} · {tn(exCount(active), '1 esercizio', '{0} esercizi')}</div>
				<button class="btn primary block" style="margin-top:12px" onclick={() => go(`allenamento/${active.uuid}`)}>{t('Riprendi allenamento')}</button>
				<!-- per buttare una sessione lasciata aperta senza doverci entrare -->
				<button class="btn danger block" style="margin-top:8px" onclick={() => { if (confirm(t('Eliminare questo allenamento e le sue serie?'))) { stopRest(); deleteWorkout(active.uuid) } }}><Icon name="trash" size={18} />{t('Elimina')}</button>
			</div>
		{:else}
			{#if today}
				<button class="next" onclick={() => startDay(today)} data-tour="start">
					<span class="ni"><TemplateIconView icon={today.icon} name={today.name} size={26} /></span>
					<span class="nt"><b>{t('Avvia {0}', today.name)}</b><span class="small muted">{tn(today.items.filter((i) => m.exById.has(i.exercise)).length, '1 esercizio', '{0} esercizi')}</span></span>
					<Icon name="right" size={20} />
				</button>
			{/if}
			<button class="btn block" class:primary={!today} style="margin-top:12px" onclick={() => go(`allenamento/${startWorkout('', [])}`)} data-tour={today || tourDay ? undefined : 'start'}><Icon name="plus" size={20} />{t('Avvia allenamento vuoto')}</button>
		{/if}

		<div class="row two">
			<button class="btn grow" onclick={() => (editingProg = 'new')}>{t('Nuova scheda')}</button>
			<button class="btn grow" onclick={() => go('allenamento/esplora')}>{t('Esplora')}</button>
		</div>
	</div>

	<div class="blk">
		<div class="sec-title">{t('Schede')}</div>
		{#if blocks.length === 0}
			<div class="empty">{t('Un giorno è una lista di esercizi con serie e ripetizioni: lo scegli quando inizi e li trovi già pronti.')}</div>
			<CoachCard />
		{/if}
		{#each blocks as p (p?.uuid ?? '')}
			{@const list = daysIn(p)}
			<section class="prog">
				{#if p}
					<div class="phead">
						<button class="ptoggle" onclick={() => toggle(p)} aria-expanded={isOpen(p)}>
							<span class="chev" class:open={isOpen(p)}><Icon name="right" size={16} /></span>
							<b class="ellipsis">{p.name}</b>
							{#if p.uuid === prog?.uuid}<span class="badge accent">{t('In uso')}</span>{/if}
							<span class="small muted num pcount">{tn(list.length, '1 giorno', '{0} giorni')}</span>
						</button>
						<button class="icon-btn" onclick={() => (progMenu = p)} aria-label={t('Altro')}><Icon name="more" /></button>
					</div>
				{/if}
				{#if isOpen(p)}
					<div class="stack days">
						{#each list as d (d.uuid)}
							{@render dayRow(d, p)}
						{/each}
						{#if list.length === 0}<div class="empty">{t('Un giorno è una lista di esercizi con serie e ripetizioni: lo scegli quando inizi e li trovi già pronti.')}</div>{/if}
						<button class="btn block" onclick={() => (editing = { tpl: null, where: p?.uuid })}><Icon name="plus" size={20} />{t('Nuovo giorno')}</button>
					</div>
				{/if}
			</section>
		{/each}
	</div>
	{/if}
</main>

{#if modeMenu}
	<Sheet title={t('Cambia modo')} onclose={() => (modeMenu = false)}>
		<div class="stack">
			<button class="btn block" class:primary={mode === 'workout'} onclick={() => setMode('workout')}><Icon name="dumbbell" size={18} />{t('Workout')}</button>
			<button class="btn block" class:primary={mode === 'trainer'} onclick={() => setMode('trainer')}><Icon name="bolt" size={18} />{t('Trainer')}</button>
		</div>
	</Sheet>
{/if}

{#if editingProg}<ProgramEditor prog={editingProg === 'new' ? null : editingProg} onclose={() => (editingProg = null)} onsaved={(id) => setActiveProgram(id)} />{/if}
{#if editing}<TemplateEditor tpl={editing.tpl} where={editing.where} onclose={() => (editing = null)} />{/if}
{#if progMenu}
	{@const p = progMenu}
	<Sheet title={p.name} onclose={() => (progMenu = null)}>
		<div class="stack">
			<button class="btn block" onclick={() => { editingProg = p; progMenu = null }}><Icon name="edit" size={18} />{t('Modifica scheda')}</button>
			{#if p.uuid !== prog?.uuid}<button class="btn block" onclick={() => { setActiveProgram(p.uuid); progMenu = null }}><Icon name="check" size={18} />{t('Usa questa scheda')}</button>{/if}
			<button class="btn block" onclick={() => { editing = { tpl: null, where: p.uuid }; progMenu = null }}><Icon name="plus" size={18} />{t('Nuovo giorno')}</button>
			<button class="btn block" onclick={() => { duplicateProgram(p.uuid, (n) => t('{0} (copia)', n)); progMenu = null }}><Icon name="plus" size={18} />{t('Duplica scheda')}</button>
			<button class="btn block" onclick={() => { sharing = { kind: 'program', uuid: p.uuid, name: p.name }; progMenu = null }}><Icon name="share" size={18} />{t('Condividi con un link')}</button>
			{#if flat.length - m.programs.length > 1 || m.programs.length > 1}<button class="btn block" onclick={() => { reordering = true; progMenu = null }}><Icon name="list" size={18} />{t('Riordina i giorni')}</button>{/if}
		</div>
	</Sheet>
{/if}
{#if dayMenu}
	{@const d = dayMenu}
	<Sheet title={d.name} onclose={() => (dayMenu = null)}>
		<div class="stack">
			<button class="btn block" onclick={() => { editing = { tpl: d }; dayMenu = null }}><Icon name="edit" size={18} />{t('Modifica')}</button>
			<button class="btn block" onclick={() => { duplicateTemplate(d.uuid, (n) => t('{0} (copia)', n)); dayMenu = null }}><Icon name="plus" size={18} />{t('Duplica giorno')}</button>
			<button class="btn block" onclick={() => { sharing = { kind: 'template', uuid: d.uuid, name: d.name }; dayMenu = null }}><Icon name="share" size={18} />{t('Condividi con un link')}</button>
			{#if m.programs.length > 1}<button class="btn block" onclick={() => { movingDay = d; dayMenu = null }}><Icon name="repeat" size={18} />{t('Sposta in un\'altra scheda')}</button>{/if}
			{#if flat.length - m.programs.length > 1}<button class="btn block" onclick={() => { reordering = true; dayMenu = null }}><Icon name="list" size={18} />{t('Riordina i giorni')}</button>{/if}
		</div>
	</Sheet>
{/if}
{#if sharing}<ShareLinkSheet kind={sharing.kind} uuid={sharing.uuid} title={sharing.name} onclose={() => (sharing = null)} />{/if}
{#if movingDay}
	{@const d = movingDay}
	<Sheet title={t('Sposta in un\'altra scheda')} onclose={() => (movingDay = null)}>
		<div class="card list">
			{#each m.programs.filter((p) => p.uuid !== d.program) as p (p.uuid)}
				<button class="item" onclick={() => { moveTemplate(d.uuid, p.uuid); movingDay = null }}><b class="grow ellipsis">{p.name}</b><Icon name="right" size={20} /></button>
			{/each}
		</div>
	</Sheet>
{/if}
{#if reordering}
	<ReorderSheet title={t('Riordina i giorni')} names={flat} fixed={m.programs.map((p) => p.uuid)} onorder={placeTemplates} onclose={() => (reordering = false)} />
{/if}

<style>
	.modebar { grid-column: 1 / -1; }
	.mode { display: inline-flex; align-items: center; gap: var(--s-s); min-height: 44px; margin-top: var(--s-m); padding: 0; border: 0; background: none; color: var(--text); }
	.mode-t { font-size: var(--fs-display); font-weight: 900; margin: 0; }
	.intro { display: flex; flex-direction: column; gap: var(--s-m); }
	.intro div { display: flex; flex-direction: column; gap: var(--s-xs); }
	.next { display: flex; align-items: center; gap: 12px; width: 100%; margin-top: 12px; padding: 12px 14px; border-radius: 18px; text-align: left; color: inherit;
		background: var(--card); border: 1px solid var(--stroke); transition: transform var(--dur-1) var(--ease-out); }
	.next:active { transform: scale(0.98); }
	.next .ni { width: 44px; height: 44px; border-radius: 14px; display: grid; place-items: center; background: var(--accent); color: var(--on-accent); flex: none; }
	.next .nt { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px; }
	.next .nt b { font-size: 16px; }
	.two { gap: var(--s-m); margin-top: var(--s-m); }
	.prog + .prog { margin-top: var(--s-m); }
	.phead { display: flex; align-items: center; gap: var(--s-s); }
	.ptoggle { flex: 1; min-width: 0; min-height: 44px; display: flex; align-items: center; gap: var(--s-s); border: 0; background: none; padding: 0 var(--s-xs); color: inherit; font: inherit; text-align: left; }
	.ptoggle b { font-size: var(--fs-subhead); }
	.pcount { margin-left: auto; flex: none; }
	.chev { display: grid; transition: transform var(--dur-2) var(--ease-out); flex: none; color: var(--text-2); }
	.chev.open { transform: rotate(90deg); }
	.days { margin-top: var(--s-xs); }
	/* ogni elemento è un controllo a sé in fila (niente livelli sovrapposti: i tocchi vanno a chi si vede) */
	.day { display: flex; align-items: center; gap: var(--s-s); margin: 0; padding: var(--s-m); }
	.dmain { flex: 1; min-width: 0; display: flex; align-items: center; gap: var(--s-m); border: 0; background: none; padding: 0; color: inherit; font: inherit; text-align: left; }
	.dtxt { min-width: 0; display: flex; flex-direction: column; gap: var(--s-xs); }
	.line { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
	.ti { width: 36px; height: 36px; border-radius: 11px; display: grid; place-items: center; background: rgba(var(--accent-rgb), .16); color: var(--accent); flex: none; }
	@media (prefers-reduced-motion: reduce) { .chev { transition: none; } }
</style>
