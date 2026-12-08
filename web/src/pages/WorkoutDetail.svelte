<script lang="ts">
	import { deleteWorkout, itemsFromWorkout, repeatWorkout } from '../lib/actions.ts'
	import { setText } from '../lib/exstats.ts'
	import { V, dateTime, duration, wkSeconds } from '../lib/fmt.ts'
	import { t } from '../lib/i18n.ts'
	import { recordsOfSet } from '../lib/live.ts'
	import { back, go } from '../lib/router.svelte.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import { stagger } from '../lib/fx.ts'
	import { exerciseSets, musclePercent, workoutShareCard, workoutTitle } from '../lib/workout-view.ts'
	import Icon from '../components/Icon.svelte'
	import Sheet from '../components/Sheet.svelte'
	import ShareImageSheet from '../components/ShareImageSheet.svelte'
	import TemplateEditor from '../components/TemplateEditor.svelte'
	import WorkoutPhotos from '../components/WorkoutPhotos.svelte'

	/**
	 * 4.4: un allenamento concluso da leggere (si apre da «Me», dal Calendario e dallo storico di un esercizio). Modificarlo passa dalla
	 * pagina della sessione, come prima; il menu (4.3) ha anche i dettagli, «salva come scheda», condividi ed elimina.
	 */
	let { id }: { id: string } = $props()
	const m = $derived(getModel())
	const wk = $derived(m.wkById.get(id))

	// uno ancora in corso si fa nella sessione
	$effect(() => { if (wk?.isActive) go(`allenamento/${wk.uuid}`, true) })

	const groups = $derived(wk ? exerciseSets(wk, m) : [])
	const muscles = $derived(wk ? musclePercent(wk, m) : [])
	const mark = (s: { isWarmup: boolean }, i: number, all: { isWarmup: boolean }[]) => (s.isWarmup ? t('R') : String(all.slice(0, i + 1).filter((x) => !x.isWarmup).length))

	let menu = $state(false)
	let sharing = $state(false)
	let saving = $state(false)

	function remove() {
		if (!wk || !confirm(t('Eliminare questo allenamento e le sue serie?'))) return
		deleteWorkout(wk.uuid)
		go('me', true)
	}
	const pick = (fn: () => void) => () => { menu = false; fn() }
</script>

