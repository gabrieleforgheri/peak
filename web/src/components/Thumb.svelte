<script lang="ts">
	import type { GlyphName, MuscleGroup } from '@common/docs.ts'
	import { animationUrl, hasAnimation, loadAnimations } from '../lib/animations.svelte.ts'
	import { photoUrl } from '../lib/photo.ts'
	import Glyph from './Glyph.svelte'

	/** `animated`: la GIF che si muove (sessione) invece della miniatura ferma degli elenchi. La tua foto vince sempre, poi l'animazione, poi il pittogramma. */
	let { ex, large = false, animated = false }: { ex: { photo: string; photoOffset: number; glyphName: GlyphName | null; muscleGroup: MuscleGroup; catalog?: string }; large?: boolean; animated?: boolean } = $props()
	loadAnimations()
	let src = $state('')
	let broken = $state(false)
	const anim = $derived(!ex.photo && !broken && ex.catalog && hasAnimation(ex.catalog) ? animationUrl(ex.catalog, animated ? 'gif' : 'jpg') : '')
	$effect(() => {
		const sha = ex.photo
		src = ''
		if (sha) photoUrl(sha).then((u) => { if (ex.photo === sha) src = u })
	})
	// lo spostamento sull'asse che sborda: la percentuale agisce solo dove c'è eccedenza
	const pos = $derived(`${50 - ex.photoOffset * 50}% ${50 - ex.photoOffset * 50}%`)
</script>

<div class="thumb" class:lg={large} style:background="color-mix(in srgb, var(--{ex.muscleGroup}) 20%, transparent)" style:color="var(--{ex.muscleGroup})">
	{#if ex.photo && src}
		<img {src} alt="" style:object-position={pos} />
	{:else if anim}
		<img src={anim} alt="" loading="lazy" onerror={() => (broken = true)} />
	{:else if ex.glyphName}
		<Glyph name={ex.glyphName} />
	{/if}
</div>
