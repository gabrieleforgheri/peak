<script lang="ts">
	import { t } from '../lib/i18n.ts'
	import { back } from '../lib/router.svelte.ts'
	import { stagger } from '../lib/fx.ts'
	import BodyWeightCard from '../components/BodyWeightCard.svelte'
	import Icon from '../components/Icon.svelte'

	// Misure: per ora c'è il peso corporeo (spostato qui da «Me»); circonferenze e massa grassa arrivano con la fase 5.
</script>

<main class="screen no-tabs wide" use:stagger>
	<div class="bar">
		<button class="icon-btn" onclick={() => back('me')} aria-label={t('Indietro')}><Icon name="left" /></button>
		<h1 class="small">{t('Misure')}</h1>
		<span style="width:40px"></span>
	</div>
	<BodyWeightCard />
</main>