<main class="screen no-tabs" use:stagger>
	{#if !wk}
		<div class="bar"><button class="icon-btn" onclick={() => back('me')} aria-label={t('Indietro')}><Icon name="left" /></button></div>
		<div class="empty">{t('Allenamento non trovato.')}</div>
	{:else}
		<div class="bar">
			<button class="icon-btn" onclick={() => back('me')} aria-label={t('Indietro')}><Icon name="left" /></button>
			<h1 class="small ellipsis">{workoutTitle(wk)}</h1>
			<button class="icon-btn" onclick={() => (menu = true)} aria-label={t('Altro')}><Icon name="more" /></button>
		</div>
		<div class="small muted center" style="margin-bottom:var(--s-m)">{dateTime(wk.dateMs)}</div>

		<div class="tiles">
			<div class="card"><div class="tiny muted">{t('Durata')}</div><b class="num big">{wk.endedMs ? duration(wkSeconds(wk)) : '-'}</b></div>
			<div class="card"><div class="tiny muted">{t('Volume')}</div><b class="num big">{V(wk.volume)}</b></div>
			<div class="card"><div class="tiny muted">{t('Serie')}</div><b class="num big">{wk.workingSets}</b></div>
			<div class="card"><div class="tiny muted">{t('Record')}</div><b class="num big">{wk.prCount}</b></div>
		</div>

		{#if wk.note.trim()}<p class="note">{wk.note}</p>{/if}
		{#if wk.photos?.length}<div style="margin-top:var(--s-m)"><WorkoutPhotos photos={wk.photos} /></div>{/if}

		{#if muscles.length}
			<div class="sec-title">{t('Muscoli lavorati')}</div>
			<div class="card stack" style="gap:var(--s-s)">
				{#each muscles.slice(0, 8) as x (x.muscle)}
					<div class="mrow"><span class="ellipsis">{x.name}</span><div class="mbar" aria-hidden="true"><i style:width="{x.pct}%"></i></div><b class="num">{x.pct}%</b></div>
				{/each}
			</div>
		{/if}

		<div class="sec-title">{t('Esercizi')}</div>
		{#each groups as g (g.exercise ?? '')}
			<div class="card ex">
				{#if g.ex}
					<button class="name" onclick={() => go(`macchinari/${g.ex!.uuid}`)}><b class="ellipsis">{g.ex.name}</b><Icon name="right" size={18} /></button>
				{:else}<b class="muted">{t('Esercizio rimosso')}</b>{/if}
				<ol class="sets">
					{#each g.sets as s, i (s.uuid)}
						<li class="row">
							<span class="idx num" class:warm={s.isWarmup}>{mark(s, i, g.sets)}</span>
							<span class="grow num" style="font-weight:600">{g.ex ? setText(g.ex, s) : `${s.weight} × ${s.reps}`}</span>
							{#if s.isWarmup}<span class="badge">{t('risc.')}</span>{/if}
							{#if g.ex && recordsOfSet(g.ex, s).length}<span class="rec" role="img" aria-label={t('Record')}><Icon name="medal" size={18} /></span>{/if}
						</li>
					{/each}
				</ol>
			</div>
		{/each}
		{#if !groups.length}<div class="empty">{t('Nessuna serie in questo allenamento.')}</div>{/if}
	{/if}
</main>

{#if menu && wk}
	<Sheet title={workoutTitle(wk)} onclose={() => (menu = false)}>
		<div class="stack">
			{#if itemsFromWorkout(wk).length && !m.workouts.some((w) => w.isActive)}<button class="btn primary block" onclick={pick(() => go(`allenamento/${repeatWorkout(wk)}`))}><Icon name="repeat" size={18} />{t('Ripeti')}</button>{/if}
			<button class="btn block" onclick={pick(() => go(`allenamento/${wk.uuid}`))}><Icon name="edit" size={18} />{t('Modifica serie')}</button>
			<button class="btn block" onclick={pick(() => go(`allenamento/${wk.uuid}/salva`))}><Icon name="sliders" size={18} />{t('Modifica i dettagli')}</button>
			{#if itemsFromWorkout(wk).length}<button class="btn block" onclick={pick(() => (saving = true))}><Icon name="list" size={18} />{t('Salva come giorno')}</button>{/if}
			<button class="btn block" onclick={pick(() => (sharing = true))}><Icon name="share" size={18} />{t('Condividi come immagine')}</button>
			<button class="btn danger block" onclick={pick(remove)}><Icon name="trash" size={18} />{t('Elimina')}</button>
		</div>
	</Sheet>
{/if}
{#if sharing && wk}<ShareImageSheet card={workoutShareCard(wk, m)} filename="peak-allenamento" onclose={() => (sharing = false)} />{/if}
{#if saving && wk}<TemplateEditor initial={{ name: wk.name, items: itemsFromWorkout(wk) }} onclose={() => (saving = false)} onsaved={() => toast(t('Giorno salvato.'))} />{/if}

<style>
	.tiles { display: grid; grid-template-columns: 1fr 1fr; gap: var(--s-s); }
	.big { display: block; font-size: var(--fs-title); }
	.note { margin-top: var(--s-m); white-space: pre-wrap; overflow-wrap: anywhere; }
	.mrow { display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 1.4fr) 44px; align-items: center; gap: var(--s-s); }
	.mrow b { text-align: right; }
	.mbar { height: var(--s-s); border-radius: var(--r-xs); background: var(--card-strong); overflow: hidden; }
	.mbar i { display: block; height: 100%; background: var(--accent); }
	.ex { margin-bottom: var(--s-s); }
	.name { display: flex; align-items: center; justify-content: space-between; gap: var(--s-s); width: 100%; min-height: 44px; border: 0; background: none; color: inherit; text-align: left; padding: 0; }
	.sets { list-style: none; margin: var(--s-xs) 0 0; padding: 0; display: flex; flex-direction: column; gap: var(--s-xs); }
	.sets li { min-height: 36px; }
	.idx { width: 28px; text-align: center; color: var(--text-2); font-weight: 700; }
	.idx.warm { color: var(--accent); }
	.rec { color: var(--accent); display: grid; place-items: center; }
</style>
