<script lang="ts">
	import { coachWeek } from '@common/coach.ts'
	import { t } from '../lib/i18n.ts'
	import { go } from '../lib/router.svelte.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import Icon from './Icon.svelte'

	/** L'ingresso all'allenatore automatico (10.1): senza allenatore invita a crearne un programma, con l'allenatore apre la sua pagina. */
	const coach = $derived(getModel().settings.coach)
	const week = $derived(Math.max(0, coachWeek(coach) ?? 0) + 1)
</script>

<button class="card coach" onclick={() => go(coach ? 'allenamento/allenatore' : 'allenamento/allenatore/domande')}>
	<span class="ci"><Icon name="rocket" size={22} /></span>
	<span class="grow">
		{#if coach}
			<b>{t('Il tuo allenatore')}</b>
			<span class="small muted block">{t('Settimana {0}, report e cambio degli esercizi', week)}</span>
		{:else}
			<b>{t('Un programma su misura')}</b>
			<span class="small muted block">{t('Poche domande, e Peak costruisce giorni, esercizi e serie per te.')}</span>
		{/if}
	</span>
	<Icon name="right" size={20} />
</button>

<style>
	.coach { display: flex; align-items: center; gap: var(--s-m); width: 100%; text-align: left; color: inherit; }
	.ci { width: 44px; height: 44px; border-radius: var(--r-xs); display: grid; place-items: center; background: var(--accent); color: var(--on-accent); flex: none; }
	.block { display: block; }
</style>
