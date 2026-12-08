<script lang="ts">
	import { bestOneRm, LEVELS, strengthLevel, type ExSet, type Level, type ManualMax, type StrengthTable } from '@common/exercise-stats.ts'
	import strength from '@common/strength.json'
	import { fmtFor } from '../lib/fmt.ts'
	import { locale, t } from '../lib/i18n.ts'
	import { go } from '../lib/router.svelte.ts'
	import type { Ex, Model } from '../lib/types.ts'
	import Icon from './Icon.svelte'

	/** Il livello di forza (2.6): solo panca, squat e stacco con bilanciere. Indicativo: soglie nostre, in multipli del peso corporeo. */
	let { ex, m, sets, manual }: { ex: Ex; m: Model; sets: ExSet[]; manual: ManualMax[] } = $props()
	// i pesi di questo macchinario seguono la sua unita' (kg o lb), se ne ha una
	const { W } = fmtFor(() => ex)

	const table = strength as unknown as StrengthTable
	const HINT_KEY = 'peak-strength-hint'
	let hintOff = $state((() => { try { return localStorage.getItem(HINT_KEY) === '1' } catch { return false } })())
	const dismiss = () => { hintOff = true; try { localStorage.setItem(HINT_KEY, '1') } catch { /* senza archivio resta nascosto finché la pagina è aperta */ } }

	const applies = $derived(!!table.lifts[ex.catalog])
	const bodyKg = $derived(m.bodyweights.at(-1)?.weight ?? 0)
	const oneRm = $derived(bestOneRm(sets, ex.measure, manual))
	const known = $derived(m.settings.sex !== '' && m.settings.birthYear > 0)
	const result = $derived(strengthLevel(table, ex.catalog, m.settings.sex, m.settings.birthYear, new Date().getFullYear(), bodyKg, oneRm))
	const NAMES: Record<Level, string> = {
		get beginner() { return t('Principiante') }, get intermediate() { return t('Intermedio') }, get advanced() { return t('Avanzato') }, get elite() { return t('Élite') },
	}
	const x = (v: number) => new Intl.NumberFormat(locale, { maximumFractionDigits: 2 }).format(v)
</script>

{#if applies}
	{#if !known}
		{#if !hintOff}
			<div class="card row" style="gap:var(--s-s)">
				<div class="grow">
					<div class="small">{t('Vuoi sapere a che livello sei? Indica sesso e anno di nascita nelle impostazioni.')}</div>
					<button class="link small" style="margin-top:var(--s-xs)" onclick={() => go('impostazioni/generale')}>{t('Apri le impostazioni')}</button>
				</div>
				<button class="icon-btn" onclick={dismiss} aria-label={t('Non mostrare più')}><Icon name="x" size={16} /></button>
			</div>
		{/if}
	{:else if bodyKg <= 0}
		<div class="card small muted">{t('Per il livello di forza serve il tuo peso corporeo: registralo nella scheda Me.')}</div>
	{:else if result}
		{@const idx = LEVELS.indexOf(result.level)}
		<div class="card">
			<div class="row between"><div class="sec-title" style="margin:0">{t('Livello di forza')}</div><span class="badge accent">{NAMES[result.level]}</span></div>
			<div class="bars" role="img" aria-label={t('Livello {0} su 4: {1}', idx + 1, NAMES[result.level])}>
				{#each LEVELS as l, i}<span class="bar" class:on={i <= idx} title={NAMES[l]}></span>{/each}
			</div>
			<div class="small muted num" style="margin-top:var(--s-s)">{t('1RM stimato {0} · {1}× il tuo peso', W(oneRm), x(result.ratio))}</div>
			{#if result.next}<div class="small muted" style="margin-top:var(--s-xs)">{t('Per diventare {0} servono circa {1} di 1RM.', NAMES[result.next.level], W(result.next.kg))}</div>{/if}
			<p class="tiny faint" style="margin-top:var(--s-s)">{t('Indicativo: soglie approssimative nostre, per sesso ed età. Non sono un giudizio.')}</p>
		</div>
	{:else if oneRm <= 0}
		<div class="card small muted">{t('Il livello di forza compare con la prima serie vera.')}</div>
	{/if}
{/if}

<style>
	.bars { display: grid; grid-template-columns: repeat(4, 1fr); gap: var(--s-xs); margin-top: var(--s-s); }
	.bar { height: var(--s-s); border-radius: var(--s-xs); background: var(--card-strong); }
	.bar.on { background: var(--accent); }
</style>
