<script lang="ts">
	import { profileMissing } from '@common/onboarding.ts'
	import { t } from '../lib/i18n.ts'
	import { back } from '../lib/router.svelte.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import Icon from '../components/Icon.svelte'
	import ProfilePage, { type ProfileStep } from '../components/ProfilePage.svelte'

	/**
	 * «Completa il profilo» (HEVY 11.8): le stesse pagine del primo avvio, solo per i dati che mancano (fissati all'apertura), con le unità
	 * davanti. Alla fine si torna a Me.
	 */
	const m = getModel()
	const ITEM_STEP = { sex: 'sex', birthYear: 'birth', height: 'height', weight: 'weight' } as const
	const pages: ProfileStep[] = ['units', ...profileMissing({ sex: m.settings.sex, birthYear: m.settings.birthYear, height: m.settings.height, hasWeight: m.bodyweights.length > 0 }).map((i) => ITEM_STEP[i])]
	let i = $state(0)
	const next = () => (i < pages.length - 1 ? (i += 1) : back('me'))
</script>

<main class="ob top" aria-label={t('Completa il profilo')}>
	<header class="ob-head ob-col">
		<button class="ob-back" onclick={() => (i > 0 ? (i -= 1) : back('me'))} aria-label={t('Indietro')}><Icon name="left" size={26} /></button>
		<div class="ob-prog" role="progressbar" aria-label={t('Passo {0} di {1}', i + 1, pages.length)} aria-valuemin="1" aria-valuemax={pages.length} aria-valuenow={i + 1} style="--p:{(i + 1) / pages.length}"><i></i></div>
		<span style="width:34px"></span>
	</header>
	<div class="ob-stage"><div class="ob-pane">
		{#key i}<ProfilePage page={pages[i]!} onnext={next} />{/key}
	</div></div>
</main>
