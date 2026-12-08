<script lang="ts">
	import { relDay, timeOnly } from '../lib/fmt.ts'
	import { t } from '../lib/i18n.ts'
	import { addComment, deleteComment, type Comment } from '../lib/social.svelte.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import Icon from './Icon.svelte'

	/** I commenti di un allenamento (dal più vecchio) e la riga per scriverne uno. `onchange` dice quanti sono dopo ogni aggiunta o cancellazione. */
	let { owner, uuid, comments = $bindable(), onchange }: { owner: number; uuid: string; comments: Comment[]; onchange?: (n: number) => void } = $props()
	let text = $state('')
	let busy = $state(false)

	async function send() {
		const body = text.trim()
		if (!body || busy) return
		busy = true
		const r = await addComment(owner, uuid, body)
		busy = false
		if ('error' in r) return void toast(r.error === 'limite' ? t('Troppi commenti: riprova fra poco.') : r.error === 'rete' ? t('Serve la connessione.') : t('Non è andata: riprova.'))
		text = ''
		comments = [...comments, r.comment]
		onchange?.(comments.length)
	}
	async function remove(c: Comment) {
		if (!confirm(t('Eliminare questo commento?'))) return
		if (!(await deleteComment(owner, uuid, c.id))) return void toast(t('Non è andata: riprova.'))
		comments = comments.filter((x) => x.id !== c.id)
		onchange?.(comments.length)
	}
</script>

<div class="stack">
	{#if !comments.length}<p class="muted small" style="text-align:center">{t('Ancora nessun commento.')}</p>{/if}
	{#each comments as c (c.id)}
		<div class="c">
			<div class="grow">
				<div class="row" style="gap:var(--s-s)"><b class="ellipsis">{c.user.name || c.user.username}</b><span class="tiny muted">{relDay(c.date)} · {timeOnly(c.date)}</span></div>
				<div class="txt">{c.text}</div>
			</div>
			{#if c.canDelete}<button class="icon-btn" onclick={() => remove(c)} aria-label={t('Elimina il commento')}><Icon name="trash" size={18} /></button>{/if}
		</div>
	{/each}
	<form class="write" onsubmit={(e) => { e.preventDefault(); void send() }}>
		<textarea class="textarea" rows="1" maxlength="500" bind:value={text} placeholder={t('Scrivi un commento')} aria-label={t('Scrivi un commento')}></textarea>
		<button class="btn primary" type="submit" disabled={!text.trim() || busy}>{t('Invia')}</button>
	</form>
</div>

<style>
	.c { display: flex; align-items: flex-start; gap: var(--s-s); }
	.txt { white-space: pre-wrap; overflow-wrap: anywhere; }
	.write { display: flex; gap: var(--s-s); align-items: flex-end; }
	.write .textarea { min-height: 48px; resize: none; }
</style>
