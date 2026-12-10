<script lang="ts">
	import type { Muscle } from '@common/muscle-info.ts'
	import { V, dateTime, duration } from '../lib/fmt.ts'
	import { t } from '../lib/i18n.ts'
	import type { Wk } from '../lib/types.ts'
	import Icon from './Icon.svelte'
	import MuscleFigure from './MuscleFigure.svelte'

	/** La testata che resta in alto scorrendo: durata, volume e serie in una riga, «Termina», la barra di avanzamento e i muscoli già lavorati. */
	let { wk, seconds, done, total, muscles, onback, onremove, onfinish, onsummary, onduration, onsettings }: {
		wk: Wk; seconds: number; done: number; total: number; muscles: Muscle[]
		onback: () => void; onremove: () => void; onfinish: () => void; onsummary: () => void; onduration: () => void; onsettings: () => void
	} = $props()
	const pct = $derived(total > 0 ? Math.min(100, Math.round((done / total) * 100)) : 0)
</script>

<header class="shead">
	<div class="top">
		<button class="icon-btn" onclick={onback} aria-label={wk.isActive ? t('Riduci a icona: l\'allenamento resta in corso') : t('Indietro')}><Icon name={wk.isActive ? 'down' : 'left'} /></button>
		<h1 class="ellipsis">{wk.name.trim() || dateTime(wk.dateMs)}</h1>
		<button class="icon-btn" onclick={onsettings} aria-label={t('Impostazioni dell\'allenamento')}><Icon name="settings" /></button>
		<button class="icon-btn" onclick={onremove} aria-label={t('Elimina')}><Icon name="trash" /></button>
		{#if wk.isActive}<button class="btn small primary" class:grey={wk.sets.length === 0} disabled={wk.sets.length === 0} onclick={onfinish}>{t('Termina')}</button>
		{:else}<button class="btn small" onclick={onsummary}>{t('Riepilogo')}</button>{/if}
	</div>
	<div class="stats">
		<button class="dur" onclick={onduration} aria-label={t('Durata, pausa e ora di inizio')}>
			<span class="tiny muted">{t('Durata')}</span>
			<b class="num" class:paused={!!wk.pausedAt}>{#if wk.pausedAt}<Icon name="pause" size={14} />{/if}{duration(seconds)}</b>
		</button>
		<div><div class="tiny muted">{t('Volume')}</div><b class="num">{V(wk.volume)}</b></div>
		<div><div class="tiny muted">{t('Serie')}</div><b class="num">{wk.workingSets}</b></div>
		{#if muscles.length}<div class="fig"><MuscleFigure {muscles} zoom={false} label={t('Muscoli lavorati')} /></div>{/if}
	</div>
	<div class="prog" role="progressbar" aria-valuemin="0" aria-valuemax="100" aria-valuenow={pct} aria-label={t('Avanzamento')}><i style:width="{pct}%"></i></div>
</header>

<style>
	/* «Termina» senza nessuna serie: grigio e spento (c'è già «Elimina» accanto) */
	.btn.grey { background: var(--card-strong); color: var(--text-3); opacity: 1; }
	.shead {
		position: sticky; top: env(safe-area-inset-top, 0px); z-index: 12; margin: calc(-1 * var(--s-m)) calc(var(--pad) * -1) var(--s-m); padding: var(--s-m) var(--pad) var(--s-s);
		background: color-mix(in srgb, var(--bg) 90%, transparent); backdrop-filter: blur(20px) saturate(1.4); -webkit-backdrop-filter: blur(20px) saturate(1.4);
		border-bottom: 1px solid var(--stroke);
	}
	.top { display: flex; align-items: center; gap: var(--s-s); min-height: 44px; }
	h1 { flex: 1; min-width: 0; font-size: var(--fs-headline); font-weight: 700; text-align: left; }
	.stats { display: flex; align-items: center; gap: var(--s-l); margin-top: var(--s-xs); }
	.stats b { font-size: var(--fs-subhead); }
	.dur { display: flex; flex-direction: column; align-items: flex-start; min-height: 44px; justify-content: center; padding: 0 var(--s-s); margin-left: calc(var(--s-s) * -1); border: 0; border-radius: var(--r-xs); background: none; color: inherit; text-align: left; }
	.dur b { display: inline-flex; align-items: center; gap: var(--s-xs); }
	.dur b.paused { color: var(--accent); }
	.dur:active { background: var(--card-strong); }
	.fig { margin-left: auto; width: 28px; height: 56px; margin-block: calc(-1 * var(--s-xs)) calc(-1 * var(--s-s)); }
	.prog { height: 4px; border-radius: 2px; background: var(--card-strong); margin-top: var(--s-s); overflow: hidden; }
	.prog i { display: block; height: 100%; background: var(--accent); border-radius: 2px; transition: width var(--dur-3) var(--ease-out); }
</style>
