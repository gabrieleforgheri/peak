<script lang="ts">
	import { SHARE_BACKGROUNDS, renderCard, shareCard, type ShareBackground, type ShareCard } from '../lib/share-image.ts'
	import { t } from '../lib/i18n.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import Icon from './Icon.svelte'
	import Sheet from './Sheet.svelte'

	/**
	 * «Condividi come immagine»: l'anteprima della scheda, la scelta dello sfondo (chiaro, scuro, trasparente) e il pulsante che apre il foglio di
	 * condivisione di sistema o, dove non c'è, scarica il PNG. Nulla viene caricato. `filename` è senza estensione.
	 */
	let { card, filename, onclose }: { card: ShareCard; filename: string; onclose: () => void } = $props()

	let bg = $state<ShareBackground>('dark')
	let busy = $state(false)
	let box = $state<HTMLElement>()
	const NAMES = { get light() { return t('Chiaro') }, get dark() { return t('Scuro') }, get transparent() { return t('Trasparente') } }

	// l'anteprima è la stessa tela dell'immagine, a metà risoluzione
	$effect(() => {
		if (!box) return
		const c = renderCard(card, bg, 0.5)
		c.setAttribute('role', 'img')
		c.setAttribute('aria-label', `${card.title}${card.subtitle ? `, ${card.subtitle}` : ''}`)
		box.replaceChildren(c)
	})

	async function go() {
		busy = true
		try {
			const r = await shareCard(card, bg, filename)
			if (r === 'saved') toast(t('Immagine salvata'), 2600, 'download')
			if (r !== 'cancelled') onclose()
		} catch {
			toast(t('Non riesco a creare l\'immagine'))
		} finally { busy = false }
	}
</script>

<Sheet title={t('Condividi come immagine')} {onclose}>
	<div class="stack">
		<div class="seg" role="group" aria-label={t('Sfondo')}>
			{#each SHARE_BACKGROUNDS as b (b)}
				<button class:on={bg === b} aria-pressed={bg === b} onclick={() => (bg = b)}>{NAMES[b]}</button>
			{/each}
		</div>
		<div class="prev" class:checker={bg === 'transparent'} bind:this={box}></div>
		<button class="btn primary block" onclick={go} disabled={busy}><Icon name="share" size={20} />{t('Condividi')}</button>
	</div>
</Sheet>

<style>
	.prev { border-radius: var(--r-s); overflow: hidden; border: 1px solid var(--stroke); max-width: 320px; margin: 0 auto; width: 100%; line-height: 0; background: var(--card); }
	.prev :global(canvas) { width: 100%; height: auto; display: block; }
	/* lo sfondo trasparente si vede su una scacchiera */
	.checker { background: repeating-conic-gradient(var(--card-strong) 0% 25%, var(--card) 0% 50%) 0 0 / 20px 20px; }
</style>
