<script lang="ts">
	import { setText } from '../lib/exstats.ts'
	import { dateLong, relDay } from '../lib/fmt.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { go } from '../lib/router.svelte.ts'
	import type { Ex, Model, SetItem, Wk } from '../lib/types.ts'

	/** Lo storico (2.4): una card per allenamento, dal più recente, con le serie di questo esercizio; il tocco apre l'allenamento. */
	let { ex, m }: { ex: Ex; m: Model } = $props()

	interface Entry { wk: Wk; sets: SetItem[] }
	const entries = $derived.by(() => {
		const by = new Map<string, SetItem[]>()
		for (const s of ex.sets) (by.get(s.workout) ?? by.set(s.workout, []).get(s.workout)!).push(s)
		const out: Entry[] = []
		for (const [id, sets] of by) {
			const wk = m.wkById.get(id)
			if (wk) out.push({ wk, sets: sets.sort((a, b) => a.order - b.order) })
		}
		return out.sort((a, b) => b.wk.dateMs - a.wk.dateMs)
	})

	// storici lunghi (migliaia di serie): si mostrano a blocchi, il prossimo parte da solo quando il fondo entra in vista
	const STEP = 20
	let shown = $state(STEP)
	const visible = $derived(entries.slice(0, shown))
	const more = () => { shown += STEP }
	function sentinel(node: HTMLElement) {
		if (typeof IntersectionObserver === 'undefined') return
		const io = new IntersectionObserver((e) => { if (e.some((x) => x.isIntersecting)) more() }, { rootMargin: '200px' })
		io.observe(node)
		return { destroy: () => io.disconnect() }
	}

	const title = (w: Wk) => w.name.trim() || relDay(w.dateMs)
	const mark = (s: SetItem, i: number, all: SetItem[]) => (s.isWarmup ? t('R') : String(all.slice(0, i + 1).filter((x) => !x.isWarmup).length))
</script>

<div class="blk span-all">
	{#if entries.length === 0}
		<div class="empty">{t('Qui compariranno le serie di questo esercizio, un allenamento per card.')}</div>
	{:else}
		<div class="stack">
			{#each visible as e (e.wk.uuid)}
				<button class="card entry" onclick={() => go(`allenamento/${e.wk.uuid}/dettaglio`)} aria-label={t('{0}, {1}. Apri l\'allenamento.', title(e.wk), dateLong(e.wk.dateMs))}>
					<div class="row between">
						<b class="ellipsis">{title(e.wk)}</b>
						<span class="small muted num">{dateLong(e.wk.dateMs)}</span>
					</div>
					<ol class="sets">
						{#each e.sets as s, i (s.uuid)}
							<li class="row">
								<span class="idx num" class:warm={s.isWarmup}>{mark(s, i, e.sets)}</span>
								<span class="grow num" style="font-weight:600">{setText(ex, s)}</span>
								{#if s.type === 'failure'}<span class="badge">{t('Cedimento')}</span>{/if}
								{#if s.type === 'drop'}<span class="badge">{t('Drop')}</span>{/if}
								{#if s.isWarmup}<span class="badge">{t('risc.')}</span>{/if}
								{#if s.noRecord && !s.isWarmup}<span class="badge">{t('esclusa')}</span>{/if}
								{#if s.isPR}<span class="badge pos">PR</span>{/if}
							</li>
						{/each}
					</ol>
				</button>
			{/each}
		</div>
		{#if shown < entries.length}
			<div use:sentinel></div>
			<button class="btn block" style="margin-top:var(--s-m)" onclick={more}>{t('Mostra altri allenamenti ({0})', entries.length - shown)}</button>
		{:else}
			<p class="small faint center" style="margin-top:var(--s-m)">{tn(entries.length, '1 allenamento', '{0} allenamenti')}</p>
		{/if}
	{/if}
</div>

<style>
	.entry { text-align: left; color: inherit; display: block; width: 100%; }
	.sets { list-style: none; margin: var(--s-s) 0 0; padding: 0; display: flex; flex-direction: column; gap: var(--s-xs); }
	.idx { width: var(--s-xl); text-align: center; font-size: var(--fs-footnote); font-weight: 700; color: var(--text-2); }
	.idx.warm { color: var(--text-3); }
	/* a schermo largo la lista occupa tutta la riga ma resta una colonna leggibile al centro */
	@media (min-width: 900px) { .span-all { grid-column: 1 / -1; width: 100%; max-width: 760px; justify-self: center; } }
</style>
