<script lang="ts">
	import { onMount } from 'svelte'
	import { t } from '../lib/i18n.ts'
	import { getDetail, type Comment, type FeedItem } from '../lib/social.svelte.ts'
	import Comments from './Comments.svelte'
	import Sheet from './Sheet.svelte'

	/** I commenti di una voce del feed: si leggono all'apertura (il feed porta solo il conto) e il conto della voce segue. */
	let { item, onclose }: { item: FeedItem; onclose: () => void } = $props()
	let comments = $state<Comment[] | null>(null)
	let failed = $state(false)
	onMount(async () => {
		const d = await getDetail(item.owner.id, item.uuid)
		if (d) comments = d.comments
		else failed = true
	})
</script>

<Sheet title={t('Commenti')} {onclose}>
	{#if comments}
		<Comments owner={item.owner.id} uuid={item.uuid} bind:comments onchange={(n) => (item.commentCount = n)} />
	{:else if failed}
		<div class="empty">{t('Non riesco a caricare i commenti.')}</div>
	{:else}
		<div class="empty">…</div>
	{/if}
</Sheet>
