<script lang="ts">
	import { onMount } from 'svelte'
	import { saveWorkout, setSetting, templateChanges, updateTemplateFromWorkout } from '../lib/actions.ts'
	import { V, dateTime, wkSeconds } from '../lib/fmt.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { back, go } from '../lib/router.svelte.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import { stagger } from '../lib/fx.ts'
	import Icon from '../components/Icon.svelte'
	import Sheet from '../components/Sheet.svelte'
	import WorkoutPhotos from '../components/WorkoutPhotos.svelte'

	/**
	 * 7.1: la pagina dopo «Termina» (l'allenamento si chiude solo qui, con «Salva») e, per uno già concluso, «Modifica i dettagli»:
	 * nome, descrizione, inizio e durata, fino a 3 foto, chi lo vede e, se la lista è cambiata, se aggiornare il giorno di partenza.
	 */
	let { id }: { id: string } = $props()
	const m = $derived(getModel())
	const wk = $derived(m.wkById.get(id))

	let name = $state('')
	let note = $state('')
	let photos = $state<string[]>([])
	let vis = $state<'me' | 'friends'>('me')
	let start = $state('')
	let hours = $state(0)
	let minutes = $state(0)
	// l'ultimo dei due campi toccato vince: cambiare l'inizio cambia la durata, e viceversa (come nel foglio della durata)
	let touched = $state<'start' | 'dur' | null>(null)
	let update = $state(false)
	let asking = $state(false)
	let init = ''

	const local = (ms: number) => {
		const d = new Date(ms), p = (n: number) => String(n).padStart(2, '0')
		return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}`
	}
	$effect(() => {
		if (!wk || init === wk.uuid) return
		init = wk.uuid
		name = wk.name
		note = wk.note
		photos = [...(wk.photos ?? [])]
		vis = wk.visibility ?? (wk.isActive && m.settings.defaultVisibility === 'friends' ? 'friends' : 'me')
		start = local(wk.dateMs)
		const s = wkSeconds(wk)
		hours = Math.floor(s / 3600)
		minutes = Math.floor((s % 3600) / 60)
		// la prima volta si chiede chi può vedere gli allenamenti; finché non si risponde vale «solo io»
		asking = wk.isActive && m.settings.defaultVisibility === ''
	})
	function answer(v: 'me' | 'friends') {
		setSetting('defaultVisibility', v)
		vis = v
		asking = false
	}

	// 6.8: cosa è cambiato rispetto al giorno da cui è partito. Mai aggiornato in silenzio: di base «Tieni l'originale».
	const tc = $derived(wk?.isActive ? templateChanges(wk) : null)
	const changeLine = $derived.by(() => {
		if (!tc) return ''
		const c = tc.changes
		return [
			c.extraSets ? tn(c.extraSets, 'Hai aggiunto 1 serie', 'Hai aggiunto {0} serie') : '',
			c.added ? tn(c.added, '1 esercizio in più', '{0} esercizi in più') : '',
			c.removed ? tn(c.removed, '1 esercizio in meno', '{0} esercizi in meno') : '',
			c.moved ? t('Ordine cambiato') : '',
		].filter(Boolean).join(' · ')
	})

	function save() {
		if (!wk) return
		let times: { date?: number; seconds?: number } | undefined
		if (touched === 'start') {
			const ms = new Date(start).getTime()
			if (!Number.isFinite(ms) || ms > Date.now()) { toast(t('L\'inizio non può essere nel futuro.')); return }
			times = { date: ms }
		} else if (touched === 'dur') times = { seconds: Math.max(0, Math.round(hours) * 3600 + Math.round(minutes) * 60) }
		const wasActive = wk.isActive
		if (tc && update) updateTemplateFromWorkout(tc.tpl, wk)
		saveWorkout(wk.uuid, { name, note, photos, visibility: vis, ...(times ? { times } : {}) })
		go(wasActive ? `allenamento/${wk.uuid}/riepilogo` : `allenamento/${wk.uuid}/dettaglio`, true)
	}
</script>

<main class="screen no-tabs" use:stagger>
	{#if !wk}
		<div class="bar"><button class="icon-btn" onclick={() => back('allenamento')} aria-label={t('Indietro')}><Icon name="left" /></button></div>
		<div class="empty">{t('Allenamento non trovato.')}</div>
	{:else}
		<div class="bar">
			<button class="icon-btn" onclick={() => back(`allenamento/${wk.uuid}`)} aria-label={t('Indietro')}><Icon name="left" /></button>
			<h1 class="small">{wk.isActive ? t('Salva allenamento') : t('Dettagli dell\'allenamento')}</h1>
			<button class="btn small primary" onclick={save}>{t('Salva')}</button>
		</div>

		<div class="stack">
			<label class="field"><span>{t('Nome')}</span><input class="input" bind:value={name} maxlength="80" placeholder={dateTime(wk.dateMs)} /></label>
			<label class="field"><span>{t('Descrizione')}</span><textarea class="textarea" bind:value={note} maxlength="2000" placeholder={t('Com\'è andata?')}></textarea></label>

			<div class="card nums">
				<div><div class="tiny muted">{t('Volume')}</div><b class="num">{V(wk.volume)}</b></div>
				<div><div class="tiny muted">{t('Serie')}</div><b class="num">{wk.workingSets}</b></div>
			</div>

			<label class="field"><span>{t('Inizio')}</span><input class="input" type="datetime-local" bind:value={start} min="2000-01-01T00:00" max={local(Date.now())} oninput={() => (touched = 'start')} /></label>
			<div class="field"><span class="sec-title" style="margin:0 4px 6px">{t('Durata')}</span>
				<div class="row">
					<label class="grow dur"><input class="input num" type="number" inputmode="numeric" min="0" max="48" aria-label={t('Ore')} bind:value={hours} oninput={() => (touched = 'dur')} /><span class="small muted">{t('ore')}</span></label>
					<label class="grow dur"><input class="input num" type="number" inputmode="numeric" min="0" max="59" aria-label={t('Minuti')} bind:value={minutes} oninput={() => (touched = 'dur')} /><span class="small muted">{t('min')}</span></label>
				</div>
			</div>

			<div class="field"><span class="sec-title" style="margin:0 4px 6px">{t('Foto')}</span><WorkoutPhotos {photos} onchange={(p) => (photos = p)} /></div>

			<div class="field"><span class="sec-title" style="margin:0 4px 6px">{t('Chi può vederlo')}</span>
				<div class="seg tall" role="group" aria-label={t('Chi può vederlo')}>
					<button class:on={vis === 'me'} aria-pressed={vis === 'me'} onclick={() => (vis = 'me')}>{t('Solo io')}</button>
					<button class:on={vis === 'friends'} aria-pressed={vis === 'friends'} onclick={() => (vis = 'friends')}>{t('Amici')}</button>
				</div>
			</div>

			{#if tc}
				<div class="card stack">
					<b>{t('Aggiornare il giorno «{0}»?', tc.tpl.name)}</b>
					<div class="small muted">{changeLine}</div>
					<div class="seg tall" role="group" aria-label={t('Giorno di partenza')}>
						<button class:on={!update} aria-pressed={!update} onclick={() => (update = false)}>{t('Tieni l\'originale')}</button>
						<button class:on={update} aria-pressed={update} onclick={() => (update = true)}>{t('Aggiorna')}</button>
					</div>
				</div>
			{/if}

			<button class="btn primary block" onclick={save}>{t('Salva')}</button>
		</div>
	{/if}
</main>

{#if asking}
	<Sheet title={t('Chi può vedere i tuoi allenamenti?')} onclose={() => (asking = false)}>
		<div class="stack">
			<p class="small muted">{t('Lo chiediamo una volta. Il valore vale per quelli nuovi e lo cambi in ogni allenamento; quelli vecchi restano privati.')}</p>
			<button class="btn block" onclick={() => answer('me')}><Icon name="user" size={18} />{t('Solo io')}</button>
			<button class="btn primary block" onclick={() => answer('friends')}><Icon name="users" size={18} />{t('I miei amici')}</button>
		</div>
	</Sheet>
{/if}

<style>
	.tall :global(button) { min-height: 44px; }
	.nums { display: flex; gap: var(--s-xl); }
	.nums b { font-size: var(--fs-subhead); }
	label.dur { display: flex; align-items: center; gap: var(--s-s); }
</style>
