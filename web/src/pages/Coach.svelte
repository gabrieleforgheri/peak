<script lang="ts">
	import { BLOCK_WEEKS, coachBlock, coachReport, coachWeek, deloadWeek, rotate, type GeneratedProgram } from '@common/coach.ts'
	import type { CatalogEntry } from '@common/catalog.ts'
	import { saveCoachProgram, setSetting } from '../lib/actions.ts'
	import { entryName, loadCatalog } from '../lib/catalog.ts'
	import { answersOf, draftOf, ownedCatalog, settingOf } from '../lib/coach.ts'
	import { daysOf } from '../lib/derive.ts'
	import { stagger } from '../lib/fx.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { GOAL_NAMES, LEVEL_NAMES } from '../lib/programs.ts'
	import { back, go } from '../lib/router.svelte.ts'
	import { getDigests } from '../lib/statistics.svelte.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import CoachPreview from '../components/CoachPreview.svelte'
	import Icon from '../components/Icon.svelte'
	import Sheet from '../components/Sheet.svelte'

	/** L'allenatore (10.5): la settimana e il blocco, il report, lo scarico, il cambio degli esercizi secondari, le domande e gli esclusi. */
	const m = $derived(getModel())
	const coach = $derived(m.settings.coach)
	const prog = $derived(coach ? m.programs.find((p) => p.uuid === coach.program) : undefined)
	let catalog = $state.raw<CatalogEntry[] | null>(null)
	loadCatalog().then((c) => (catalog = c), () => {})

	const now = Date.now()
	const week = $derived(Math.max(0, coachWeek(coach, now) ?? 0))
	const block = $derived(coachBlock(coach, now))
	const inBlock = $derived(week % BLOCK_WEEKS)
	const deloading = $derived(deloadWeek(coach, now))
	const report = $derived(coach ? coachReport(getDigests(), { weeklyGoal: m.settings.weeklyGoal, focus: coach.focus, now }) : null)

	const excluded = $derived(m.settings.excludedExercises)
	const nameOf = (id: string) => { const e = catalog?.find((x) => x.id === id); return e ? entryName(e) : id }
	const unexclude = (id: string) => setSetting('excludedExercises', excluded.filter((x) => x !== id))

	function setDeload(on: boolean) { if (coach) setSetting('coach', { ...coach, deload: on }) }

	// il cambio degli esercizi secondari: dal blocco in corso in avanti, il primo che propone qualcosa che la scheda non ha già
	let rot = $state.raw<{ g: GeneratedProgram; block: number } | null>(null)
	let saving = $state(false)
	function rotation() {
		if (!coach || !prog || !catalog) return
		const have = new Set(daysOf(m, prog).flatMap((d) => d.items.map((i) => m.exById.get(i.exercise)?.catalog ?? '')))
		const answers = answersOf(draftOf(coach, 0), excluded), owned = ownedCatalog(m)
		for (let b = block; b < block + 8; b++) {
			const g = rotate(b, answers, catalog, owned)
			if (g.days.some((d) => d.items.some((i) => !have.has(i.catalog)))) { rot = { g, block: b }; return }
		}
		toast(t('Non ci sono altri esercizi secondari da proporre con queste risposte.'), 3200)
	}
	async function confirmRotation() {
		if (!coach || !rot || saving) return
		saving = true
		try {
			await saveCoachProgram(rot.g, { ...settingOf(draftOf(coach, 0), coach.deload), startedAt: coach.startedAt }, ` · ${t('blocco {0}', rot.block + 1)}`)
			rot = null
			toast(t('Nuova scheda salvata e in uso. La vecchia resta fra le tue.'), 3200, 'check')
		} finally { saving = false }
	}
</script>

