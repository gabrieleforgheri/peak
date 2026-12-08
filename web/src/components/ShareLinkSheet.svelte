<script lang="ts">
	import { onMount } from 'svelte'
	import { dateTime } from '../lib/fmt.ts'
	import { t } from '../lib/i18n.ts'
	import { createShare, listShares, revokeShare, type Share } from '../lib/social.svelte.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import Icon from './Icon.svelte'
	import Sheet from './Sheet.svelte'

	/**
	 * I link di una scheda o di un giorno: chi li apre vede il piano (senza pesi né note) e lo può aggiungere alle sue schede.
	 * Il link in chiaro si vede una volta sola, appena creato; dopo resta solo la data, e si può revocare.
	 */
	let { kind, uuid, title, onclose }: { kind: Share['kind']; uuid: string; title: string; onclose: () => void } = $props()
	let mine = $state<Share[] | null>(null)
	let fresh = $state('')
	let busy = $state(false)
	const load = () => listShares().then((r) => (mine = (r ?? []).filter((s) => s.kind === kind && s.uuid === uuid)))
	onMount(() => { void load() })

	async function create() {
		busy = true
		const r = await createShare(kind, uuid)
		busy = false
		if (!r.ok) return void toast(r.status === 409 ? t('Hai troppi link: revocane qualcuno.') : r.status === 429 ? t('Troppi link in poco tempo: riprova fra un po\'.') : r.status === 0 ? t('Serve la connessione.') : t('Non è andata: riprova.'))
		fresh = r.data.url
		void load()
	}
	async function revoke(s: Share) {
		if (!confirm(t('Revocare questo link? Chi lo ha non potrà più aprirlo.'))) return
		if (!(await revokeShare(s.id))) return void toast(t('Non è andata: riprova.'))
		toast(t('Link revocato.'))
		void load()
	}
	async function copy(text: string) { try { await navigator.clipboard.writeText(text); toast(t('Link copiato.')) } catch { toast(text) } }
	async function share(link: string) {
		try { await navigator.share({ title: 'Peak', text: title, url: link }) } catch (e) { if ((e as Error).name !== 'AbortError') void copy(link) }
	}
</script>

<Sheet title={t('Condividi con un link')} {onclose}>
	<div class="stack">
		<p class="muted small">{t('Chiunque abbia il link vede esercizi, serie e ripetizioni, mai i tuoi pesi o le tue note, e può aggiungerlo alle sue schede.')}</p>
		{#if fresh}
			<div class="card stack">
				<div class="small muted">{t('Il link nuovo. Si vede solo adesso: copialo o mandalo.')}</div>
				<input class="input" readonly value={fresh} aria-label={t('Link')} onfocus={(e) => e.currentTarget.select()} />
				{#if typeof navigator.share === 'function'}<button class="btn primary block" onclick={() => share(fresh)}><Icon name="share" size={20} />{t('Condividi')}</button>{/if}
				<button class="btn block" onclick={() => copy(fresh)}>{t('Copia il link')}</button>
			</div>
		{:else}
			<button class="btn primary block" onclick={create} disabled={busy}><Icon name="plus" size={20} />{t('Crea un link')}</button>
		{/if}

		{#if mine?.length}
			<div class="sec-title" style="margin:var(--s-s) 0 0">{t('Link attivi')}</div>
			<div class="card list">
				{#each mine as s (s.id)}
					<div class="item">
						<div class="grow"><b>{s.name || title}</b><div class="small muted">{t('Creato il {0}', dateTime(s.createdAt))}</div></div>
						<button class="btn small danger" onclick={() => revoke(s)}>{t('Revoca')}</button>
					</div>
				{/each}
			</div>
		{/if}
	</div>
</Sheet>
