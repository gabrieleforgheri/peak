<script lang="ts">
	import { monthGrid, type WeekStart } from '@common/statistics.ts'
	import { locale, t, tn } from '../lib/i18n.ts'

	/**
	 * Un mese di calendario: i giorni con un allenamento sono cerchi pieni (col numero dei giorni e, in grande, il nome dell'allenamento sotto).
	 * Un giorno con allenamenti si tocca (`onpick`); un giorno vuoto fino a oggi, nel mese grande, apre `onadd` (4.2: allenamento in una data passata). Con `compact` è il mese piccolo della vista anno.
	 * Nessun accesso allo store: `names` dà i nomi degli allenamenti di ogni giorno ('AAAA-MM-GG' -> elenco, il giorno senza allenamenti manca).
	 */
	let { year, month, first = 'mon', names, today, compact = false, onpick, onadd, ontitle }: {
		year: number; month: number; first?: WeekStart
		names: Map<string, string[]>
		/** Oggi, 'AAAA-MM-GG': ha l'anello. */
		today: string
		compact?: boolean
		onpick?: (day: string) => void
		onadd?: (day: string) => void
		/** Con compact: il titolo del mese si tocca (apre il mese). */
		ontitle?: () => void
	} = $props()

	const rows = $derived(monthGrid(year, month, first))
	const dayNum = (day: string) => Number(day.slice(8))
	// le iniziali dei giorni nell'ordine della prima colonna: 2024-01-01 è un lunedì
	const weekdays = $derived(Array.from({ length: 7 }, (_, i) => new Intl.DateTimeFormat(locale, { weekday: 'narrow' }).format(new Date(2024, 0, 1 + ((i + ({ mon: 0, sun: 6, sat: 5 }[first])) % 7)))))
	const title = $derived(new Intl.DateTimeFormat(locale, { month: 'long', ...(compact ? {} : { year: 'numeric' }) }).format(new Date(year, month - 1, 1)))
	const long = new Intl.DateTimeFormat(locale, { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' })
	const when = (day: string) => long.format(new Date(Number(day.slice(0, 4)), Number(day.slice(5, 7)) - 1, dayNum(day)))
	// il nome più corto che resta leggibile sotto un cerchio: due allenamenti nello stesso giorno -> il primo e «+1»
	const caption = (list: string[]) => (list.length > 1 ? `${list[0]} +${list.length - 1}` : list[0] ?? '')
</script>

<div class="mg" class:compact>
	{#if compact && ontitle}<button class="title" onclick={ontitle}>{title}</button>{:else if compact}<div class="title">{title}</div>{/if}
	<div class="wd" aria-hidden="true">{#each weekdays as d}<span>{d}</span>{/each}</div>
	{#each rows as row}
		<div class="row7">
			{#each row as c (c.day)}
				{#if !c.inMonth}
					<span class="cell empty" aria-hidden="true"></span>
				{:else if names.has(c.day)}
					{@const list = names.get(c.day)!}
					<button class="cell on" class:today={c.day === today} onclick={() => onpick?.(c.day)}
						aria-label="{when(c.day)}: {list.length > 1 ? tn(list.length, '1 allenamento', '{0} allenamenti') + ', ' : ''}{list.join(', ')}">
						<span class="disc num">{dayNum(c.day)}</span>
						{#if !compact}<span class="nm tiny ellipsis">{caption(list)}</span>{/if}
					</button>
				{:else if onadd && !compact && c.day <= today}
					<button class="cell add" class:today={c.day === today} onclick={() => onadd(c.day)} aria-label="{when(c.day)}: {t('Aggiungi un allenamento')}"><span class="disc num">{dayNum(c.day)}</span></button>
				{:else}
					<span class="cell" class:today={c.day === today} aria-label={when(c.day)}><span class="disc num">{dayNum(c.day)}</span></span>
				{/if}
			{/each}
		</div>
	{/each}
</div>

<style>
	.mg { display: flex; flex-direction: column; gap: var(--s-xs); }
	.title { font-weight: 700; font-size: var(--fs-subhead); text-align: left; background: none; border: 0; padding: 0; color: var(--text); }
	.title::first-letter { text-transform: uppercase; }
	button.title { min-height: 32px; }
	.wd, .row7 { display: grid; grid-template-columns: repeat(7, minmax(0, 1fr)); gap: 2px; }
	.wd { font-size: var(--fs-micro); color: var(--text-3); text-align: center; }
	.cell { display: flex; flex-direction: column; align-items: center; gap: 2px; min-width: 0; padding: 2px 0; background: none; border: 0; color: var(--text-2); }
	.disc { width: 32px; height: 32px; border-radius: 50%; display: grid; place-items: center; font-size: var(--fs-footnote); font-weight: 600; }
	.cell.on { color: var(--on-accent); min-height: 44px; touch-action: manipulation; border-radius: var(--r-xs); transition: transform var(--dur-1) var(--ease-out); }
	.cell.on .disc { background: var(--accent); }
	.cell.on:active { transform: scale(0.94); }
	.cell.add { min-height: 44px; touch-action: manipulation; border-radius: var(--r-xs); cursor: pointer; }
	.cell.add:active { background: var(--card-strong); }
	.cell.add:focus-visible { outline: 2px solid var(--accent); outline-offset: 1px; }
	.cell.on:focus-visible { outline: 2px solid var(--accent); outline-offset: 1px; }
	.cell.today .disc { box-shadow: 0 0 0 2px var(--text-2); }
	.cell.on.today .disc { box-shadow: 0 0 0 2px var(--bg), 0 0 0 4px var(--accent); }
	.nm { max-width: 100%; color: var(--text-2); }
	/* mese piccolo della vista anno: cerchi più piccoli, nessun nome */
	.compact .disc { width: 100%; max-width: 22px; aspect-ratio: 1; height: auto; font-size: var(--fs-micro); }
	.compact .cell.on { min-height: 0; }
	.compact .cell { padding: 1px 0; }
	.compact .title { font-size: var(--fs-footnote); }
	.compact .cell:not(.on) .disc { color: var(--text-3); }
	@media (prefers-reduced-motion: reduce) { .cell.on { transition: none; } }
</style>
