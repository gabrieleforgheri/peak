<script lang="ts">
	import { coachReport } from '@common/coach.ts'
	import { MUSCLE_INFO, MUSCLES, type Muscle } from '@common/muscle-info.ts'
	import { W } from '../lib/fmt.ts'
	import { stagger } from '../lib/fx.ts'
	import { lang, locale, t, tn } from '../lib/i18n.ts'
	import { back, go } from '../lib/router.svelte.ts'
	import { getDigests } from '../lib/statistics.svelte.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import Icon from '../components/Icon.svelte'
	import Radar from '../components/Radar.svelte'
	import SetsBar from '../components/SetsBar.svelte'
	import Sparkline from '../components/Sparkline.svelte'

	/** Il report del programma (10.4): obiettivo della settimana, esercizi in crescita, muscoli contro la fascia consigliata, peso medio. */
	const m = $derived(getModel())
	const ds = $derived(getDigests())
	const report = $derived(coachReport(ds, { weeklyGoal: m.settings.weeklyGoal, focus: m.settings.coach?.focus ?? [] }))

	const nf = new Intl.NumberFormat(locale, { maximumFractionDigits: 1 })
	const muscleName = (mu: Muscle) => MUSCLE_INFO[mu][lang]
	const growing = $derived(report.growing.filter((p) => m.exById.has(p.exercise)))
	// il radar: i muscoli più lavorati (al massimo otto, altrimenti le scritte si sovrappongono)
	const radar = $derived([...report.muscles].sort((a, b) => b.sets - a.sets || MUSCLES.indexOf(a.muscle) - MUSCLES.indexOf(b.muscle)).slice(0, 8))
	const goalPct = $derived(report.goal.target > 0 ? Math.min(100, (report.goal.done / report.goal.target) * 100) : 0)
	const STATUS = { get below() { return t('Sotto') }, get inside() { return t('Nella fascia') }, get above() { return t('Sopra') } }
	const radarSummary = $derived(radar.map((x) => `${muscleName(x.muscle)}: ${nf.format(x.sets)}`).join('; '))
</script>

<main class="screen no-tabs" use:stagger>
	<div class="bar">
		<button class="icon-btn" onclick={() => back('allenamento/allenatore')} aria-label={t('Indietro')}><Icon name="left" /></button>
		<h1 class="small">{t('Report del programma')}</h1>
		<span style="width:40px"></span>
	</div>

	{#if !ds.length}
		<div class="empty">
			<div class="mid">{t('Ancora nessun dato')}</div>
			{t('Concludi il primo allenamento: qui vedrai l\'obiettivo, i progressi e le serie per muscolo.')}
			<div style="margin-top:var(--s-l)"><button class="btn primary" onclick={() => go('allenamento')}>{t('Vai agli allenamenti')}</button></div>
		</div>
	{:else}
		<div class="card">
			<div class="sec-label">{t('Obiettivo della settimana')}</div>
			<div class="row between goal">
				<div class="big num">{report.goal.done}<span class="of">/{report.goal.target}</span></div>
				{#if report.goal.reached}<span class="badge pos"><Icon name="check" size={14} />{t('Raggiunto')}</span>{/if}
			</div>
			<div class="small muted">{t('allenamenti da lunedì')}</div>
			<div class="meter" role="progressbar" aria-label={t('Obiettivo della settimana')} aria-valuemin="0" aria-valuemax={report.goal.target} aria-valuenow={report.goal.done}><i style:width="{goalPct}%"></i></div>
		</div>

		<div class="card">
			<div class="sec-label">{t('Peso medio')}</div>
			<div class="big num">{report.averageWeight > 0 ? W(report.averageWeight) : '—'}</div>
			<div class="small muted">{t('per ripetizione, negli ultimi 7 giorni')}</div>
		</div>

		<div class="sec-title">{t('Esercizi in crescita')}</div>
		<div class="card">
			{#if growing.length}
				<div class="small muted" style="margin-bottom:var(--s-s)">{t('Ultime 4 settimane contro le 8 prima.')}</div>
				<div class="list">
					{#each growing as p (p.exercise)}
						{@const ex = m.exById.get(p.exercise)!}
						<button class="item" onclick={() => go(`macchinari/${p.exercise}`)}>
							<span class="grow ellipsis" style="font-weight:600">{ex.name}</span>
							<Sparkline points={p.points} label={t('Andamento')} />
							<span class="badge pos">{t('In crescita')}</span>
						</button>
					{/each}
				</div>
			{:else}
				<p class="small muted center">{t('Nessun esercizio in crescita per ora: servono almeno due settimane di dati.')}</p>
			{/if}
		</div>

		<div class="sec-title">{t('Serie per muscolo, ultimi 7 giorni')}</div>
		<div class="card">
			{#if radar.length >= 3}
				<Radar axes={radar.map((x) => muscleName(x.muscle))} current={radar.map((x) => x.sets)} label={t('Serie per muscolo negli ultimi 7 giorni')} summary={radarSummary} />
			{/if}
			{#if report.muscles.length}
				<div class="list mlist">
					{#each report.muscles as x (x.muscle)}
						<div class="mrow">
							<div class="row between"><span class="ellipsis">{muscleName(x.muscle)}</span><span class="row" style="gap:var(--s-s)"><b class="num">{nf.format(x.sets)}</b><span class="badge" class:pos={x.status === 'inside'}>{STATUS[x.status]}</span></span></div>
							<SetsBar sets={x.sets} band={x.band} label={t('{0}: {1} serie, fascia consigliata {2}-{3}', muscleName(x.muscle), nf.format(x.sets), x.band[0], x.band[1])} />
						</div>
					{/each}
				</div>
				<p class="small faint legend"><i class="bandkey"></i>{t('Fascia consigliata: {0}-{1} serie a settimana', report.muscles[0]!.band[0], report.muscles[0]!.band[1])}</p>
			{:else}
				<p class="small muted center">{t('Nessuna serie negli ultimi 7 giorni.')}</p>
			{/if}
		</div>
	{/if}
	<p class="small faint note">{tn(ds.length, '1 allenamento conteggiato.', '{0} allenamenti conteggiati.')}</p>
</main>

<style>
	.sec-label { font-size: var(--fs-caption); font-weight: 700; letter-spacing: 0.08em; text-transform: uppercase; color: var(--text-2); }
	.big { font-size: var(--fs-display); font-weight: 900; letter-spacing: -0.03em; line-height: 1.15; }
	.of { font-size: var(--fs-title); color: var(--text-3); font-weight: 700; }
	.goal { margin-top: var(--s-xs); }
	.meter { height: var(--s-s); border-radius: var(--s-xs); background: var(--card-strong); overflow: hidden; margin-top: var(--s-m); }
	.meter i { display: block; height: 100%; border-radius: var(--s-xs); background: var(--accent); transition: width var(--dur-3) var(--ease-out); }
	.center { text-align: center; }
	.mlist { margin-top: var(--s-m); }
	.mrow { display: flex; flex-direction: column; gap: var(--s-xs); padding: var(--s-s) 0; }
	.mrow:first-child { padding-top: 0; }
	.mrow:last-child { padding-bottom: 0; }
	.legend { display: flex; align-items: center; gap: var(--s-s); margin-top: var(--s-m); }
	.bandkey { width: 18px; height: 10px; border-radius: 3px; background: var(--band); border: 1px dashed var(--band-edge); flex: none; }
	.note { margin: var(--s-m) var(--s-xs) 0; }
</style>
