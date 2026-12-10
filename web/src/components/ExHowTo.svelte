<script lang="ts">
	import { MUSCLE_INFO } from '@common/muscle-info.ts'
	import { patchExercise } from '../lib/actions.ts'
	import { animationUrl, hasAnimation, loadAnimations } from '../lib/animations.svelte.ts'
	import { stepsFor } from '../lib/howto.ts'
	import { pick, t } from '../lib/i18n.ts'
	import type { Ex } from '../lib/types.ts'
	import MuscleFigure from './MuscleFigure.svelte'

	/** Come si fa (2.5): i passaggi numerati del catalogo, la figura con il muscolo principale e i secondari, le note fissate (modificabili). */
	let { ex }: { ex: Ex } = $props()

	loadAnimations()
	let broken = $state(false)
	const animated = $derived(!!ex.catalog && !broken && hasAnimation(ex.catalog))
	let steps = $state<string[]>([])
	$effect(() => {
		const id = ex.catalog
		steps = []
		if (!id) return
		let live = true
		void stepsFor(id).then((s) => { if (live) steps = s }, () => {})
		return () => { live = false }
	})

	const muscles = $derived(ex.figure.muscles)
	const nameOf = (m: (typeof muscles)[number]) => pick(MUSCLE_INFO[m])
	const primary = $derived(muscles[0])
	const secondary = $derived(muscles.slice(1))
	const figLabel = $derived(muscles.length ? `${t('Principale')}: ${nameOf(primary)}${secondary.length ? `. ${t('Secondari')}: ${secondary.map(nameOf).join(', ')}` : ''}` : '')

	let editing = $state(false)
	let draft = $state('')
	const edit = () => { draft = ex.notes; editing = true }
	function save() {
		const v = draft.trim()
		if (v !== ex.notes) patchExercise(ex.uuid, { notes: v })
		editing = false
	}
</script>

{#if animated && ex.catalog}
	<div class="blk">
		<div class="card anim">
			<img src={animationUrl(ex.catalog)} alt={ex.name} onerror={() => (broken = true)} />
			<span class="credit tiny">© Gym visual</span>
		</div>
	</div>
{/if}

{#if muscles.length}
	<div class="blk">
		<div class="card">
			<div class="sec-title" style="margin:0 0 var(--s-m)">{t('Muscoli')}</div>
			<div class="row" style="justify-content:center;gap:var(--s-l)">
				{#each [['front', t('Fronte')], ['back', t('Retro')]] as [view, label]}
					<div class="stack center fig" style="gap:var(--s-xs)">
						<MuscleFigure {muscles} view={view as 'front' | 'back'} zoom={false} split label={`${label}. ${figLabel}`} />
						<span class="tiny muted" style="font-weight:700">{label}</span>
					</div>
				{/each}
			</div>
			<div class="stack" style="gap:var(--s-s);margin-top:var(--s-m)">
				<div class="row legend"><span class="dot strong" style="background:var(--{MUSCLE_INFO[primary].group})"></span><span class="small"><b>{t('Principale')}</b> · {nameOf(primary)}</span></div>
				{#if secondary.length}
					<div class="row legend">{#each [...new Set(secondary.map((s) => MUSCLE_INFO[s].group))] as g (g)}<span class="dot weak" style="background:var(--{g})"></span>{/each}<span class="small"><b>{t('Secondari')}</b> · {secondary.map(nameOf).join(', ')}</span></div>
				{/if}
			</div>
		</div>
	</div>
{/if}

<div class="blk">
	{#if steps.length}
		<div class="card" class:lead={muscles.length > 0}>
			<div class="sec-title" style="margin:0 0 var(--s-m)">{t('Come si fa')}</div>
			<ol class="steps">
				{#each steps as s, i}
					<li><span class="n num" aria-hidden="true">{i + 1}</span><span>{s}</span></li>
				{/each}
			</ol>
		</div>
	{/if}

	<div class="card" class:lead={muscles.length > 0 && steps.length === 0}>
		<div class="row between" style="margin-bottom:var(--s-s)">
			<div class="sec-title" style="margin:0">{t('Note')}</div>
			{#if !editing && ex.notes}<button class="link small" onclick={edit}>{t('Modifica')}</button>{/if}
		</div>
		{#if editing}
			<textarea class="textarea" bind:value={draft} maxlength="2000" aria-label={t('Note')} placeholder={t('Regolazioni, impugnatura, sensazioni…')}></textarea>
			<div class="row" style="margin-top:var(--s-s)">
				<button class="btn grow" onclick={() => (editing = false)}>{t('Annulla')}</button>
				<button class="btn primary grow" onclick={save}>{t('Salva')}</button>
			</div>
		{:else if ex.notes}
			<p style="white-space:pre-wrap;margin:0">{ex.notes}</p>
		{:else}
			<button class="btn block" onclick={edit}>{t('Aggiungi una nota')}</button>
			<p class="small faint" style="margin:var(--s-s) 0 0">{t('Resta fissata a questo esercizio e la rivedi qui.')}</p>
		{/if}
	</div>
</div>

<style>
	/* La GIF riempie il riquadro (ha lo sfondo bianco); l'attribuzione è una riga piccola in un angolo. */
	.anim { position: relative; padding: 0; overflow: hidden; margin-bottom: var(--s-m); background: white; }
	.anim img { display: block; width: 100%; aspect-ratio: 1; max-height: 26rem; object-fit: contain; margin: 0 auto; }
	.credit { position: absolute; right: var(--s-s); bottom: var(--s-xs); color: black; opacity: 0.35; pointer-events: none; }
	.fig { width: 9rem; }
	.legend { gap: var(--s-s); }
	.dot { width: var(--s-m); height: var(--s-m); border-radius: 50%; flex: none; }
	.dot.weak { opacity: 0.5; }
	.steps { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: var(--s-m); }
	.steps li { display: flex; gap: var(--s-m); align-items: flex-start; line-height: 1.4; }
	.n { flex: none; width: var(--s-xl); height: var(--s-xl); display: grid; place-items: center; border-radius: 50%; background: rgba(var(--accent-rgb), 0.2); color: var(--accent); font-size: var(--fs-footnote); font-weight: 800; }
	.lead { margin-top: var(--s-m); }
	@media (min-width: 900px) { .lead { margin-top: 0; } }
</style>
