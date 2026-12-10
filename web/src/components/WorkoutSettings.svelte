<script lang="ts">
	import { onMount } from 'svelte'
	import { setSetting } from '../lib/actions.ts'
	import { entry } from '../lib/entry.svelte.ts'
	import { t } from '../lib/i18n.ts'
	import { play } from '../lib/sound.ts'
	import { disablePush, enablePush, pushState, type PushState } from '../lib/push.ts'
	import { S, getModel } from '../lib/store.svelte.ts'
	import { beep } from '../lib/timer.svelte.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import { wakeLockSupported } from '../lib/wakelock.ts'
	import PlateChips from './PlateChips.svelte'
	import Stepper from './Stepper.svelte'

	/** Le impostazioni dell'allenamento: la stessa lista nella pagina Impostazioni e nel foglio che si apre dall'allenamento in corso. */
	const s = $derived(getModel().settings)

	let push = $state<PushState>('unsupported')
	onMount(() => { void pushState().then((p) => (push = p)) })
	async function togglePush(on: boolean) {
		try { push = on ? await enablePush(S.user?.vapid ?? '') : await disablePush() } catch { toast(t('Non è andata: riprova.')); push = await pushState() }
	}

	// i tre volumi: dopo ogni spostamento si sente il suono
	const VOLUMES = [
		{ key: 'timerVolume', label: () => t('Volume del timer'), test: () => beep() },
		{ key: 'checkVolume', label: () => t('Volume della spunta'), test: () => play('set') },
		{ key: 'recordVolume', label: () => t('Volume del record'), test: () => play('record') },
	] as const
</script>

