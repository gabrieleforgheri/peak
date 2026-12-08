<script lang="ts">
	import { t } from '../lib/i18n.ts'
	import Icon from './Icon.svelte'
	import Sheet from './Sheet.svelte'

	/** Riordina gli esercizi: si trascina la maniglia, oppure si usano le frecce (da tastiera e per chi non trascina). Ogni cambio si applica subito. */
	let { names, fixed = [], title = t('Riordina'), onorder, onclose }: {
		names: { id: string; name: string }[]; onorder: (order: string[]) => void; onclose: () => void
		/** Voci che non si spostano (le intestazioni di un elenco a gruppi): niente maniglia né frecce, e nessuna sale sopra la prima. */
		fixed?: string[]
		title?: string
	} = $props()

	let list = $state(names.map((n) => ({ ...n })))
	let drag = $state<{ from: number; dy: number; h: number } | null>(null)
	// con un'intestazione in cima, nessuna voce passa sopra di lei
	const low = $derived(fixed.includes(list[0]?.id ?? '') ? 1 : 0)
	const over = $derived(drag ? Math.min(list.length - 1, Math.max(low, drag.from + Math.round(drag.dy / drag.h))) : -1)

	function put(from: number, to: number) {
		if (from === to || to < low || to >= list.length || fixed.includes(list[from]?.id ?? '')) return
		const next = [...list]
		next.splice(to, 0, next.splice(from, 1)[0]!)
		list = next
		onorder(next.map((x) => x.id))
	}

	function down(e: PointerEvent, i: number) {
		const row = (e.currentTarget as HTMLElement).closest('li')!
		;(e.currentTarget as HTMLElement).setPointerCapture(e.pointerId)
		const y0 = e.clientY
		drag = { from: i, dy: 0, h: row.offsetHeight }
		const mv = (ev: PointerEvent) => { if (drag) drag = { ...drag, dy: ev.clientY - y0 } }
		const up = () => {
			const d = drag
			drag = null
			if (d) put(d.from, Math.min(list.length - 1, Math.max(low, d.from + Math.round(d.dy / d.h))))
			window.removeEventListener('pointermove', mv); window.removeEventListener('pointerup', up); window.removeEventListener('pointercancel', up)
		}
		window.addEventListener('pointermove', mv); window.addEventListener('pointerup', up); window.addEventListener('pointercancel', up)
	}
	const shift = (k: number): number => {
		if (!drag) return 0
		if (k === drag.from) return drag.dy
		if (drag.from < over && k > drag.from && k <= over) return -drag.h
		if (drag.from > over && k < drag.from && k >= over) return drag.h
		return 0
	}
</script>

<Sheet {title} {onclose}>
	<ul class="list card" style="margin:0;padding-block:var(--s-xs);list-style:none">
		{#each list as x, k (x.id)}
			{@const head = fixed.includes(x.id)}
			<li class="item" class:drag={drag?.from === k} class:head style:transform="translateY({shift(k)}px)" style:transition={drag?.from === k ? 'none' : 'transform var(--dur-2) var(--ease-out)'}>
				{#if head}
					<div class="grow ellipsis sec-title" style="margin:0 var(--s-m)">{x.name}</div>
				{:else}
					<button class="grip" onpointerdown={(e) => down(e, k)} aria-label={t('Trascina per spostare')}><Icon name="list" size={20} /></button>
					<div class="grow ellipsis" style="font-weight:600">{x.name}</div>
					<button class="icon-btn" disabled={k - 1 < low} onclick={() => put(k, k - 1)} aria-label={t('Su')}><Icon name="up" size={18} /></button>
					<button class="icon-btn" disabled={k === list.length - 1} onclick={() => put(k, k + 1)} aria-label={t('Giù')}><Icon name="down" size={18} /></button>
				{/if}
			</li>
		{/each}
	</ul>
</Sheet>

<style>
	.item { padding: var(--s-s) 0 !important; gap: var(--s-s); position: relative; }
	.item.drag { z-index: 2; background: var(--card-strong); border-radius: var(--r-xs); }
	.grip { width: 44px; height: 44px; display: grid; place-items: center; border: 0; background: none; color: var(--text-3); touch-action: none; cursor: grab; flex: none; }
	.icon-btn:disabled { opacity: .3; }
</style>
