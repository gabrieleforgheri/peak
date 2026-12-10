<script lang="ts">
	import { onMount, tick } from 'svelte'
	import type { MuscleGroup } from '@common/docs.ts'
	import { hasWarmup } from '@common/domain.ts'
	import type { Muscle } from '@common/muscle-info.ts'
	import { nextRow, restFor, restStarts, rowOrder, rowType, tableRows, type OrderItem } from '@common/session.ts'
	import { deleteSet, deleteWorkout, finishWorkout, setExerciseUnit, itemsFromWorkout, patchWorkout, todayItems } from '../lib/actions.ts'
	import { addExercises, clearSuperset, recordsOfSet, removeExercise, reorderExercises, replaceExercise, setSuperset, ssColor, type Tick } from '../lib/live.ts'
	import type { RecordKind } from '@common/live-records.ts'
	import { dateTime, setLine, wkSeconds } from '../lib/fmt.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { back, go } from '../lib/router.svelte.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import { startRest, stopRest } from '../lib/timer.svelte.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import { confetti, stagger } from '../lib/fx.ts'
	import { play } from '../lib/sound.ts'
	import type { Ex } from '../lib/types.ts'
	import DurationSheet from '../components/DurationSheet.svelte'
	import ExercisePicker from '../components/ExercisePicker.svelte'
	import ExerciseTable from '../components/ExerciseTable.svelte'
	import FocusPicker from '../components/FocusPicker.svelte'
	import Icon from '../components/Icon.svelte'
	import MuscleDetailSheet from '../components/MuscleDetailSheet.svelte'
	import PlateKey from '../components/PlateKey.svelte'
	import ReorderSheet from '../components/ReorderSheet.svelte'
	import RestBar from '../components/RestBar.svelte'
	import SessionHeader from '../components/SessionHeader.svelte'
	import Sheet from '../components/Sheet.svelte'
	import SupersetSheet from '../components/SupersetSheet.svelte'
	import TemplateEditor from '../components/TemplateEditor.svelte'
	import WarmupSheet from '../components/WarmupSheet.svelte'
	import WorkoutSettings from '../components/WorkoutSettings.svelte'
	import { R } from '../lib/timer.svelte.ts'
	import { GROUP_NAMES } from '../lib/fmt.ts'

	let { id }: { id: string } = $props()
	const m = $derived(getModel())
	const wk = $derived(m.wkById.get(id))

	let now = $state(Date.now())
	onMount(() => {
		const i = setInterval(() => (now = Date.now()), 1000)
		// un numero scritto e non ancora confermato si registra uscendo dal campo: se la pagina si chiude o va in secondo piano, si esce da lì
		const leave = () => { if (document.visibilityState === 'hidden') (document.activeElement as HTMLElement | null)?.blur?.() }
		document.addEventListener('visibilitychange', leave)
		window.addEventListener('pagehide', leave)
		return () => { clearInterval(i); clearTimeout(freshTimer); clearTimeout(stripTimer); document.removeEventListener('visibilitychange', leave); window.removeEventListener('pagehide', leave); leave() }
	})

	let pickingEx = $state(false)
	let editFocus = $state(false)
	let menuFor = $state<Ex | null>(null)
	let muscleDetailFor = $state<Ex | null>(null)
	let replacing = $state<Ex | null>(null)
	let supersetFor = $state<Ex | null>(null)
	let warmingFor = $state<Ex | null>(null)
	let reordering = $state(false)
	// «Note» e «Recupero» dal menu dell'esercizio: li apre la sua card
	let toolFor = $state<{ uuid: string; kind: 'note' | 'rest' } | null>(null)
	let savingTemplate = $state(false)
	let note = $state('')
	let noteFor = ''
	$effect(() => { if (wk && noteFor !== wk.uuid) { note = wk.note; noteFor = wk.uuid } })

	const focus = $derived(new Set((wk?.focus ?? '').split(',').filter(Boolean) as MuscleGroup[]))
	// la lista di oggi: il piano (scheda o esercizi aggiunti) e, in coda, gli esercizi con serie che nel piano non ci sono
	const items = $derived(wk ? todayItems(wk) : [])
	const orphanSets = $derived(wk?.sets.filter((s) => !s.exercise) ?? [])
	const seconds = $derived(wk ? wkSeconds(wk, now) : 0)
	let timing = $state(false)
	let settingsOpen = $state(false)

	// tutte le righe nell'ordine in cui si fanno (i superset vanno a giri): serve a sapere dove scorrere e quando partire col recupero
	const orderItems = $derived<OrderItem[]>(!wk ? [] : items.map((i) => ({
		exercise: i.exercise, ...(i.superset !== undefined ? { superset: i.superset } : {}),
		rows: tableRows(i, wk.sets.filter((s) => s.exercise === i.exercise)).filter((r) => wk.isActive || r.set).map((r) => ({ id: r.id, done: !!r.set, type: rowType(r) })),
	})))
	const totals = $derived({ done: orderItems.reduce((n, i) => n + i.rows.filter((r) => r.done).length, 0), all: orderItems.reduce((n, i) => n + i.rows.length, 0) })
	// i muscoli già lavorati: quelli degli esercizi con almeno una serie fatta
	const worked = $derived<Muscle[]>([...new Set(items.flatMap((i) => (wk?.sets.some((s) => s.exercise === i.exercise) ? m.exById.get(i.exercise)?.figure.muscles ?? [] : [])))])

	// la serie appena spuntata: solo lei ha la festa del record (lampo verde, striscia in alto e medaglione), per un secondo e mezzo; la striscia dura di più
	let fresh = $state('')
	let freshTimer: ReturnType<typeof setTimeout> | undefined
	let strip = $state<{ name: string; kinds: RecordKind[] } | null>(null)
	let stripTimer: ReturnType<typeof setTimeout> | undefined
	const KIND_NAME: Record<RecordKind, () => string> = {
		weight: () => t('Peso'), oneRm: () => t('1RM stimato'), volume: () => t('Volume della serie'), reps: () => t('Ripetizioni'), duration: () => t('Durata'), distance: () => t('Distanza'),
	}
	async function onticked(ex: Ex, r: Extract<Tick, { kind: 'ticked' | 'unticked' }>) {
		if (r.kind === 'unticked') return
		fresh = r.uuid
		clearTimeout(freshTimer)
		freshTimer = setTimeout(() => (fresh = ''), 1500)
		// i tipi di record si calcolano sulle serie di prima: la prima volta di un esercizio non si festeggia (il massimale resta nello storico)
		const set = getModel().wkById.get(id)?.sets.find((s) => s.uuid === r.uuid)
		const kinds = set ? recordsOfSet(ex, set) : []
		if (kinds.length) {
			strip = { name: ex.name, kinds }
			clearTimeout(stripTimer)
			stripTimer = setTimeout(() => (strip = null), 4000)
			confetti({ x: innerWidth / 2, y: 120 })
			play('record')
		} else play('set')
		if (!wk?.isActive) return
		await tick() // il modello si aggiorna dopo la scrittura: l'ordine delle righe va letto dopo
		const order = rowOrder(orderItems)
		const item = items.find((i) => i.exercise === ex.uuid)
		if (m.settings.restTimerEnabled && restStarts(order, r.uuid)) {
			const secs = restFor({ planRest: item?.rest, restOff: ex.restOff, exerciseRest: ex.restSeconds, general: m.settings.restSeconds }, r.type === 'warmup', m.settings.warmupRestPercent)
			if (secs > 0) startRest(secs)
		}
		// in un superset la pagina passa da sola all'esercizio dopo
		if (item?.superset !== undefined && m.settings.supersetScroll) {
			const next = nextRow(order, r.uuid)
			if (next && next.exercise !== ex.uuid) document.getElementById(`ex-${next.exercise}`)?.scrollIntoView({ behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth', block: 'start' })
		}
	}

	function finish() {
		if (!wk) return
		// un allenamento senza serie non si salva: niente record, settimana o medaglie per un allenamento vuoto
		if (wk.sets.length === 0) {
			if (confirm(t('Nessuna serie registrata: un allenamento vuoto non si salva. Eliminarlo?'))) { stopRest(); deleteWorkout(wk.uuid); go('allenamento', true) }
			return
		}
		const left = totals.all - totals.done
		if (left > 0 && !confirm(tn(left, '1 serie non spuntata non verrà registrata. Terminare l\'allenamento?', '{0} serie non spuntate non verranno registrate. Terminare l\'allenamento?'))) return
		// «Termina» chiude e salva subito; nome, foto e il resto si cambiano nella schermata unica del riepilogo
		stopRest()
		finishWorkout(wk.uuid)
		go(`allenamento/${wk.uuid}/riepilogo`, true)
	}
	function remove() {
		if (!wk || !confirm(t('Eliminare questo allenamento e le sue serie?'))) return
		stopRest()
		deleteWorkout(wk.uuid)
		go('allenamento', true)
	}

	const doneSets = (ex: Ex) => wk?.sets.filter((s) => s.exercise === ex.uuid).length ?? 0
	function askReplace(ex: Ex) {
		const n = doneSets(ex)
		if (n && !confirm(tn(n, 'Ha 1 serie fatta: sostituendolo si cancella. Continuare?', 'Ha {0} serie fatte: sostituendolo si cancellano. Continuare?'))) return
		replacing = ex
		menuFor = null
	}
	function askRemove(ex: Ex) {
		const n = doneSets(ex)
		if (n && !confirm(tn(n, 'Ha 1 serie fatta: togliendolo si cancella. Continuare?', 'Ha {0} serie fatte: togliendolo si cancellano. Continuare?'))) return
		removeExercise(wk!.uuid, ex.uuid)
		menuFor = null
	}
	async function added(exs: Ex[]) {
		if (!wk) return
		const ids = addExercises(wk.uuid, exs)
		if (ids.length < exs.length) toast(t('Alcuni sono già in lista.'))
		await tick()
		if (ids[0]) document.getElementById(`ex-${ids[0]}`)?.scrollIntoView({ behavior: 'smooth', block: 'start' })
	}
</script>

<main class="screen no-tabs" use:stagger style:padding-bottom={R.endsAt && wk?.isActive ? 'calc(env(safe-area-inset-bottom) + 96px)' : undefined}>
	{#if !wk}
		<div class="bar"><button class="icon-btn" onclick={() => back('allenamenti')} aria-label={t('Indietro')}><Icon name="left" /></button></div>
		<div class="empty">{t('Allenamento non trovato.')}</div>
	{:else}
		<SessionHeader {wk} {seconds} done={totals.done} total={totals.all} muscles={worked} onback={() => back('allenamento')} onremove={remove} onfinish={finish} onsummary={() => go(`allenamento/${wk.uuid}/riepilogo`)} onduration={() => (timing = true)} onsettings={() => (settingsOpen = true)} />

		<div class="row between small muted" style="margin-bottom:var(--s-s)">
			<span class="tiny" style="font-weight:800;letter-spacing:.08em;color:{wk.isActive ? 'var(--accent)' : 'var(--text-2)'}">{wk.isActive ? t('IN CORSO') : t('CONCLUSO')}</span>
			<span class="num">{dateTime(wk.dateMs)}</span>
		</div>
		<div class="row wrap" style="margin-bottom:var(--s-s);gap:6px">
			{#each [...focus] as g}<span class="badge" style="color:var(--{g});background:color-mix(in srgb, var(--{g}) 16%, transparent)">{GROUP_NAMES[g]}</span>{/each}
			{#if wk.isActive}<button class="link small" onclick={() => (editFocus = true)}>{t('Modifica')}</button>{/if}
		</div>

		{#each items as it (it.exercise)}
			{@const ex = m.exById.get(it.exercise)}
			{#if ex}
				<ExerciseTable {wk} {it} {ex} {fresh} ss={it.superset !== undefined ? { n: it.superset, color: ssColor(it.superset) } : null}
					tool={toolFor?.uuid === ex.uuid ? toolFor.kind : null} ontool={() => (toolFor = null)} ontick={(e, r) => onticked(e, r)} onmenu={() => (menuFor = ex)} onmuscles={() => (muscleDetailFor = ex)} />
			{/if}
		{/each}

		{#if orphanSets.length}
			<div class="card">
				<b class="muted">{t('Esercizio rimosso')}</b>
				<div class="list" style="margin-top:8px">{#each orphanSets as s (s.uuid)}<div class="item num"><div class="grow">{setLine(s.weight, s.reps, s.singleArm)}</div>{#if s.isWarmup}<span class="badge">{t('risc.')}</span>{/if}<button class="icon-btn" aria-label={t('Elimina serie')} onclick={() => confirm(t('Elimina serie') + '?') && deleteSet(s.uuid)}><Icon name="trash" size={16} /></button></div>{/each}</div>
			</div>
		{/if}

		<button class="btn block" style="margin-top:12px" onclick={() => (pickingEx = true)}><Icon name="plus" size={20} />{t('Aggiungi esercizio')}</button>

		{#if items.length}<button class="btn block" style="margin-top:12px" onclick={() => (savingTemplate = true)}><Icon name="list" size={20} />{t('Salva come giorno')}</button>{/if}

		<label class="field" style="margin-top:16px"><span>{t('Note')}</span><textarea class="textarea" bind:value={note} onchange={() => patchWorkout(wk.uuid, { note })} maxlength="2000" placeholder={t('Com\'è andata?')}></textarea></label>
	{/if}
</main>

{#if strip}
	<!-- la striscia dei record: sopra la testata ma senza prendere i tocchi (pointer-events) -->
	<div class="strip" role="status"><Icon name="medal" size={22} /><div class="grow"><b class="ellipsis">{strip.name}</b><div class="small">{t('Nuovo record')}: {strip.kinds.map((k) => KIND_NAME[k]()).join(' · ')}</div></div></div>
{/if}

{#if wk?.isActive}<RestBar /><PlateKey {wk} />{/if}

{#if settingsOpen}<Sheet title={t('Impostazioni')} onclose={() => (settingsOpen = false)}><WorkoutSettings /></Sheet>{/if}
{#if timing && wk}<DurationSheet {wk} {now} onclose={() => (timing = false)} />{/if}
{#if pickingEx && wk}<ExercisePicker {focus} onclose={() => (pickingEx = false)} onpickmany={added} />{/if}
{#if replacing && wk}<ExercisePicker {focus} onclose={() => (replacing = null)} onpick={(ex) => { if (items.some((i) => i.exercise === ex.uuid)) { toast(t('È già in lista.')); return } replaceExercise(wk.uuid, replacing!.uuid, ex.uuid) }} />{/if}
{#if menuFor && wk}
	{@const ex = menuFor}
	{@const inSs = items.find((i) => i.exercise === ex.uuid)?.superset !== undefined}
	{@const cur = m.exById.get(ex.uuid)?.unit}
	<Sheet title={ex.name} onclose={() => (menuFor = null)}>
		<div class="stack">
			<button class="btn block" onclick={() => { const id = menuFor!.uuid; menuFor = null; go('macchinari/' + id) }}><Icon name="machine" size={18} />{t('Vedi macchinario')}</button>
			<button class="btn block" onclick={() => { toolFor = { uuid: ex.uuid, kind: 'note' }; menuFor = null }}><Icon name="edit" size={18} />{t('Note')}</button>
			{#if m.settings.restTimerEnabled}<button class="btn block" onclick={() => { toolFor = { uuid: ex.uuid, kind: 'rest' }; menuFor = null }}><Icon name="timer" size={18} />{t('Recupero')}</button>{/if}
			{#if hasWarmup(ex.measure)}<button class="btn block" onclick={() => { warmingFor = ex; menuFor = null }}><Icon name="flame" size={18} />{t('Aggiungi riscaldamento')}</button>{/if}
			<button class="btn block" onclick={() => { supersetFor = ex; menuFor = null }}><Icon name="repeat" size={18} />{inSs ? t('Superset') : t('Aggiungi a superset')}</button>
			{#if items.length > 1}<button class="btn block" onclick={() => { reordering = true; menuFor = null }}><Icon name="list" size={18} />{t('Riordina')}</button>{/if}
			<button class="btn block" onclick={() => askReplace(ex)}><Icon name="repeat" size={18} />{t('Sostituisci')}</button>
			<div class="field"><span class="sec-title" style="margin:0 4px 6px">{t('Unità di questo macchinario')}</span>
				<div class="seg tall" role="group" aria-label={t('Unità di questo macchinario')}>
					{#each [[undefined, t('Generale') + ' · ' + m.settings.unit], ['kg', 'kg'], ['lb', 'lb']] as [u, label]}<button class:on={cur === u} aria-pressed={cur === u} onclick={() => setExerciseUnit(ex.uuid, u as 'kg' | 'lb' | undefined)}>{label}</button>{/each}
				</div></div>
			<button class="btn danger block" onclick={() => askRemove(ex)}><Icon name="trash" size={18} />{t('Togli dalla lista')}</button>
		</div>
	</Sheet>
{/if}
{#if warmingFor && wk}<WarmupSheet {wk} ex={warmingFor} onclose={() => (warmingFor = null)} />{/if}
{#if supersetFor && wk}
	<SupersetSheet exercise={supersetFor.uuid} {items} onjoin={(ids) => setSuperset(wk.uuid, ids)} onleave={() => clearSuperset(wk.uuid, supersetFor!.uuid)} onclose={() => (supersetFor = null)} />
{/if}
{#if reordering && wk}
	<ReorderSheet names={items.flatMap((i) => (m.exById.get(i.exercise) ? [{ id: i.exercise, name: m.exById.get(i.exercise)!.name }] : []))} onorder={(o) => reorderExercises(wk.uuid, o)} onclose={() => (reordering = false)} />
{/if}
{#if savingTemplate && wk}<TemplateEditor initial={{ name: wk.name, items: itemsFromWorkout(wk) }} onclose={() => (savingTemplate = false)} onsaved={() => toast(t('Giorno salvato.'))} />{/if}
{#if editFocus && wk}<FocusPicker workout={wk} onclose={() => (editFocus = false)} />{/if}
{#if muscleDetailFor}<MuscleDetailSheet ex={muscleDetailFor} onclose={() => (muscleDetailFor = null)} />{/if}

<style>
	.tall :global(button) { min-height: 44px; }
	.strip { position: fixed; z-index: 30; top: calc(env(safe-area-inset-top, 0px) + var(--s-s)); left: var(--s-m); right: var(--s-m); max-width: 616px; margin: 0 auto; pointer-events: none; display: flex; align-items: center; gap: var(--s-m); padding: var(--s-m) var(--s-l); border-radius: var(--r-s); background: var(--accent); color: var(--on-accent); box-shadow: 0 10px 30px color-mix(in srgb, black 50%, transparent); animation: strip-in var(--dur-3) var(--ease-out); }
	.strip b { display: block; }
	@keyframes strip-in { from { transform: translateY(-120%); opacity: 0; } }
	@media (min-width: 900px) { .strip { left: calc(var(--rail) + var(--s-m)); } }
</style>
