<script lang="ts">
	import type { TemplateItem } from '@common/docs.ts'
	import { ssColor } from '../lib/live.ts'
	import { t } from '../lib/i18n.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import Icon from './Icon.svelte'
	import Sheet from './Sheet.svelte'

	/** «Aggiungi a superset»: gli altri esercizi della lista con la barra di colore del loro gruppo; se ne segnano uno o più da fare insieme a questo. */
	let { exercise, items, onjoin, onleave, onclose }: {
		exercise: string; items: TemplateItem[]; onjoin: (exercises: string[]) => void; onleave: () => void; onclose: () => void
	} = $props()
	const m = getModel()
	const mine = $derived(items.find((i) => i.exercise === exercise))
	let picked = $state<string[]>([])
	const toggle = (id: string) => (picked = picked.includes(id) ? picked.filter((x) => x !== id) : [...picked, id])
</script>

<Sheet title={t('Superset')} {onclose}>
	{#snippet action()}<button class="btn primary small" disabled={!picked.length} onclick={() => { onjoin([exercise, ...picked]); onclose() }}>{t('Unisci')}</button>{/snippet}
	<div class="stack">
		<p class="small muted">{t('Due o più esercizi fatti a giri, uno dopo l\'altro, con il recupero alla fine del giro.')}</p>
		<div class="card list">
			{#each items.filter((i) => i.exercise !== exercise) as i (i.exercise)}
				{@const ex = m.exById.get(i.exercise)}
				{#if ex}
					<button class="item" onclick={() => toggle(i.exercise)} aria-pressed={picked.includes(i.exercise)}>
						<span class="bar" style:background={i.superset !== undefined ? ssColor(i.superset) : 'transparent'}></span>
						<div class="grow ellipsis" style="font-weight:600">{ex.name}{#if i.superset !== undefined} <span class="small muted">· {t('Superset')} {i.superset}</span>{/if}</div>
						<span class="chk" class:on={picked.includes(i.exercise)}>{#if picked.includes(i.exercise)}<Icon name="check" size={16} />{/if}</span>
					</button>
				{/if}
			{/each}
		</div>
		{#if mine?.superset !== undefined}<button class="btn danger block" onclick={() => { onleave(); onclose() }}>{t('Togli dal superset')}</button>{/if}
	</div>
</Sheet>

<style>
	.bar { width: 4px; height: 28px; border-radius: 2px; flex: none; }
	.chk { width: 26px; height: 26px; border-radius: 50%; border: 2px solid var(--stroke-strong); display: grid; place-items: center; flex: none; color: var(--on-accent); }
	.chk.on { background: var(--accent); border-color: var(--accent); }
</style>
