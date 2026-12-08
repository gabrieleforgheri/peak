<script lang="ts">
	import { dateLong } from '../lib/fmt.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { photoUrl } from '../lib/photo.ts'
	import { removeEntryPhoto, setEntryPhoto, sharePhoto } from '../lib/progress.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import type { Meas } from '../lib/types.ts'
	import Icon from './Icon.svelte'
	import Sheet from './Sheet.svelte'

	const m = $derived(getModel())
	/** Le voci con una foto, dalla piu' recente. */
	const shots = $derived(m.measurements.filter((x) => x.photo).reverse())
	let openId = $state<string | null>(null)
	const open = $derived(shots.find((x) => x.uuid === openId) ?? null)
	let comparing = $state(false)
	let left = $state('')
	let right = $state('')
	let busy = $state(false)

	// il confronto parte dalla piu' vecchia e dalla piu' recente (o da quella che si stava guardando)
	function startCompare() {
		right = openId && shots.some((x) => x.uuid === openId) ? openId : shots[0]!.uuid
		left = shots.find((x) => x.uuid !== right)?.uuid ?? right
		const oldest = shots.at(-1)!.uuid
		if (oldest !== right) left = oldest
		openId = null
		comparing = true
	}
	const byId = (id: string): Meas | undefined => shots.find((x) => x.uuid === id)

	async function replace(e: Event) {
		const file = (e.target as HTMLInputElement).files?.[0]
		;(e.target as HTMLInputElement).value = ''
		if (!file || !open) return
		busy = true
		try { await setEntryPhoto(open.uuid, file) } catch { toast(t('Non è andata: riprova.')) }
		busy = false
	}
	async function add(e: Event) {
		const file = (e.target as HTMLInputElement).files?.[0]
		;(e.target as HTMLInputElement).value = ''
		if (!file) return
		busy = true
		try { await setEntryPhoto(null, file) } catch { toast(t('Non è andata: riprova.')) }
		busy = false
	}
	function del() {
		if (!open || !confirm(t('Eliminare la foto? Le misure di questo giorno restano.'))) return
		removeEntryPhoto(open.uuid)
		openId = null
	}
	async function share() {
		if (!open?.photo) return
		try { if ((await sharePhoto(open.photo, `Peak ${new Date(open.dateMs).toISOString().slice(0, 10)}`)) === 'downloaded') toast(t('Foto scaricata.')) } catch { toast(t('Non è andata: riprova.')) }
	}
</script>

{#snippet img(sha: string, alt: string)}
	{#await photoUrl(sha) then url}<img src={url} {alt} loading="lazy" />{/await}
{/snippet}

<div class="sec-title">{t('Foto')}</div>
<div class="card">
	{#if shots.length}
		<div class="row between" style="margin-bottom:var(--s-s)">
			<span class="small muted">{tn(shots.length, '1 foto', '{0} foto')}</span>
			<div class="row" style="gap:var(--s-s)">
				{#if shots.length >= 2}<button class="btn small" onclick={startCompare}>{t('Confronta')}</button>{/if}
				<label class="btn small" class:off={busy}><Icon name="camera" size={16} />{t('Aggiungi')}<input type="file" accept="image/*" hidden onchange={add} /></label>
			</div>
		</div>
		<ul class="grid">
			{#each shots as x (x.uuid)}
				<li>
					<button class="shot" onclick={() => (openId = x.uuid)} aria-label={t('Foto del {0}', dateLong(x.dateMs))}>
						{@render img(x.photo!, '')}
						<span class="cap tiny">{dateLong(x.dateMs)}</span>
					</button>
				</li>
			{/each}
		</ul>
	{:else}
		<div class="empty">
			<div class="mid">{t('Nessuna foto')}</div>
			<p>{t('Scatta una foto ogni tanto: qui vedrai come cambi. Restano sul tuo dispositivo e non le vede nessuno.')}</p>
			<label class="btn primary" class:off={busy} style="margin-top:var(--s-m)"><Icon name="camera" size={18} />{t('Aggiungi foto')}<input type="file" accept="image/*" hidden onchange={add} /></label>
		</div>
	{/if}
</div>

{#if open}
	<Sheet title={dateLong(open.dateMs)} onclose={() => (openId = null)}>
		<div class="stack">
			<div class="big-img">{@render img(open.photo!, t('Foto del {0}', dateLong(open.dateMs)))}</div>
			<div class="grid2">
				<button class="btn" onclick={share}><Icon name="share" size={18} />{t('Condividi')}</button>
				<label class="btn" class:off={busy}><Icon name="camera" size={18} />{t('Sostituisci')}<input type="file" accept="image/*" hidden onchange={replace} /></label>
			</div>
			{#if shots.length >= 2}<button class="btn block" onclick={startCompare}>{t('Confronta con un\'altra')}</button>{/if}
			<button class="btn danger block" onclick={del}><Icon name="trash" size={18} />{t('Elimina foto')}</button>
		</div>
	</Sheet>
{/if}

{#if comparing}
	<Sheet title={t('Confronto')} onclose={() => (comparing = false)}>
		<div class="grid2">
			{#each [{ id: 'l', bind: 'left' }, { id: 'r', bind: 'right' }] as side (side.id)}
				{@const sel = side.id === 'l' ? left : right}
				<div class="stack" style="gap:var(--s-s)">
					<select class="select" aria-label={side.id === 'l' ? t('Foto di sinistra') : t('Foto di destra')} value={sel} onchange={(e) => { if (side.id === 'l') left = e.currentTarget.value; else right = e.currentTarget.value }}>
						{#each shots as x (x.uuid)}<option value={x.uuid}>{dateLong(x.dateMs)}</option>{/each}
					</select>
					<div class="big-img">{#if byId(sel)}{@render img(byId(sel)!.photo!, t('Foto del {0}', dateLong(byId(sel)!.dateMs)))}{/if}</div>
				</div>
			{/each}
		</div>
	</Sheet>
{/if}

<style>
	.grid { list-style: none; margin: 0; padding: 0; display: grid; grid-template-columns: repeat(3, 1fr); gap: var(--s-s); }
	.grid2 { display: grid; grid-template-columns: 1fr 1fr; gap: var(--s-s); }
	.shot { position: relative; display: block; width: 100%; aspect-ratio: 3 / 4; padding: 0; border: 1px solid var(--stroke); border-radius: var(--r-s); overflow: hidden; background: var(--card); }
	.shot img, .big-img img { width: 100%; height: 100%; object-fit: cover; display: block; }
	.cap { position: absolute; inset: auto 0 0 0; padding: var(--s-xs); text-align: center; color: var(--text); background: color-mix(in srgb, var(--bg, black) 70%, transparent); }
	.big-img { aspect-ratio: 3 / 4; border-radius: var(--r-s); overflow: hidden; background: var(--card); border: 1px solid var(--stroke); }
	.off { opacity: 0.5; pointer-events: none; }
	label.btn { cursor: pointer; }
	.shot:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }
</style>
