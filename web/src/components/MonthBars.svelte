<script lang="ts">
	import { localDate } from '@common/statistics.ts'
	import { barFraction } from '../lib/fmt.ts'
	import { inview } from '../lib/fx.ts'
	import { locale, t } from '../lib/i18n.ts'

	/**
	 * Una barra per mese (gli ultimi 12), dal più vecchio; quella di `selected` è piena e col valore sopra. Toccando una barra si passa a quel mese (`onpick`).
	 * `format` scrive un valore; `label` e `summary` sono l'alternativa testuale. Nessun accesso allo store.
	 */
	let { months, selected, format, label, summary = '', onpick }: {
		months: { month: string; value: number }[]; selected: string; format: (n: number) => string; label: string; summary?: string; onpick?: (month: string) => void
	} = $props()

	const max = $derived(Math.max(0, ...months.map((m) => m.value)))
	const initial = new Intl.DateTimeFormat(locale, { month: 'narrow' })
	const long = new Intl.DateTimeFormat(locale, { month: 'long', year: 'numeric' })
	const at = (m: string) => localDate(`${m}-01`)
</script>

<div class="mb" role="group" aria-label={summary ? `${label}. ${summary}` : label} use:inview>
	<div class="cols">
		{#each months as m, i (m.month)}
			<button class="col" class:on={m.month === selected} style="--i:{i}" onclick={() => onpick?.(m.month)} aria-pressed={m.month === selected} aria-label="{long.format(at(m.month))}: {format(m.value)}">
				<span class="val num tiny">{m.month === selected ? format(m.value) : ''}</span>
				<span class="well"><i class:zero={m.value === 0} style="height:{m.value === 0 ? 4 : Math.max(6, barFraction(m.value, max) * 100)}%"></i></span>
				<span class="ml tiny">{initial.format(at(m.month))}</span>
			</button>
		{/each}
	</div>
</div>

<style>
	.cols { display: flex; gap: var(--s-xs); }
	.col { flex: 1; min-width: 0; display: flex; flex-direction: column; align-items: center; gap: var(--s-xs); padding: 0; background: none; border: 0; color: var(--text-3); border-radius: var(--r-xs); touch-action: manipulation; }
	.col:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }
	/* il valore del mese scelto può essere più largo della colonna: sta centrato e sporge da tutte e due le parti */
	.val { height: 1.3em; color: var(--text); font-weight: 700; white-space: nowrap; }
	.well { width: 100%; height: 120px; display: flex; align-items: flex-end; }
	i { display: block; width: 100%; border-radius: 6px 6px 3px 3px; background: rgba(var(--accent-rgb), 0.3); transform-origin: bottom; transition: transform 400ms var(--ease-out) calc(var(--i) * 20ms), height var(--dur-3) var(--ease-out), background-color var(--dur-2) var(--ease-out); }
	.on i { background: var(--accent); }
	i.zero { background: var(--card-strong); }
	.on .ml { color: var(--accent); font-weight: 800; }
	.mb:global([data-in='0']) i { transform: scaleY(0); }
	@media (prefers-reduced-motion: reduce) { i { transition: none; } }
</style>
