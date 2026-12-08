<script lang="ts">
	import { PLATES_KG_ALL, PLATES_LB_ALL, round2, toDisplay } from '@common/domain.ts'
	import { setSetting } from '../lib/actions.ts'
	import { fromUnit, unit } from '../lib/fmt.ts'
	import { locale, t } from '../lib/i18n.ts'
	import { getModel } from '../lib/store.svelte.ts'

	/**
	 * I dischi disponibili da accendere e spegnere (impostazione `availablePlates`, sempre in kg): quelli di serie dell'unita' piu' i tuoi.
	 * Un disco su misura si aggiunge scrivendo il peso e, spento, sparisce. Lo usano le impostazioni e il foglio dei dischi.
	 */
	const s = $derived(getModel().settings)
	const shown = (kg: number) => round2(toDisplay(kg, s.unit))
	const standard = $derived(s.unit === 'kg' ? PLATES_KG_ALL : PLATES_LB_ALL)
	const has = (p: number) => s.availablePlates.some((x) => Math.abs(shown(x) - p) < 0.01)
	// i di serie e quelli su misura, dal piu' pesante
	const chips = $derived([...new Set([...standard, ...s.availablePlates.map(shown)].map((p) => round2(p)))].sort((a, b) => b - a))
	const nf = (v: number) => new Intl.NumberFormat(locale, { maximumFractionDigits: 2 }).format(v)

	function toggle(p: number) {
		const next = has(p) ? s.availablePlates.filter((x) => Math.abs(shown(x) - p) >= 0.01) : [...s.availablePlates, fromUnit(p)]
		setSetting('availablePlates', next.sort((a, b) => b - a))
	}
	let custom = $state('')
	function add() {
		const v = Number(custom.trim().replace(',', '.'))
		if (!(v > 0) || !Number.isFinite(v) || has(round2(v)) || s.availablePlates.length >= 20) return
		setSetting('availablePlates', [...s.availablePlates, fromUnit(round2(v))].sort((a, b) => b - a))
		custom = ''
	}
</script>

<div class="stack">
	<div class="chips wrap" role="group" aria-label={t('Dischi disponibili')}>
		{#each chips as p (p)}<button class="chip" class:on={has(p)} aria-pressed={has(p)} onclick={() => toggle(p)}>{nf(p)} {unit()}</button>{/each}
	</div>
	<div class="row">
		<input class="input num" inputmode="decimal" enterkeyhint="done" placeholder={t('Disco su misura')} aria-label={t('Disco su misura')} bind:value={custom} onkeydown={(e) => e.key === 'Enter' && add()} />
		<button class="btn" onclick={add} disabled={!custom.trim()}>{t('Aggiungi')}</button>
	</div>
</div>

<style>
	.chips.wrap { flex-wrap: wrap; overflow: visible; }
	.chip { min-height: 44px; }
</style>
