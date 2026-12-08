<script lang="ts">
	import { onMount } from 'svelte'
	import { defaultBarWeightFor, plateMode } from '@common/domain.ts'
	import { suggestedGlyph } from '@common/glyph.ts'
	import { editRow, weightCodec } from '../lib/live.ts'
	import { t } from '../lib/i18n.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import { R } from '../lib/timer.svelte.ts'
	import type { Ex, Wk } from '../lib/types.ts'
	import Icon from './Icon.svelte'
	import PlateSheet from './PlateSheet.svelte'

	/**
	 * Il tasto «Dischi» che compare sopra la tastiera mentre scrivi il peso di una serie (dove il calcolatore dischi c'e'): apre il foglio con il disegno
	 * della sbarra. Sta fisso sopra la tastiera (visualViewport; su iPhone la finestra non si accorcia) e non prende il fuoco al campo.
	 */
	let { wk }: { wk: Wk } = $props()
	const m = $derived(getModel())

	let on = $state<{ ex: Ex; rowId: string; el: HTMLInputElement } | null>(null)
	let sheet = $state<{ ex: Ex; rowId: string; kg: number | null } | null>(null)
	let bottom = $state(0)
	let pressing = false

	function modeOf(ex: Ex) {
		const barKg = ex.barWeight ?? defaultBarWeightFor(ex.glyphName ?? suggestedGlyph(ex.name, ex.muscleGroup), ex.name)
		return m.settings.plateCalculatorEnabled ? plateMode(ex.glyphName ?? suggestedGlyph(ex.name, ex.muscleGroup), ex.name, barKg, ex.plateLoaded) : null
	}
	const place = () => {
		const v = window.visualViewport
		// quanto la tastiera copre dal fondo: la parte della finestra che la vista non mostra
		const kb = v ? Math.max(0, window.innerHeight - v.height - v.offsetTop) : 0
		bottom = kb
	}
	function focusin(e: FocusEvent) {
		const el = e.target
		if (!(el instanceof HTMLInputElement)) return
		const k = /^(.+):(.+):weight$/.exec(el.dataset.key ?? '')
		const ex = k ? m.exById.get(k[1]!) : undefined
		if (!k || !ex || !modeOf(ex)) return
		on = { ex, rowId: k[2]!, el }
		place()
	}
	function focusout() {
		// il tocco sul tasto toglie il fuoco al campo un attimo prima del click: si aspetta
		setTimeout(() => { if (!pressing && !(document.activeElement instanceof HTMLInputElement && document.activeElement.dataset.key?.endsWith(':weight'))) on = null }, 250)
	}
	onMount(() => {
		document.addEventListener('focusin', focusin)
		document.addEventListener('focusout', focusout)
		window.visualViewport?.addEventListener('resize', place)
		window.visualViewport?.addEventListener('scroll', place)
		return () => {
			document.removeEventListener('focusin', focusin); document.removeEventListener('focusout', focusout)
			window.visualViewport?.removeEventListener('resize', place); window.visualViewport?.removeEventListener('scroll', place)
		}
	})

	function open() {
		if (!on) return
		const { ex, rowId, el } = on
		const raw = Number(el.value.trim().replace(',', '.'))
		// il valore scritto e' nel modo del macchinario (totale, per lato, solo dischi): il foglio lavora sul totale
		const kg = el.value.trim() !== '' && Number.isFinite(raw) && raw > 0 ? weightCodec(ex).toKg(raw) : null
		el.blur() // il numero scritto si registra uscendo dal campo
		on = null
		pressing = false
		sheet = { ex, rowId, kg }
	}
</script>

{#if on && !sheet}
	<!-- sopra la tastiera; senza tastiera sopra la barra del recupero; non copre altro: e' solo un tasto -->
	<button class="key" style:bottom={bottom > 0 ? `${bottom + 8}px` : `calc(env(safe-area-inset-bottom, 0px) + ${R.endsAt ? 84 : 12}px)`}
		onpointerdown={(e) => { e.preventDefault(); pressing = true; setTimeout(() => (pressing = false), 800) }} onclick={open} aria-label={t('Calcolatore dischi')}>
		<Icon name="weight" size={20} />{t('Dischi')}
	</button>
{/if}
{#if sheet}
	<PlateSheet ex={sheet.ex} kg={sheet.kg} onuse={(kg) => editRow(wk.uuid, sheet!.ex.uuid, sheet!.rowId, { weight: kg })} onclose={() => (sheet = null)} />
{/if}

<style>
	.key { position: fixed; right: var(--s-m); z-index: 35; display: inline-flex; align-items: center; gap: var(--s-s); min-height: 44px; padding: 0 var(--s-l); border: 0; border-radius: 22px; background: var(--accent); color: var(--on-accent); font-weight: 700; box-shadow: 0 6px 20px color-mix(in srgb, black 45%, transparent); }
	.key:active { transform: scale(0.97); }
</style>
