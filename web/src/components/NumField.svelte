<script lang="ts">
	import { clock } from '../lib/fmt.ts'
	import { locale } from '../lib/i18n.ts'

	/**
	 * Un numero scritto dentro la riga: tastiera decimale, virgola e punto valgono uguale, un tocco seleziona tutto e il valore
	 * si registra quando si esce dal campo o si preme Invio (mai a ogni tasto). `time`: «1:05:00», «1:30» o i secondi; vuoto = nessun valore.
	 * Il grigio (`placeholder`) è ciò che si userebbe spuntando a campo vuoto.
	 */
	let { value, placeholder = '', kind = 'decimal', label, tone = '', max = 1e6, dataKey = '', oncommit, el = $bindable() }: {
		value: number | null; placeholder?: string; dataKey?: string; kind?: 'decimal' | 'int' | 'time'; label: string; tone?: '' | 'muted' | 'on'; max?: number
		oncommit: (v: number | null) => void; el?: HTMLInputElement
	} = $props()

	const plain = (v: number) => new Intl.NumberFormat(locale, { maximumFractionDigits: 2, useGrouping: false }).format(v)
	const show = (v: number | null): string => (v === null ? '' : kind === 'time' ? clock(v) : plain(v))
	let text = $state('')
	let editing = $state(false)
	const shown = $derived(editing ? text : show(value))

	function parse(raw: string): number | null | undefined {
		const s = raw.trim()
		if (!s) return null
		if (kind === 'time' && s.includes(':')) {
			const p = s.split(':').map((x) => Number(x.replace(',', '.')))
			return p.length <= 3 && p.every((x) => Number.isFinite(x) && x >= 0) ? Math.min(max, Math.round(p.reduce((n, x) => n * 60 + x, 0))) : undefined
		}
		const n = Number(s.replace(',', '.'))
		if (!Number.isFinite(n) || n < 0) return undefined
		return Math.min(max, kind === 'decimal' ? Math.round(n * 100) / 100 : Math.round(n))
	}

	function done() {
		if (!editing) return
		editing = false
		const v = parse(text)
		if (v === undefined || v === value) return
		oncommit(v)
	}
</script>

<input
	bind:this={el}
	class="nf num {tone}"
	type="text"
	inputmode={kind === 'decimal' ? 'decimal' : 'numeric'}
	enterkeyhint="done"
	autocomplete="off"
	aria-label={label}
	data-key={dataKey || undefined}
	{placeholder}
	value={shown}
	onfocus={(e) => {
		const input = e.currentTarget
		editing = true
		text = show(value)
		input.value = text
		// su iOS select() da solo non basta, e vale solo dopo che il campo ha preso il fuoco
		input.select()
		requestAnimationFrame(() => { if (document.activeElement === input) input.setSelectionRange(0, input.value.length) })
	}}
	oninput={(e) => (text = e.currentTarget.value)}
	onblur={done}
	onkeydown={(e) => { if (e.key === 'Enter') e.currentTarget.blur() }}
/>

<style>
	.nf { scroll-margin-bottom: 96px; width: 100%; min-width: 0; height: 40px; padding: 0; border: 0; border-radius: var(--s-s); background: var(--card-strong); color: var(--text); text-align: center; font-weight: 700; font-size: var(--fs-body); outline: none; transition: background-color var(--dur-2) var(--ease-out); }
	.nf::placeholder { color: var(--text-3); font-weight: 600; opacity: 1; }
	.nf.muted { color: var(--text-2); }
	.nf:focus { background: var(--stroke-strong); color: var(--text); }
	.nf.on { background: transparent; }
</style>
