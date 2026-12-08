<script lang="ts">
	import { onMount } from 'svelte'
	import { clock, dateTime, duration, wkSeconds } from '../lib/fmt.ts'
	import { t } from '../lib/i18n.ts'
	import { go } from '../lib/router.svelte.ts'
	import { R } from '../lib/timer.svelte.ts'
	import type { Wk } from '../lib/types.ts'
	import Icon from './Icon.svelte'

	/**
	 * L'allenamento ridotto a icona: una barra su ogni pagina (sopra le schede, o in fondo dove le schede non ci sono) con il nome, il tempo e
	 * il recupero in corso; un tocco torna alla sessione. Lascia la sua altezza alla pagina con `--bar` (app.css) per non coprire niente.
	 */
	let { wk, tabs }: { wk: Wk; tabs: boolean } = $props()
	let now = $state(Date.now())
	onMount(() => { const i = setInterval(() => (now = Date.now()), 1000); return () => clearInterval(i) })
	const name = $derived(wk.name.trim() || dateTime(wk.dateMs))
</script>

<button class="activebar" class:tabs onclick={() => go(`allenamento/${wk.uuid}`)} aria-label={t('Torna all\'allenamento in corso: {0}', name)}>
	<span class="in">
		<Icon name={wk.pausedAt ? 'pause' : 'dumbbell'} size={22} />
		<span class="grow name ellipsis">{name}</span>
		{#if R.endsAt}<span class="rest num" role="timer" aria-label={t('Recupero')}><Icon name="timer" size={16} />{clock(R.left)}</span>{/if}
		<span class="num time">{duration(wkSeconds(wk, now))}</span>
		<Icon name="up" size={20} />
	</span>
</button>

<style>
	.activebar {
		position: fixed; z-index: 19; left: var(--rail); right: 0; bottom: 0; display: block; width: auto; border: 0; padding: 0 0 env(safe-area-inset-bottom, 0px);
		background: color-mix(in srgb, var(--bg) 70%, var(--accent)); border-top: 1px solid var(--stroke-strong); color: var(--text); text-align: left; font: inherit;
		backdrop-filter: blur(20px) saturate(1.4); -webkit-backdrop-filter: blur(20px) saturate(1.4);
	}
	.activebar.tabs { bottom: var(--tabh); padding-bottom: 0; }
	.in { display: flex; align-items: center; gap: var(--s-m); max-width: 640px; margin: 0 auto; min-height: var(--barh); padding: 0 var(--pad); color: var(--accent); }
	.name { color: var(--text); font-weight: 700; min-width: 0; }
	.time { color: var(--text); font-weight: 700; }
	.rest { display: inline-flex; align-items: center; gap: var(--s-xs); padding: 0 var(--s-s); min-height: 28px; border-radius: var(--r-xs); background: var(--card-strong); font-weight: 700; }
	.activebar:active { opacity: 0.85; }
	@media (min-width: 900px) { .activebar.tabs { bottom: 0; padding-bottom: env(safe-area-inset-bottom, 0px); } }
</style>