<div class="card stack">
	<div class="small muted">{t('Obiettivo della settimana')}</div>
	<Stepper integer value={s.weeklyGoal || 3} step={1} min={1} max={7} unit={t('allenamenti')} onchange={(v) => setSetting('weeklyGoal', v)} />
	<hr style="border:0;border-top:1px solid var(--stroke);width:100%;margin:0" />
	<label class="row between"><span>{t('Timer di recupero')}</span><input class="toggle" type="checkbox" checked={s.restTimerEnabled} onchange={(e) => setSetting('restTimerEnabled', e.currentTarget.checked)} /></label>
	{#if s.restTimerEnabled}<Stepper integer value={s.restSeconds} step={15} min={15} max={600} unit={t('secondi')} onchange={(v) => setSetting('restSeconds', v)} />
		<div><div>{t('Recupero dopo il riscaldamento')}</div><div class="small muted">{t('Percentuale del recupero normale')}</div></div>
		<div class="seg">{#each [0, 25, 50, 75, 100] as p}<button class:on={s.warmupRestPercent === p} onclick={() => setSetting('warmupRestPercent', p)}>{p}%</button>{/each}</div>
		{#if push !== 'unsupported'}
			<label class="row between"><span>{t('Avviso a fine recupero')}<br /><span class="small muted">{push === 'needs-install' ? t('Su iPhone serve Peak aggiunta alla schermata Home (Condividi → Aggiungi alla schermata Home).') : push === 'denied' ? t('Le notifiche sono bloccate: riattivale dalle impostazioni del browser.') : t('Arriva anche a telefono bloccato. Con la rete assente suona solo con la pagina aperta.')}</span></span>
				<input class="toggle" type="checkbox" checked={push === 'on'} disabled={push === 'needs-install' || push === 'denied'} onchange={(e) => togglePush(e.currentTarget.checked)} /></label>
		{/if}{/if}
	<hr style="border:0;border-top:1px solid var(--stroke);width:100%;margin:0" />
	{#each VOLUMES as v (v.key)}
		<label class="field"><span><span class="row between"><span>{v.label()}</span><span class="small muted num">{s[v.key]}</span></span></span>
			<input class="range" type="range" min="0" max="100" step="5" value={s[v.key]} aria-label={v.label()} onchange={(e) => { setSetting(v.key, Number(e.currentTarget.value)); v.test() }} /></label>
	{/each}
	<hr style="border:0;border-top:1px solid var(--stroke);width:100%;margin:0" />
	{#if wakeLockSupported()}
		<label class="row between"><span>{t('Schermo sempre acceso')}<br /><span class="small muted">{t('Durante l\'allenamento lo schermo non si spegne.')}</span></span>
			<input class="toggle" type="checkbox" checked={s.keepAwake} onchange={(e) => setSetting('keepAwake', e.currentTarget.checked)} /></label>
	{/if}
	<div><div>{t('Come scrivi le serie')}</div><div class="small muted">{t('Il foglio con peso e ripetizioni, o la tabella da spuntare. Vale per questo dispositivo.')}</div></div>
	<div class="seg"><button class:on={entry.mode === 'sheet'} onclick={() => entry.set('sheet')}>{t('Foglio')}</button><button class:on={entry.mode === 'table'} onclick={() => entry.set('table')}>{t('Tabella')}</button></div>
	<label class="row between"><span>{t('RPE')}<br /><span class="small muted">{t('Una colonna per dire quanto era dura la serie, da 6 a 10.')}</span></span>
		<input class="toggle" type="checkbox" checked={s.rpeEnabled} onchange={(e) => setSetting('rpeEnabled', e.currentTarget.checked)} /></label>
	<div><div>{t('Precedente')}</div><div class="small muted">{t('Da dove viene il valore grigio della colonna «Precedente».')}</div></div>
	<div class="seg"><button class:on={s.previousFrom === 'any'} onclick={() => setSetting('previousFrom', 'any')}>{t('Ultima volta')}</button><button class:on={s.previousFrom === 'template'} onclick={() => setSetting('previousFrom', 'template')}>{t('Stessa scheda')}</button></div>
	<label class="row between"><span>{t('Scorri nei superset')}<br /><span class="small muted">{t('Dopo la spunta la pagina va all\'esercizio successivo del gruppo.')}</span></span>
		<input class="toggle" type="checkbox" checked={s.supersetScroll} onchange={(e) => setSetting('supersetScroll', e.currentTarget.checked)} /></label>
	<label class="row between"><span>{t('Riscaldamento nelle statistiche')}<br /><span class="small muted">{t('Conta nel volume e nelle serie dei grafici; mai nei record, nelle medaglie e nelle classifiche.')}</span></span>
		<input class="toggle" type="checkbox" checked={s.warmupInStats} onchange={(e) => setSetting('warmupInStats', e.currentTarget.checked)} /></label>
	<hr style="border:0;border-top:1px solid var(--stroke);width:100%;margin:0" />
	<label class="row between"><span>{t('Prossimo carico consigliato')}</span><input class="toggle" type="checkbox" checked={s.progressionEnabled} onchange={(e) => setSetting('progressionEnabled', e.currentTarget.checked)} /></label>
	{#if s.progressionEnabled}
		<div class="row"><div class="grow"><div class="small muted">{t('Ripetizioni minime')}</div><Stepper integer value={s.repRangeMin} step={1} min={1} max={30} onchange={(v) => { setSetting('repRangeMin', v); if (v > s.repRangeMax) setSetting('repRangeMax', v) }} /></div></div>
		<div class="row"><div class="grow"><div class="small muted">{t('Ripetizioni massime')}</div><Stepper integer value={s.repRangeMax} step={1} min={s.repRangeMin} max={30} onchange={(v) => setSetting('repRangeMax', v)} /></div></div>
	{/if}
	<hr style="border:0;border-top:1px solid var(--stroke);width:100%;margin:0" />
	<label class="row between"><span>{t('Calcolatore dischi')}</span><input class="toggle" type="checkbox" checked={s.plateCalculatorEnabled} onchange={(e) => setSetting('plateCalculatorEnabled', e.currentTarget.checked)} /></label>
	{#if s.plateCalculatorEnabled}
		<div><div class="small muted" style="margin-bottom:6px">{t('Dischi disponibili')}</div><PlateChips /></div>
	{/if}
</div>

<style>
	.range { width: 100%; min-height: 44px; accent-color: var(--accent); }
</style>
