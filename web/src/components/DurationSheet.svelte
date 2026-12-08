<script lang="ts">
	import { editWorkoutTimes, setPaused } from '../lib/actions.ts'
	import { clock, wkSeconds } from '../lib/fmt.ts'
	import { t } from '../lib/i18n.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import type { Wk } from '../lib/types.ts'
	import Icon from './Icon.svelte'
	import Sheet from './Sheet.svelte'

	/** Toccando la durata: tempo e ora di inizio da cambiare a mano, pausa e ripresa. La durata è quella di `wkSeconds` (pause tolte). */
	let { wk, now, onclose }: { wk: Wk; now: number; onclose: () => void } = $props()

	const local = (ms: number) => {
		const d = new Date(ms), p = (n: number) => String(n).padStart(2, '0')
		return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}`
	}
	const secs = wkSeconds(wk, now)
	let start = $state(local(wk.dateMs))
	let hours = $state(Math.floor(secs / 3600))
	let minutes = $state(Math.floor((secs % 3600) / 60))
	// l'ultimo dei due campi toccato vince: cambiare l'inizio di un allenamento in corso cambia la durata, e viceversa
	let touched = $state<'start' | 'dur' | null>(null)
	const paused = $derived(!!wk.pausedAt)
	const live = $derived(wkSeconds(wk, now))

	function save() {
		if (touched === 'start') {
			const ms = new Date(start).getTime()
			if (!Number.isFinite(ms) || ms > Date.now()) { toast(t('L\'inizio non può essere nel futuro.')); return }
			editWorkoutTimes(wk.uuid, { date: ms })
		} else if (touched === 'dur') {
			editWorkoutTimes(wk.uuid, { seconds: Math.max(0, Math.round(hours) * 3600 + Math.round(minutes) * 60) })
		}
		onclose()
	}
</script>

<Sheet title={t('Durata')} {onclose}>
	<div class="stack">
		<div class="big num" aria-live="off">{clock(live)}</div>
		{#if wk.isActive}
			<button class="btn block" class:primary={paused} onclick={() => { setPaused(wk.uuid, !paused); onclose() }}>
				<Icon name={paused ? 'play' : 'pause'} size={18} />{paused ? t('Riprendi') : t('Pausa')}
			</button>
		{/if}
		<label class="field"><span>{t('Inizio')}</span><input class="input" type="datetime-local" bind:value={start} max={local(Date.now())} oninput={() => (touched = 'start')} /></label>
		<div class="field"><span>{t('Durata')}</span>
			<div class="row">
				<label class="grow"><input class="input num" type="number" inputmode="numeric" min="0" max="48" aria-label={t('Ore')} bind:value={hours} oninput={() => (touched = 'dur')} /><span class="small muted">{t('ore')}</span></label>
				<label class="grow"><input class="input num" type="number" inputmode="numeric" min="0" max="59" aria-label={t('Minuti')} bind:value={minutes} oninput={() => (touched = 'dur')} /><span class="small muted">{t('min')}</span></label>
			</div>
		</div>
		<button class="btn primary block" onclick={save} disabled={touched === null}>{t('Salva')}</button>
	</div>
</Sheet>

<style>
	.big { font-size: var(--fs-display); font-weight: 800; text-align: center; }
	label.grow { display: flex; align-items: center; gap: var(--s-s); }
</style>
