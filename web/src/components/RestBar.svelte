<script lang="ts">
	import { clock } from '../lib/fmt.ts'
	import { t } from '../lib/i18n.ts'
	import { R, shiftRest, stopRest } from '../lib/timer.svelte.ts'
	import Icon from './Icon.svelte'
</script>

<!-- il recupero in corso, fisso in basso: -15, tempo, +15, Salta -->
{#if R.endsAt}
	<div class="restbar" role="timer" aria-label={t('Recupero')}>
		<div class="in">
			<Icon name="timer" size={22} />
			<button class="btn small" onclick={() => shiftRest(-15)}>−15</button>
			<b class="num time" aria-live="off">{clock(R.left)}</b>
			<button class="btn small" onclick={() => shiftRest(15)}>+15</button>
			<button class="btn small primary" onclick={stopRest}>{t('Salta')}</button>
		</div>
	</div>
{/if}

<style>
	.restbar { position: fixed; left: 0; right: 0; bottom: 0; z-index: 15; padding: var(--s-s) var(--pad) calc(env(safe-area-inset-bottom, 0px) + var(--s-s)); background: color-mix(in srgb, var(--bg) 88%, transparent); backdrop-filter: blur(20px) saturate(1.4); -webkit-backdrop-filter: blur(20px) saturate(1.4); border-top: 1px solid var(--stroke-strong); }
	.in { max-width: 640px; margin: 0 auto; display: flex; align-items: center; gap: var(--s-s); color: var(--accent); }
	.time { flex: 1; text-align: center; font-size: var(--fs-title); color: var(--text); }
	.btn.small { min-height: 44px; min-width: 52px; padding: 0 var(--s-m); }
	@media (min-width: 900px) { .restbar { left: var(--rail); } }
</style>
