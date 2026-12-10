<script lang="ts">
	import type { PrevSet } from '@common/session.ts'
	import { dateShort, notebookLine } from '../lib/fmt.ts'
	import { t } from '../lib/i18n.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import type { Ex, Wk } from '../lib/types.ts'

	/** «Scorso»: due pagine da scorrere, le serie della volta scorsa (le prime 3) e gli ultimi 3 allenamenti in riga da taccuino. */
	let { ex, wk, prev, text }: { ex: Ex; wk: Wk; prev: PrevSet[]; text: (p: PrevSet) => string } = $props()
	const m = $derived(getModel())

	const sets = $derived(prev.filter((p) => !p.isWarmup).slice(0, 3))
	// gli ultimi 3 giorni con questo esercizio, escluso l'allenamento in corso, dal più recente; il riscaldamento resta fuori
	const days = $derived.by(() => {
		const rel = ex.weightDisplay === 'relative' && !ex.perSide && (ex.barWeight ?? 0) > 0
		const ids = [...new Set(ex.sets.filter((s) => s.workout !== wk.uuid && !s.isWarmup).map((s) => s.workout))]
		return ids.map((id) => m.wkById.get(id)).filter((w) => !!w).sort((a, b) => b.dateMs - a.dateMs).slice(0, 3).map((w) => ({
			dateMs: w.dateMs,
			line: notebookLine(
				ex.sets.filter((s) => s.workout === w.uuid && !s.isWarmup).sort((a, b) => a.order - b.order || a.createdAt - b.createdAt)
					.map((s) => ({ weight: rel ? Math.max(0, s.weight - ex.barWeight) : s.weight, reps: s.reps, singleArm: s.singleArm })), ex.muscleGroup),
		}))
	})

	// la pagina scelta per ultima vale per tutte le card e resta su questo dispositivo
	const KEY = 'peak.prevPage'
	const saved = (): number => { try { return localStorage.getItem(KEY) === '1' ? 1 : 0 } catch { return 0 } }
	let page = $state(saved())
	function scrolled(el: HTMLElement) {
		if (!el.clientWidth) return
		page = Math.round(el.scrollLeft / el.clientWidth)
		if (page !== saved()) { try { localStorage.setItem(KEY, String(page)) } catch { /* vale finché la pagina è aperta */ } }
	}
	function restore(el: HTMLElement) {
		el.style.scrollSnapType = 'none'
		el.scrollLeft = saved() * el.clientWidth
		requestAnimationFrame(() => (el.style.scrollSnapType = ''))
	}
</script>

{#if sets.length || days.length}
	<div class="prev">
		<div class="tiny muted" style="font-weight:700">{t('Scorso:')}</div>
		<div class="pager" use:restore onscroll={(e) => scrolled(e.currentTarget)}>
			<div class="page">
				{#each sets as p, i (i)}<div class="small muted num"><span class="n">{i + 1}.</span>{text(p)}</div>{/each}
			</div>
			<div class="page">
				{#each days as d (d.dateMs)}<div class="small muted num"><span class="n">{dateShort(d.dateMs)}</span>&nbsp; {d.line}</div>{/each}
			</div>
		</div>
		<div class="dots" aria-hidden="true"><i class:on={page === 0}></i><i class:on={page === 1}></i></div>
	</div>
{:else}
	<div class="small muted">{t('Nessun allenamento precedente')}</div>
{/if}

<style>
	.prev { display: flex; flex-direction: column; gap: var(--s-xs); }
	/* due pagine affiancate che si agganciano allo scorrimento orizzontale; gli altri gesti restano alla pagina */
	.pager { display: flex; overflow-x: auto; scroll-snap-type: x mandatory; scrollbar-width: none; overscroll-behavior-x: contain; }
	.pager::-webkit-scrollbar { display: none; }
	.page { flex: 0 0 100%; min-width: 0; scroll-snap-align: start; display: flex; flex-direction: column; gap: 2px; }
	.n { display: inline-block; min-width: 1.5em; opacity: .6; }
	.dots { display: flex; gap: var(--s-xs); }
	.dots i { width: 5px; height: 5px; border-radius: 50%; background: currentColor; opacity: .25; }
	.dots i.on { opacity: .7; }
</style>
