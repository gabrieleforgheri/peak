<script lang="ts">
	import type { NoteLevel } from '../lib/live.ts'
	import { t } from '../lib/i18n.ts'
	import Sheet from './Sheet.svelte'

	/** Le note di un esercizio, a tre livelli: fissata al macchinario (compare sempre), alla scheda, o solo di oggi. */
	let { name, level, texts, hasTemplate, onsave, onclose }: {
		name: string; level: NoteLevel; texts: Record<NoteLevel, string>; hasTemplate: boolean
		onsave: (level: NoteLevel, text: string) => void; onclose: () => void
	} = $props()

	let tab = $state<NoteLevel>('today')
	let draft = $state<Record<NoteLevel, string>>({ exercise: '', template: '', today: '' })
	tab = level === 'template' && !hasTemplate ? 'today' : level
	draft = { ...texts }

	const TABS: { id: NoteLevel; name: string; hint: string }[] = [
		{ id: 'exercise', name: t('Macchinario'), hint: t('Resta sul macchinario e compare ogni volta (altezza del sedile, presa).') },
		{ id: 'template', name: t('Scheda'), hint: t('Resta nel giorno della scheda da cui parte l\'allenamento.') },
		{ id: 'today', name: t('Oggi'), hint: t('Vale solo per questo allenamento.') },
	]
	const shown = $derived(TABS.filter((x) => x.id !== 'template' || hasTemplate))

	function save() {
		for (const x of shown) if (draft[x.id].trim() !== texts[x.id].trim()) onsave(x.id, draft[x.id])
		onclose()
	}
</script>

<Sheet title={name} {onclose}>
	{#snippet action()}<button class="btn primary small" onclick={save}>{t('Salva')}</button>{/snippet}
	<div class="stack">
		<div class="seg" role="tablist">
			{#each shown as x (x.id)}<button role="tab" aria-selected={tab === x.id} class:on={tab === x.id} onclick={() => (tab = x.id)}>{x.name}{#if draft[x.id].trim()} ·{/if}</button>{/each}
		</div>
		<p class="small muted">{shown.find((x) => x.id === tab)?.hint}</p>
		<textarea class="textarea" bind:value={draft[tab]} maxlength={tab === 'exercise' ? 2000 : 500} placeholder={t('Scrivi una nota')} aria-label={t('Nota')}></textarea>
	</div>
</Sheet>
