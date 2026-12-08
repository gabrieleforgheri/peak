<script lang="ts">
	import type { ManualMax } from '@common/exercise-stats.ts'
	import { onMount, type Snippet } from 'svelte'
	import { fmtFor, sideText } from '../lib/fmt.ts'
	import { exSets } from '../lib/exstats.ts'
	import { stepOf, suggestionFor, warmupFor } from '../lib/derive.ts'
	import { locale, t } from '../lib/i18n.ts'
	import { go } from '../lib/router.svelte.ts'
	import { F, getBoard, loadFriends, type BoardRow } from '../lib/social.svelte.ts'
	import type { Ex, Model } from '../lib/types.ts'
	import ExMaxes from './ExMaxes.svelte'
	import ExProgress from './ExProgress.svelte'
	import ExRecords from './ExRecords.svelte'
	import ExStrength from './ExStrength.svelte'
	import Icon from './Icon.svelte'

	/** La scheda Riepilogo: a sinistra il massimale (`top`), l'andamento e cosa fare, a destra record e ripetizioni. */
	let { ex, m, top }: { ex: Ex; m: Model; top: Snippet } = $props()
	// i pesi di questo macchinario seguono la sua unita' (kg o lb), se ne ha una
	const { W, unit } = fmtFor(() => ex)

	// la linea a un braccio è separata: dove il macchinario si fa nei due modi e c'è qualcosa a un braccio, un selettore
	let arm = $state(false)
	const hasArm = $derived(ex.limbs === 'either' && (ex.armRecords.length > 0 || ex.sets.some((s) => s.singleArm)))
	const line = $derived(hasArm && arm)
	const sets = $derived(exSets(ex, m, line))
	const manual = $derived<ManualMax[]>((line ? ex.armRecords : ex.records).filter((r) => !r.isAuto).map((r) => ({ uuid: r.uuid, date: r.date, weight: r.weight, reps: r.reps })))

	const warm = $derived(warmupFor(ex, m, line))
	const next = $derived(suggestionFor(ex, m))
	const nf = (v: number) => new Intl.NumberFormat(locale, { maximumFractionDigits: 2 }).format(v)

	// la classifica con gli amici: solo per i macchinari del catalogo, e solo se hai degli amici
	let board = $state<BoardRow[] | null>(null)
	const catalog = $derived(ex.catalog)
	onMount(() => { void loadFriends() })
	$effect(() => { const c = catalog; board = null; if (c) void getBoard(c).then((r) => { if (c === catalog) board = r }) })
</script>

<div class="blk">
	{@render top()}

	<div style="margin:var(--s-m) 0">
	{#if hasArm}
		<div class="seg" role="group" aria-label={t('Linea')} style="margin-bottom:var(--s-s)">
			<button class:on={!arm} aria-pressed={!arm} onclick={() => (arm = false)}>{sideText(ex.muscleGroup, 'two')}</button>
			<button class:on={arm} aria-pressed={arm} onclick={() => (arm = true)}>{sideText(ex.muscleGroup, 'one')}</button>
		</div>
	{/if}
	<ExProgress {ex} {sets} />
	</div>

	<ExStrength {ex} {m} {sets} {manual} />

	{#if catalog && F.friends?.friends.length && board && board.length > 1}
		<div class="card">
			<div class="sec-title" style="margin:0 0 var(--s-s)">{t('Classifica amici')}</div>
			<div class="stack" style="gap:var(--s-s)">
				{#each board as r, i (r.id)}
					<button class="row between" style="text-align:left;color:inherit;padding:var(--s-xs) 0" onclick={() => !r.you && go(`amici/${r.id}`)}>
						<span class="row" style="gap:var(--s-m)"><b class="num" style="width:var(--s-xl);color:{i === 0 ? 'var(--accent)' : 'var(--text-3)'}">{i + 1}</b><span style="font-weight:{r.you ? 800 : 600}">{r.you ? t('Tu') : '@' + r.username}</span></span>
						<span class="num"><b>{W(r.oneRm)}</b> <span class="small muted">{t('1RM')}</span></span>
					</button>
				{/each}
			</div>
			<p class="small faint" style="margin-top:var(--s-s)">{t('1RM stimato dalle serie migliori.')}</p>
		</div>
	{:else if !catalog}
		<div class="card"><p class="small muted">{t('Per la classifica con gli amici collega questo macchinario al catalogo (Modifica → Catalogo).')}</p></div>
	{/if}

	{#if next}
		<div class="card">
			<div class="sec-title" style="margin:0 0 var(--s-s)">{t('Prossima volta')}</div>
			<div class="row between"><b class="num mid">{nf(next.weight)} {unit()} × {next.reps}</b><Icon name="repeat" /></div>
			<p class="small muted">{t('Doppia progressione: sale di un passo quando tutte le serie arrivano in cima al range.')}</p>
		</div>
	{/if}

	{#if warm.length}
		<div class="card">
			<div class="sec-title" style="margin:0 0 var(--s-s)">{t('Riscaldamento')}</div>
			<div class="row between">
				{#each warm as s}
					<div style="text-align:center"><div class="num" style="font-weight:800;font-size:var(--fs-title)">{nf(s.weight)}</div><div class="small muted">{unit()} × {s.reps}</div><div class="tiny faint">{Math.round(s.percent * 100)}%</div></div>
				{/each}
			</div>
			<p class="small faint" style="margin-top:var(--s-s)">{t('Pesi sulla griglia del macchinario, a passi di {0} {1}.', nf(stepOf(ex, m)), unit())}</p>
		</div>
	{/if}
</div>

<div class="blk">
	<ExRecords {ex} {sets} {manual} />
	<ExMaxes {ex} />
</div>
