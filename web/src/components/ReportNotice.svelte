<script lang="ts">
	import { noticeKey, reportNotices } from '@common/reports.ts'
	import { localDate } from '@common/statistics.ts'
	import { celebrated } from '../lib/fx.ts'
	import { locale, t } from '../lib/i18n.ts'
	import { go } from '../lib/router.svelte.ts'
	import { getDigests } from '../lib/statistics.svelte.ts'
	import Icon from './Icon.svelte'

	/**
	 * «Il tuo mese è pronto» (nei primi 7 giorni del mese nuovo) e «Il tuo anno è pronto» (a dicembre). Si chiude con la X o aprendo il report;
	 * lo «già visto» sta solo su questo dispositivo (`celebrated.reports`), non si sincronizza.
	 */
	let seen = $state(celebrated.reports())
	const notices = $derived(reportNotices(getDigests(), seen))
	const monthName = $derived(notices.month ? new Intl.DateTimeFormat(locale, { month: 'long' }).format(localDate(`${notices.month}-01`)) : '')
	function dismiss(key: string) { celebrated.markReport(key); seen = celebrated.reports() }
</script>

{#if notices.month}
	<div class="card notice" role="region" aria-label={t('Report del mese')}>
		<span class="ai"><Icon name="chart" size={22} /></span>
		<button class="grow open" onclick={() => { dismiss(noticeKey('month', notices.month!)); go(`me/statistiche/mese/${notices.month}`) }}>
			<b>{t('Il report di {0} è pronto', monthName)}</b>
			<span class="small muted">{t('Allenamenti, record e muscoli del mese')}</span>
		</button>
		<button class="icon-btn" onclick={() => dismiss(noticeKey('month', notices.month!))} aria-label={t('Chiudi')}><Icon name="x" /></button>
	</div>
{/if}
{#if notices.year}
	<div class="card notice" role="region" aria-label={t('Il tuo anno')}>
		<span class="ai"><Icon name="trophy" size={22} /></span>
		<button class="grow open" onclick={() => { dismiss(noticeKey('year', notices.year!)); go(`me/statistiche/anno/${notices.year}`) }}>
			<b>{t('Il tuo {0} è pronto', String(notices.year))}</b>
			<span class="small muted">{t('Sfoglia il riepilogo dell\'anno')}</span>
		</button>
		<button class="icon-btn" onclick={() => dismiss(noticeKey('year', notices.year!))} aria-label={t('Chiudi')}><Icon name="x" /></button>
	</div>
{/if}

<style>
	.notice { display: flex; align-items: center; gap: var(--s-m); margin-top: var(--s-m); padding: var(--s-m); }
	.ai { width: 44px; height: 44px; border-radius: var(--r-s); display: grid; place-items: center; background: var(--accent); color: var(--on-accent); flex: none; }
	.grow { flex: 1; min-width: 0; }
	.open { display: flex; flex-direction: column; align-items: flex-start; gap: 2px; text-align: left; background: none; border: 0; padding: 0; color: inherit; }
</style>
