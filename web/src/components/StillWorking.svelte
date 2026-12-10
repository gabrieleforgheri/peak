<script lang="ts">
	import { onMount } from 'svelte'
	import { stillWorkingAt, STILL_WORKING_MS } from '@common/still-working.ts'
	import { t } from '../lib/i18n.ts'
	import { go } from '../lib/router.svelte.ts'
	import type { Wk } from '../lib/types.ts'
	import Sheet from './Sheet.svelte'

	/**
	 * «Stai ancora allenandoti?»: un allenamento in corso senza novità da 3 ore (regola in common/still-working.ts) chiede conferma quando si
	 * riapre la pagina. Il rinvio dopo un «sì» resta su questo dispositivo. Notifiche a pagina chiusa: solo sull'iPhone.
	 */
	let { wk }: { wk: Wk } = $props()
	const KEY = 'peak.stillSnooze'
	const snoozed = (): number => { try { const [id, ms] = (localStorage.getItem(KEY) ?? '').split('|'); return id === wk.uuid ? Number(ms) || 0 : 0 } catch { return 0 } }
	let asking = $state(false)
	function check() {
		if (document.visibilityState !== 'visible' || wk.pausedAt) return
		const last = Math.max(wk.dateMs, ...wk.sets.map((s) => s.createdAt))
		if (Date.now() >= stillWorkingAt(last, snoozed())) asking = true
	}
	function later() { try { localStorage.setItem(KEY, `${wk.uuid}|${Date.now() + STILL_WORKING_MS}`) } catch { /* senza archivio la domanda torna alla prossima apertura */ } asking = false }
	onMount(() => {
		check()
		const i = setInterval(check, 60_000)
		document.addEventListener('visibilitychange', check)
		return () => { clearInterval(i); document.removeEventListener('visibilitychange', check) }
	})
</script>

{#if asking}
	<Sheet title={t('Stai ancora allenandoti?')} onclose={later}>
		<div class="stack">
			<p class="muted">{t('Hai un allenamento in corso.')}</p>
			<button class="btn primary block" onclick={later}>{t('Sì, continuo')}</button>
			<button class="btn block" onclick={() => { later(); go(`allenamento/${wk.uuid}`) }}>{t('Apri l\'allenamento')}</button>
		</div>
	</Sheet>
{/if}