<main class="screen no-tabs" use:stagger>
	<div class="bar">
		<button class="icon-btn" onclick={() => back('allenamento')} aria-label={t('Indietro')}><Icon name="left" /></button>
		<h1 class="small">{t('Allenatore')}</h1>
		<span style="width:40px"></span>
	</div>

	{#if !coach}
		<div class="card intro">
			<b class="mid">{t('Un programma su misura')}</b>
			<p class="small muted">{t('Rispondi a poche domande: Peak costruisce giorni, esercizi e serie per te. Non è intelligenza artificiale, solo regole scritte, e puoi cambiare tutto dopo.')}</p>
			<button class="btn primary block" onclick={() => go('allenamento/allenatore/domande')}>{t('Inizia')}</button>
		</div>
	{:else if !prog}
		<div class="banner warn stack-col">
			<div><b>{t('La scheda dell\'allenatore non c\'è più.')}</b> {t('L\'hai eliminata o cancellata: le settimane non si possono più contare. Le tue risposte restano.')}</div>
			<button class="btn primary block" onclick={() => go('allenamento/allenatore/domande/rifai')}>{t('Fai un nuovo programma')}</button>
		</div>
	{:else}
		<div class="card week">
			<div class="row between">
				<span class="sec-label">{t('Settimana')}</span>
				{#if deloading}<span class="badge accent">{t('Scarico')}</span>{/if}
			</div>
			<div class="big num">{week + 1}</div>
			<div class="small muted">{t('Blocco {0}, settimana {1} di {2}', block + 1, inBlock + 1, BLOCK_WEEKS)}</div>
			<div class="segs" role="img" aria-label={t('Settimana {0} di {1} del blocco', inBlock + 1, BLOCK_WEEKS)}>
				{#each Array(BLOCK_WEEKS) as _, i}<i class:done={i < inBlock} class:cur={i === inBlock} class:dl={coach.deload && i === BLOCK_WEEKS - 1}></i>{/each}
			</div>
			<div class="small muted prog"><b class="ellipsis">{prog.name}</b> · {LEVEL_NAMES[coach.level]} · {GOAL_NAMES[coach.goal]}</div>
		</div>

		<button class="card link-card" onclick={() => go('allenamento/allenatore/report')}>
			<span class="grow">
				<b>{t('Report del programma')}</b>
				{#if report}<span class="small muted block">{t('Questa settimana {0} di {1} allenamenti', report.goal.done, report.goal.target)}</span>{/if}
			</span>
			<Icon name="right" size={20} />
		</button>

		<label class="card toggle-card">
			<span class="grow">
				<b>{t('Settimana di scarico')}</b>
				<span class="small muted block">{t('Ogni sesta settimana i pesi previsti scendono del 40 per cento, per recuperare.')}</span>
			</span>
			<input class="toggle" type="checkbox" role="switch" checked={coach.deload} onchange={(e) => setDeload(e.currentTarget.checked)} />
		</label>

		<button class="btn block" style="margin-top:var(--s-m)" onclick={rotation} disabled={!catalog}><Icon name="repeat" size={18} />{t('Cambia gli esercizi secondari')}</button>
		<p class="small faint note">{t('Gli esercizi principali restano. La scheda nuova si aggiunge, la vecchia la tieni.')}</p>
	{/if}

	{#if coach}
		<button class="btn block" style="margin-top:var(--s-m)" onclick={() => go('allenamento/allenatore/domande/rifai')}><Icon name="edit" size={18} />{t('Rifai le domande')}</button>
	{/if}

	<div class="sec-title">{t('Non proporre più')}</div>
	{#if excluded.length}
		<div class="card list">
			{#each excluded as id (id)}
				<div class="item">
					<span class="grow ellipsis">{nameOf(id)}</span>
					<button class="btn small" onclick={() => unexclude(id)} aria-label={t('Rimuovi {0} dall\'elenco', nameOf(id))}>{t('Rimuovi')}</button>
				</div>
			{/each}
		</div>
		<p class="small faint note">{tn(excluded.length, '1 esercizio escluso.', '{0} esercizi esclusi.')} {t('Se lo rimuovi, l\'allenatore può proporlo di nuovo.')}</p>
	{:else}
		<div class="card"><p class="small muted">{t('Nessuno: l\'allenatore può proporre tutto il catalogo.')}</p></div>
	{/if}
</main>

{#if rot}
	<Sheet title={t('Esercizi secondari nuovi')} onclose={() => (rot = null)}>
		<div class="rot">
			<CoachPreview g={rot.g} catalog={catalog!} />
		</div>
		<div class="stack" style="margin-top:var(--s-l)">
			<button class="btn primary block" onclick={confirmRotation} disabled={saving}>{t('Salva come nuova scheda')}</button>
			<button class="btn block" onclick={() => (rot = null)}>{t('Annulla')}</button>
		</div>
	</Sheet>
{/if}

<style>
	.intro { display: flex; flex-direction: column; gap: var(--s-m); }
	.stack-col { flex-direction: column; align-items: stretch; }
	.week { display: flex; flex-direction: column; gap: var(--s-xs); }
	.sec-label { font-size: var(--fs-caption); font-weight: 700; letter-spacing: 0.08em; text-transform: uppercase; color: var(--text-2); }
	.big { font-size: var(--fs-display); font-weight: 900; letter-spacing: -0.03em; line-height: 1.1; }
	.segs { display: flex; gap: var(--s-xs); margin-top: var(--s-s); }
	.segs i { flex: 1; height: var(--s-s); border-radius: var(--s-xs); background: var(--card-strong); }
	.segs i.done { background: rgba(var(--accent-rgb), 0.45); }
	.segs i.cur { background: var(--accent); }
	.segs i.dl { box-shadow: inset 0 0 0 1px var(--text-3); }
	.prog { margin-top: var(--s-s); display: flex; gap: var(--s-xs); min-width: 0; }
	.prog b { min-width: 0; color: var(--text); }
	.block { display: block; }
	.link-card, .toggle-card { display: flex; align-items: center; gap: var(--s-m); width: 100%; margin-top: var(--s-m); text-align: left; color: inherit; }
	.note { margin: var(--s-s) var(--s-xs) 0; }
	.rot { margin-bottom: var(--s-s); }
</style>
