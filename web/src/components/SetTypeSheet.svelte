<script lang="ts">
	import type { RowType } from '@common/docs.ts'
	import { t } from '../lib/i18n.ts'
	import Icon from './Icon.svelte'
	import SideSegment from './SideSegment.svelte'
	import Sheet from './Sheet.svelte'

	/** Il foglio che si apre toccando il numero della serie: tipo, dettagli, un arto, e il modo sempre raggiungibile per toglierla. */
	let { title, type, group, arm = null, onpick, onarm, ondetails, onremove, onclose }: {
		title: string; type: RowType; group?: string | null; arm?: boolean | null
		onpick: (t: RowType) => void; onarm?: (v: boolean) => void; ondetails?: () => void; onremove: () => void; onclose: () => void
	} = $props()

	const TYPES: { id: RowType; mark: string; name: string; text: string }[] = [
		{ id: 'warmup', mark: t('R'), name: t('Riscaldamento'), text: t('Prepara i muscoli: non conta nel volume né nei massimali.') },
		{ id: 'normal', mark: '#', name: t('Normale'), text: t('Una serie di lavoro.') },
		{ id: 'failure', mark: t('C'), name: t('Cedimento'), text: t('Fino a non farcela più.') },
		{ id: 'drop', mark: 'D', name: t('Drop set'), text: t('Subito dopo la serie, con meno peso: senza recupero in mezzo.') },
	]
</script>

<Sheet {title} {onclose}>
	<div class="stack">
		<div class="card list">
			{#each TYPES as o (o.id)}
				<button class="item" onclick={() => { onpick(o.id); onclose() }} aria-pressed={type === o.id}>
					<span class="mark {o.id}">{o.mark}</span>
					<div class="grow"><div style="font-weight:600">{o.name}</div><div class="small muted">{o.text}</div></div>
					{#if type === o.id}<Icon name="check" size={20} />{/if}
				</button>
			{/each}
		</div>
		{#if arm !== null && onarm}<div class="row between"><span>{t('Fatta con')}</span><SideSegment value={arm} {group} onchange={(v) => onarm(v)} /></div>{/if}
		{#if ondetails}<button class="btn block" onclick={() => { onclose(); ondetails() }}><Icon name="edit" size={18} />{t('Dettagli della serie')}</button>{/if}
		<button class="btn danger block" onclick={() => { onremove(); onclose() }}><Icon name="trash" size={18} />{t('Rimuovi serie')}</button>
	</div>
</Sheet>

<style>
	.mark { width: 36px; height: 36px; border-radius: var(--r-xs); display: grid; place-items: center; flex: none; font-weight: 800; background: var(--card-strong); }
	.mark.warmup { color: var(--set-warmup); }
	.mark.failure { color: var(--set-failure); }
	.mark.drop { color: var(--set-drop); }
</style>
