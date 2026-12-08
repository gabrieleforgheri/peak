<script lang="ts">
	import { MAX_WORKOUT_PHOTOS } from '@common/docs.ts'
	import { photoUrl, preparePhoto } from '../lib/photo.ts'
	import { t } from '../lib/i18n.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import Icon from './Icon.svelte'

	/**
	 * Le foto di un allenamento (fino a 3), come quelle dei macchinari: si scattano o si scelgono dalla libreria, si ridimensionano e si
	 * tengono sul dispositivo finché la sincronizzazione non le carica. Senza `onchange` sono solo da guardare.
	 */
	let { photos, onchange }: { photos: string[]; onchange?: (next: string[]) => void } = $props()

	let urls = $state<Record<string, string>>({})
	$effect(() => {
		for (const sha of photos) if (!urls[sha]) photoUrl(sha).then((u) => (urls[sha] = u))
	})

	async function pick(e: Event) {
		const input = e.currentTarget as HTMLInputElement
		const file = input.files?.[0]
		input.value = ''
		if (!file || !onchange) return
		try {
			const sha = await preparePhoto(file)
			if (!photos.includes(sha)) onchange([...photos, sha].slice(0, MAX_WORKOUT_PHOTOS))
		} catch { toast(t('Non riesco a leggere la foto')) }
	}
</script>

{#if photos.length || onchange}
	<div class="photos">
		{#each photos as sha, i (sha)}
			<div class="ph">
				{#if urls[sha]}<img src={urls[sha]} alt={t('Foto {0}', i + 1)} />{/if}
				{#if onchange}<button class="x" onclick={() => onchange(photos.filter((p) => p !== sha))} aria-label={t('Togli la foto {0}', i + 1)}><Icon name="x" size={16} /></button>{/if}
			</div>
		{/each}
		{#if onchange && photos.length < MAX_WORKOUT_PHOTOS}
			<label class="add" aria-label={t('Scatta')}><Icon name="camera" size={22} /><span class="tiny">{t('Scatta')}</span><input type="file" accept="image/*" capture="environment" hidden onchange={pick} /></label>
			<label class="add" aria-label={t('Dalla libreria')}><Icon name="upload" size={22} /><span class="tiny">{t('Dalla libreria')}</span><input type="file" accept="image/*" hidden onchange={pick} /></label>
		{/if}
	</div>
{/if}

<style>
	.photos { display: flex; flex-wrap: wrap; gap: var(--s-s); }
	.ph, .add { position: relative; width: 96px; height: 96px; border-radius: var(--r-s); overflow: hidden; flex: none; background: var(--card-strong); }
	.ph img { width: 100%; height: 100%; object-fit: cover; display: block; }
	.x { position: absolute; top: 0; right: 0; width: 44px; height: 44px; display: grid; place-items: center; border: 0; background: none; color: var(--text); }
	.x :global(svg) { padding: var(--s-xs); border-radius: 50%; background: color-mix(in srgb, black 55%, transparent); box-sizing: content-box; }
	.add { display: flex; flex-direction: column; align-items: center; justify-content: center; gap: var(--s-xs); border: 1px dashed var(--stroke); background: var(--card); color: var(--text-2); cursor: pointer; text-align: center; }
</style>
