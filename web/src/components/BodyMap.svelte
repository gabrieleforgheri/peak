<script lang="ts">
	import { ANATOMY } from '@common/anatomy.ts'
	import { muscleIntensity } from '@common/statistics.ts'
	import { t } from '../lib/i18n.ts'

	/**
	 * La figura di fronte e di schiena con i muscoli più scuri (più colorati) dove si è lavorato di più: `sets` sono le serie per muscolo
	 * (`muscleIntensity` le porta a 0...1). Nessun accesso allo store; `label` è l'alternativa testuale (la legge chi non vede la figura).
	 */
	let { sets, label = '' }: { sets: Record<string, number>; label?: string } = $props()
	const VIEWS = ['front', 'back'] as const
</script>

<div class="bm" role="img" aria-label={label}>
	{#each VIEWS as view}
		<figure>
			<svg viewBox="0 0 724 1448" aria-hidden="true">
				{#each ANATOMY[view] as piece}
					{#if piece.muscle}
						{@const n = sets[piece.muscle] ?? 0}
						{#each piece.paths as d}
							<path {d} fill={n > 0 ? 'var(--accent)' : 'var(--stroke-strong)'} fill-opacity={n > 0 ? muscleIntensity(n) : 1} stroke="var(--bg)" stroke-width="1.6" vector-effect="non-scaling-stroke" />
						{/each}
					{:else}
						{#each piece.paths as d}<path {d} fill="var(--card-strong)" />{/each}
					{/if}
				{/each}
			</svg>
			<figcaption class="tiny faint">{view === 'front' ? t('Fronte') : t('Retro')}</figcaption>
		</figure>
	{/each}
</div>

<style>
	.bm { display: flex; justify-content: center; gap: var(--s-l); }
	figure { margin: 0; flex: 1 1 0; max-width: 150px; text-align: center; }
	svg { display: block; width: 100%; height: auto; }
	figcaption { margin-top: var(--s-xs); }
</style>
