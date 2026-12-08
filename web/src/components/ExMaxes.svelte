<script lang="ts">
	import { hasOneRm, oneRepMax, twoHandles } from '@common/domain.ts'
	import { dateLong, fmtFor } from '../lib/fmt.ts'
	import { deleteRecord } from '../lib/actions.ts'
	import { t, tn } from '../lib/i18n.ts'
	import type { Ex } from '../lib/types.ts'
	import Icon from './Icon.svelte'
	import MonthGroups from './MonthGroups.svelte'

	/** I massimali registrati (a mano e da allenamento), eliminabili, e la linea a un braccio a parte: come sono sempre stati. */
	let { ex }: { ex: Ex } = $props()
	// i pesi di questo macchinario seguono la sua unita' (kg o lb), se ne ha una
	const { W, setLine } = fmtFor(() => ex)
</script>

<div class="sec-title">{t('Storico dei massimali')}</div>
{#if ex.records.length}
	<MonthGroups items={ex.records} dateOf={(r) => r.date} count={(n) => tn(n, '1 massimale', '{0} massimali')}>
		{#snippet row(r)}
		<div class="item">
			<div class="grow"><div class="num" style="font-weight:700">{setLine(r.weight, r.reps)}</div><div class="small muted">{dateLong(r.date)} · {r.isAuto ? t('Da allenamento') : t('Registrato')}</div></div>
			{#if r.reps > 1 && hasOneRm(ex.measure)}<span class="small muted num">≈ {W(oneRepMax(r.weight, r.reps))}</span>{/if}
			<button class="icon-btn" style="width:var(--s-xxl);height:var(--s-xxl)" onclick={() => deleteRecord(r)} aria-label={t('Elimina')}><Icon name="trash" size={16} /></button>
		</div>
		{/snippet}
	</MonthGroups>
{:else}<div class="card muted">{t('Ancora nessun massimale.')}</div>{/if}

<!-- una linea a parte: il peso è quello del singolo manico, non si confronta con le serie a due braccia -->
{#if ex.armRecords.length}
	<div class="sec-title">{ex.muscleGroup === 'gambe' ? t('Massimale a una gamba') : t('Massimale a un braccio')}</div>
	<div class="card list">
		{#each ex.armRecords as r (r.uuid)}
			<div class="item">
				<div class="grow"><div class="num" style="font-weight:700">{setLine(r.weight, r.reps, true, ex.muscleGroup)}</div><div class="small muted">{dateLong(r.date)} · {r.isAuto ? t('Da allenamento') : t('Registrato')}</div></div>
				{#if r.reps > 1 && hasOneRm(ex.measure)}<span class="small muted num">≈ {W(oneRepMax(r.weight, r.reps))}</span>{/if}
				<button class="icon-btn" style="width:var(--s-xxl);height:var(--s-xxl)" onclick={() => deleteRecord(r)} aria-label={t('Elimina')}><Icon name="trash" size={16} /></button>
			</div>
		{/each}
	</div>
	<!-- una pila sola: il peso a un arto è circa la metà di quello a due; si confronta con il massimale a due -->
	{#if ex.armBest && ex.best && !twoHandles({ catalog: ex.catalog, name: ex.name, glyph: ex.glyphName ?? ex.glyph })}
		<p class="small muted num" style="margin:var(--s-s) var(--s-xs) 0">{ex.muscleGroup === 'gambe' ? t('Per gamba: {0} · a due {1}', W(ex.armBest.weight), W(ex.best.weight / 2)) : t('Per braccio: {0} · a due {1}', W(ex.armBest.weight), W(ex.best.weight / 2))}</p>
	{/if}
{/if}
