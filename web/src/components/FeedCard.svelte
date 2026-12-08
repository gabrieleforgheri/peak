<script lang="ts">
	import { duration, relDay, timeOnly, V } from '../lib/fmt.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { go } from '../lib/router.svelte.ts'
	import { photoSrc, setLike, type FeedItem } from '../lib/social.svelte.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import Icon from './Icon.svelte'

	/** Un allenamento di un amico, come nel feed: chi, quando, i numeri, i primi esercizi, le foto; sotto mi piace e commenti. */
	let { item, names, oncomment }: { item: FeedItem; names: Map<string, string>; oncomment: () => void } = $props()
	const who = $derived(item.owner.name || item.owner.username)
	const ms = $derived(Date.parse(item.endedAt))
	const open = () => go(`amici/${item.owner.id}/allenamenti/${item.uuid}`)
	async function like() { if (!(await setLike(item, !item.likes.me))) toast(t('Non è andata: riprova.')) }
</script>

<article class="card feed">
	<button class="who" onclick={() => go(`amici/${item.owner.id}`)}>
		<span class="avatar" aria-hidden="true">{who.slice(0, 1).toUpperCase()}</span>
		<span class="grow"><b class="ellipsis" style="display:block">{who}</b><span class="small muted">{relDay(ms)} · {timeOnly(ms)}</span></span>
	</button>
	<button class="body" onclick={open}>
		<b class="title">{item.name}</b>
		{#if item.note}<span class="note small">{item.note}</span>{/if}
		<span class="nums">
			<span><span class="tiny muted">{t('Durata')}</span><b class="num">{item.seconds ? duration(item.seconds) : '–'}</b></span>
			<span><span class="tiny muted">{t('Volume')}</span><b class="num">{item.volume ? V(item.volume) : '–'}</b></span>
			<span><span class="tiny muted">{t('Serie')}</span><b class="num">{item.sets}</b></span>
		</span>
		{#if item.exercises.length}
			<span class="exs small">
				{#each item.exercises as e}<span class="ellipsis">{names.get(e.catalog) ?? e.name}</span>{/each}
				{#if item.more}<span class="muted">{t('e altri {0}', item.more)}</span>{/if}
			</span>
		{/if}
		{#if item.photos.length}
			<span class="photos" class:one={item.photos.length === 1}>
				{#each item.photos.slice(0, 3) as sha}<img src={photoSrc(item.owner.id, item.uuid, sha)} alt={t('Foto dell\'allenamento')} loading="lazy" />{/each}
			</span>
		{/if}
	</button>
	<div class="acts">
		<button class="act" class:on={item.likes.me} onclick={like} aria-pressed={item.likes.me} aria-label={t('Mi piace')}>
			<Icon name="heart" size={22} /><span class="num">{item.likes.n}</span>
		</button>
		<button class="act" onclick={oncomment} aria-label={tn(item.commentCount, '1 commento', '{0} commenti')}>
			<Icon name="chat" size={22} /><span class="num">{item.commentCount}</span>
		</button>
	</div>
</article>

<style>
	.feed { display: flex; flex-direction: column; gap: var(--s-s); padding: var(--s-m); }
	button.who, button.body, .act { background: none; border: 0; color: inherit; text-align: left; padding: 0; }
	.who { display: flex; align-items: center; gap: var(--s-m); min-height: 44px; }
	.avatar { flex: none; width: 40px; height: 40px; border-radius: 50%; display: grid; place-items: center; font-weight: 800; color: var(--accent); background: rgba(var(--accent-rgb), .16); }
	.body { display: flex; flex-direction: column; gap: var(--s-s); width: 100%; }
	.title { font-size: var(--fs-title); letter-spacing: -0.02em; line-height: 1.2; }
	.note { color: var(--text-2); white-space: pre-wrap; overflow-wrap: anywhere; }
	.nums { display: flex; gap: var(--s-xl); }
	.nums > span { display: flex; flex-direction: column; }
	.exs { display: flex; flex-direction: column; gap: 2px; color: var(--text-2); }
	.photos { display: grid; grid-template-columns: repeat(3, 1fr); gap: var(--s-xs); }
	.photos.one { grid-template-columns: 1fr; }
	.photos img { width: 100%; aspect-ratio: 1; object-fit: cover; border-radius: var(--r-xs); background: var(--card-strong); display: block; }
	.photos.one img { aspect-ratio: 4 / 3; }
	.acts { display: flex; gap: var(--s-s); border-top: 1px solid var(--stroke); padding-top: var(--s-xs); }
	.act { display: inline-flex; align-items: center; gap: var(--s-s); min-height: 44px; min-width: 44px; padding: 0 var(--s-m); border-radius: var(--r-xs); color: var(--text-2); transition: transform var(--dur-1) var(--ease-out), color var(--dur-2) var(--ease-out); }
	.act:active { transform: scale(0.94); }
	.act.on { color: var(--accent); }
	.act.on :global(svg) { fill: currentColor; }
</style>
