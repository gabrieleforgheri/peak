<script lang="ts">
	import { clock } from '../lib/fmt.ts'
	import { t } from '../lib/i18n.ts'
	import Sheet from './Sheet.svelte'
	import Stepper from './Stepper.svelte'

	/** Il recupero di un macchinario: quello generale, spento, o dei secondi precisi. */
	let { name, general, current, onpick, onclose }: {
		name: string; general: number; current: 'off' | 'default' | number; onpick: (v: 'off' | 'default' | number) => void; onclose: () => void
	} = $props()

	const PRESETS = [30, 45, 60, 90, 120, 180, 240, 300]
	let custom = $state(0)
	const start = () => (typeof current === 'number' ? current : general)
	custom = start()
</script>

<Sheet title={t('Recupero')} {onclose}>
	<div class="stack">
		<p class="small muted">{name} · {t('vale per questo macchinario.')}</p>
		<div class="chips scroll">
			<button class="chip" class:on={current === 'default'} onclick={() => { onpick('default'); onclose() }}>{t('Generale')} · {clock(general)}</button>
			<button class="chip" class:on={current === 'off'} onclick={() => { onpick('off'); onclose() }}>{t('Spento')}</button>
		</div>
		<div class="chips scroll">
			{#each PRESETS as p}<button class="chip num" class:on={current === p} onclick={() => { onpick(p); onclose() }}>{clock(p)}</button>{/each}
		</div>
		<Stepper integer bind:value={custom} step={15} min={15} max={3600} unit={t('secondi')} />
		<button class="btn primary block" onclick={() => { onpick(custom); onclose() }}>{t('Imposta')} {clock(custom)}</button>
	</div>
</Sheet>
