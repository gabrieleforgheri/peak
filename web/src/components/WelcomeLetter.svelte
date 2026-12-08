<script lang="ts">
	import { onMount } from 'svelte'
	import { setSetting } from '../lib/actions.ts'
	import { t } from '../lib/i18n.ts'
	import { getAuthor, requestFriend, type FriendState, type Person } from '../lib/social.svelte.ts'
	import Icon from './Icon.svelte'

	/**
	 * La lettera di benvenuto dell'autore di Peak in Amici (HEVY 11.7): si chiude con la X (vale su ogni dispositivo, `welcomeLetterClosed`)
	 * e ha il pulsante per aggiungerlo come amico. L'autore è il primo admin che esiste (`/api/author`); se non c'è, niente pulsante.
	 * Il testo è una bozza da riscrivere.
	 */
	let author = $state<(Person & { status: FriendState }) | null>(null)
	let busy = $state(false)
	onMount(() => { void getAuthor().then((a) => (author = a)) })

	async function add() {
		if (!author || busy) return
		busy = true
		const status = await requestFriend(author.id)
		busy = false
		if (status) author = { ...author, status }
	}
</script>

<article class="card letter">
	<div class="row between">
		<b class="ttl">{t('Benvenuto su Peak')}</b>
		<button class="icon-btn" onclick={() => setSetting('welcomeLetterClosed', true)} aria-label={t('Chiudi la lettera')}><Icon name="x" size={20} /></button>
	</div>
	<p>{t('Ciao, sono chi ha fatto Peak. L\'ho costruita per allenarmi meglio io, e adesso è anche tua: segna le serie, guarda i progressi, invita chi si allena con te.')}</p>
	<p>{t('Se qualcosa non va o ti manca, scrivimelo: leggo tutto.')}</p>
	{#if author && author.status !== 'friends'}
		<button class="btn primary block" onclick={add} disabled={busy || author.status === 'sent'}>
			<Icon name="plus" size={20} />{author.status === 'sent' ? t('Richiesta inviata') : t('Aggiungi {0} agli amici', author.name || '@' + author.username)}
		</button>
	{/if}
</article>

<style>
	.letter { display: flex; flex-direction: column; gap: var(--s-s); padding: var(--s-l); margin-bottom: var(--s-m); }
	.ttl { font-size: var(--fs-headline); }
	p { color: var(--text-2); line-height: 1.45; }
</style>
