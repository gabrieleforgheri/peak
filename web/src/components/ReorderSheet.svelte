<script lang="ts">
	import { t } from '../lib/i18n.ts'
	import Icon from './Icon.svelte'
	import Sheet from './Sheet.svelte'

	/** Riordina gli esercizi: si trascina la maniglia, oppure si usano le frecce (da tastiera e per chi non trascina). Ogni cambio si applica subito. */
	let { names, onorder, onclose }: { names: { id: string; name: string }[]; onorder: (order: string[]) => void; onclose: () => void } = $props()

	let list = $state(names.map((n) => ({ ...n })))
	let drag = $state<{ from: number; dy: number; h: number } | null>(null)
	const over = $derived(drag ? Math.min(list.length - 1, Math.max(0, drag.from + Math.round(drag.dy / drag.h))) : -1)

	function put(from: number, to: number) {
		if (from === to || to < 0 || to >= list.length) return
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
			if (d) put(d.from, Math.min(list.length - 1, Math.max(0, d.from + Math.round(d.dy / d.h))))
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

<Sheet title={t('Riordina')} {onclose}>
	<ul class="list card" style="margin:0;padding-block:var(--s-xs);list-style:none">
		{#each list as x, k (x.id)}
			<li class="item" class:drag={drag?.from === k} style:transform="translateY({shift(k)}px)" style:transition={drag?.from === k ? 'none' : 'transform var(--dur-2) var(--ease-out)'}>
				<button class="grip" onpointerdown={(e) => down(e, k)} aria-label={t('Trascina per spostare')}><Icon name="list" size={20} /></button>
				<div class="grow ellipsis" style="font-weight:600">{x.name}</div>
				<button class="icon-btn" disabled={k === 0} onclick={() => put(k, k - 1)} aria-label={t('Su')}><Icon name="up" size={18} /></button>
				<button class="icon-btn" disabled={k === list.length - 1} onclick={() => put(k, k + 1)} aria-label={t('Giù')}><Icon name="down" size={18} /></button>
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
