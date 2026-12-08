<script lang="ts">
	import { onMount } from 'svelte'
	import { MUSCLE_GROUPS } from '@common/docs.ts'
	import { entryName, loadCatalog } from '../lib/catalog.ts'
	import { copyTemplate } from '../lib/actions.ts'
	import { setText } from '../lib/exstats.ts'
	import { GROUP_NAMES, duration, relDay, timeOnly, V, W } from '../lib/fmt.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { back, go } from '../lib/router.svelte.ts'
	import { getDetail, photoSrc, setLike, type Detail, type DetailSet } from '../lib/social.svelte.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import type { Ex, SetItem } from '../lib/types.ts'
	import { stagger } from '../lib/fx.ts'
	import Comments from '../components/Comments.svelte'
	import Icon from '../components/Icon.svelte'
	import Radar from '../components/Radar.svelte'
	import Sheet from '../components/Sheet.svelte'

	/** Un allenamento che un amico ha scelto di mostrare (o uno tuo, dalle notifiche): numeri, foto, esercizi, record, mi piace e commenti. */
	let { owner, uuid }: { owner: string; uuid: string } = $props()
	let d = $state<Detail | null>(null)
	let failed = $state(false)
	let photo = $state('')
	let copying = $state(false)
	// i nomi del catalogo nella lingua di chi legge; quelli scritti dall'amico restano per gli esercizi suoi
	let names = $state(new Map<string, string>())
	void loadCatalog().then((c) => (names = new Map(c.map((e) => [e.id, entryName(e)]))))
	onMount(async () => {
		const r = await getDetail(Number(owner), uuid)
		if (r) d = r
		else failed = true
	})

	const who = $derived(d ? d.owner.name || d.owner.username : '')
	const ms = $derived(d ? Date.parse(d.endedAt) : 0)
	// il tipo di misura e il gruppo bastano a scrivere una serie come nel resto dell'app
	const line = (e: Detail['exercises'][number], s: DetailSet) => (s.warmup ? t('Riscaldamento') + ' · ' : '') + setText({ measure: e.measure, muscleGroup: e.group, weightDisplay: 'absolute', barWeight: 0 } as unknown as Ex, { weight: s.weight, reps: s.reps, seconds: s.seconds, distance: s.distance, singleArm: s.singleArm === true } as SetItem)
	const shown = $derived(d ? (d.recentLikes.map((p) => p.name || '@' + p.username)) : [])

	async function like() {
		if (d && !(await setLike(d, !d.likes.me))) toast(t('Non è andata: riprova.'))
	}
	async function save() {
		if (!d || copying) return
		copying = true
		await copyTemplate(d.copy)
		copying = false
		toast(t('Salvato fra le tue schede.'))
		go('allenamento')
	}
</script>

