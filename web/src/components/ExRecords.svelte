<script lang="ts">
	import { bestKind, personalRecords, repsTable, type ExSet, type ManualMax } from '@common/exercise-stats.ts'
	import { METRIC_NAME, recordText } from '../lib/exstats.ts'
	import { dateLong, fmtFor } from '../lib/fmt.ts'
	import { t } from '../lib/i18n.ts'
	import { go } from '../lib/router.svelte.ts'
	import type { Ex } from '../lib/types.ts'
	import Icon from './Icon.svelte'

	/** Record personali (2.2) e peso migliore per ripetizioni (2.3) di una linea: ogni riga apre l'allenamento da cui viene. */
	let { ex, sets, manual }: { ex: Ex; sets: ExSet[]; manual: ManualMax[] } = $props()
	// i pesi di questo macchinario seguono la sua unita' (kg o lb), se ne ha una
	const { W } = fmtFor(() => ex)

	const records = $derived(personalRecords(sets, ex.measure, manual))
	const table = $derived(repsTable(sets, ex.measure))
	const SHOWN = 15
	let all = $state(false)
	const rows = $derived(all ? table : table.filter((r) => r.reps <= SHOWN))
	const hidden = $derived(table.length - table.filter((r) => r.reps <= SHOWN).length)
	const open = (workout: string | null) => { if (workout) go(`allenamento/${workout}/dettaglio`) }
	const name = (kind: string) => METRIC_NAME[(kind === 'best' ? bestKind(ex.measure) : kind) as keyof typeof METRIC_NAME]
</script>

<div class="sec-title">{t('Record personali')}</div>
{#if records.length}
	<div class="card list">
		{#each records as r (r.kind)}
			{@const txt = recordText(r, ex)}
			<button class="item" disabled={!r.workout} onclick={() => open(r.workout)} aria-label={r.workout ? t('{0}: {1}. Apri l\'allenamento.', name(r.kind), txt.main) : undefined}>
				<div class="grow">
					<div class="small muted">{name(r.kind)}</div>
					<div class="num" style="font-weight:700">{txt.main}</div>
					{#if txt.sub}<div class="small muted num">{txt.sub}</div>{/if}
				</div>
				<div class="small muted">{dateLong(r.date)}{#if !r.workout}<br />{t('Registrato')}{/if}</div>
				{#if r.workout}<Icon name="right" size={18} />{/if}
			</button>
		{/each}
	</div>
{:else}
	<div class="card muted small">{t('I record compaiono con la prima serie vera: il riscaldamento e le serie escluse non contano.')}</div>
{/if}

{#if table.length}
	<div class="sec-title">{t('Peso migliore per ripetizioni')}</div>
	<div class="card list">
		{#each rows as r (r.reps)}
			<button class="item" onclick={() => open(r.workout)} aria-label={t('{0} rip: {1}. Apri l\'allenamento.', r.reps, W(r.weight))}>
				<b class="num" style="width:var(--s-xxl)">{r.reps}</b>
				<div class="grow num" style="font-weight:700">{W(r.weight)}</div>
				<div class="small muted">{dateLong(r.date)}</div>
				<Icon name="right" size={18} />
			</button>
		{/each}
		{#if hidden > 0 && !all}
			<button class="item" onclick={() => (all = true)}><span class="grow link">{t('Mostra anche le altre {0}', hidden)}</span></button>
		{/if}
	</div>
	<p class="small faint" style="margin:var(--s-s) var(--s-xs) 0">{t('Il peso più alto sollevato per esattamente quel numero di ripetizioni.')}</p>
{/if}
