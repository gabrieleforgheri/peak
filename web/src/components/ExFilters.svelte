<script lang="ts">
	import { EQUIPMENT } from '@common/docs.ts'
	import { MUSCLES, MUSCLE_INFO } from '@common/muscle-info.ts'
	import { EQUIPMENT_NAMES, isFiltering, noFilter, type ExFilter } from '../lib/filters.ts'
	import { t } from '../lib/i18n.ts'

	/** Attrezzo e muscolo, accanto alla ricerca: due menu affiancati e, se c'è un filtro, il modo di toglierli. */
	let { filter = $bindable() }: { filter: ExFilter } = $props()
</script>

<div class="fx">
	<select class="select" bind:value={filter.equipment} aria-label={t('Attrezzo')}>
		<option value="">{t('Ogni attrezzo')}</option>
		{#each EQUIPMENT as e}<option value={e}>{EQUIPMENT_NAMES[e]}</option>{/each}
	</select>
	<select class="select" bind:value={filter.muscle} aria-label={t('Muscolo')}>
		<option value="">{t('Ogni muscolo')}</option>
		{#each MUSCLES as m}<option value={m}>{t(MUSCLE_INFO[m].it)}</option>{/each}
	</select>
</div>
{#if isFiltering(filter)}<div class="row between" style="margin-top:calc(var(--s-xs) * -1)"><span class="small muted">{t('Filtri attivi')}</span><button class="link small" onclick={() => (filter = noFilter())}>{t('Azzera i filtri')}</button></div>{/if}

<style>
	.fx { display: grid; grid-template-columns: 1fr 1fr; gap: var(--s-s); }
	.fx .select { min-width: 0; min-height: 40px; padding: var(--s-s) var(--s-m); font-size: var(--fs-subhead); }
</style>