<main class="screen no-tabs wide" use:stagger={d || failed}>
	<div class="bar">
		<button class="icon-btn" onclick={() => back('amici')} aria-label={t('Indietro')}><Icon name="left" /></button>
		<h1 class="small">{who}</h1>
		<span style="width:40px"></span>
	</div>

	{#if failed}<div class="empty">{t('Questo allenamento non c\'è più o non è visibile.')}</div>
	{:else if !d}<div class="empty">…</div>
	{:else}
		<div class="stack">
			<div class="card stack">
				<div>
					<b class="title">{d.name}</b>
					<div class="small muted">{relDay(ms)} · {timeOnly(ms)}</div>
				</div>
				{#if d.note}<p class="note">{d.note}</p>{/if}
				<div class="nums">
					<span><span class="tiny muted">{t('Durata')}</span><b class="num">{d.seconds ? duration(d.seconds) : '–'}</b></span>
					<span><span class="tiny muted">{t('Volume')}</span><b class="num">{d.volume ? V(d.volume) : '–'}</b></span>
					<span><span class="tiny muted">{t('Serie')}</span><b class="num">{d.sets}</b></span>
				</div>
				{#if d.photos.length}
					<div class="photos">
						{#each d.photos as sha}
							<button onclick={() => (photo = photoSrc(d!.owner.id, d!.uuid, sha))} aria-label={t('Apri la foto')}><img src={photoSrc(d.owner.id, d.uuid, sha)} alt="" loading="lazy" /></button>
						{/each}
					</div>
				{/if}
			</div>

			<button class="btn primary block" onclick={save} disabled={copying || !d.copy.rows.length}><Icon name="plus" size={20} />{t('Salva come scheda')}</button>

			{#if d.records.length}
				<div>
					<div class="sec-title">{t('Record')}</div>
					<div class="card list">
						{#each d.records as r}
							{@const ex = d.exercises.find((x) => x.catalog === r.catalog)}
							<div class="item"><Icon name="trophy" size={20} /><b class="grow ellipsis">{names.get(r.catalog) ?? r.name}</b><span class="num">{ex ? line(ex, r) : `${W(r.weight)} × ${r.reps}`}</span></div>
						{/each}
					</div>
				</div>
			{/if}

			<div>
				<div class="sec-title">{t('Esercizi')}</div>
				<div class="stack">
					{#each d.exercises as e}
						<div class="card">
							<b style="color:var(--{e.group});display:block;margin-bottom:var(--s-s)">{names.get(e.catalog) ?? e.name}</b>
							<div class="stack" style="gap:var(--s-xs)">
								{#each e.sets as s, i}
									<div class="row between" class:warm={s.warmup}>
										<span class="muted num set">{i + 1}</span>
										<span class="grow num">{line(e, s)}</span>
										{#if s.record}<Icon name="trophy" size={16} />{/if}
									</div>
								{/each}
							</div>
						</div>
					{/each}
				</div>
			</div>

			{#if Object.values(d.groups).some((n) => n > 0)}
				<div>
					<div class="sec-title">{t('Muscoli')}</div>
					<div class="card">
						<Radar axes={MUSCLE_GROUPS.map((g) => GROUP_NAMES[g]!)} current={MUSCLE_GROUPS.map((g) => d!.groups[g] ?? 0)} colors={MUSCLE_GROUPS.map((g) => `var(--${g})`)} label={t('Serie per gruppo muscolare')} />
					</div>
				</div>
			{/if}

			<div>
				<div class="sec-title">{t('Mi piace e commenti')}</div>
				<div class="card stack">
					<div class="row between">
						<button class="act" class:on={d.likes.me} onclick={like} aria-pressed={d.likes.me}><Icon name="heart" size={22} />{d.likes.me ? t('Non mi piace più') : t('Mi piace')}</button>
						<span class="small muted num">{tn(d.likes.n, '1 mi piace', '{0} mi piace')}</span>
					</div>
					{#if shown.length}<p class="small muted">{shown.join(', ')}{d.likes.n > shown.length ? ' ' + t('e altri {0}', d.likes.n - shown.length) : ''}</p>{/if}
					<Comments owner={d.owner.id} uuid={d.uuid} bind:comments={d.comments} onchange={(n) => (d!.commentCount = n)} />
				</div>
			</div>
		</div>
	{/if}
</main>

{#if photo}
	<Sheet title={t('Foto')} onclose={() => (photo = '')}><img class="big" src={photo} alt={t('Foto dell\'allenamento')} /></Sheet>
{/if}

<style>
	.title { font-size: var(--fs-title); letter-spacing: -0.02em; }
	.note { white-space: pre-wrap; overflow-wrap: anywhere; color: var(--text-2); }
	.nums { display: flex; gap: var(--s-xl); }
	.nums > span { display: flex; flex-direction: column; }
	.photos { display: grid; grid-template-columns: repeat(3, 1fr); gap: var(--s-xs); }
	.photos button { border: 0; padding: 0; background: none; min-height: 44px; }
	.photos img { width: 100%; aspect-ratio: 1; object-fit: cover; border-radius: var(--r-xs); background: var(--card-strong); display: block; }
	.big { width: 100%; border-radius: var(--r-s); display: block; }
	.set { width: 20px; }
	.warm { color: var(--text-3); }
	.act { display: inline-flex; align-items: center; gap: var(--s-s); min-height: 44px; padding: 0 var(--s-m); border: 0; border-radius: var(--r-xs); background: var(--card-strong); color: var(--text-2); font-weight: 700; }
	.act.on { color: var(--accent); }
	.act.on :global(svg) { fill: currentColor; }
</style>
