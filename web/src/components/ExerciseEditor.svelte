<script lang="ts">
	import { GLYPHS, MUSCLE_GROUPS, type GlyphName, type MuscleGroup } from '@common/docs.ts'
	import type { Muscle, View } from '@common/muscle-info.ts'
	import { GLYPH_TITLES, glyphOf } from '@common/glyph.ts'
	import { LIMBS, PhotoFraming, defaultBarWeightFor, defaultLimbs, guessPlateLoaded, round2, type Limbs } from '@common/domain.ts'
	import { EQUIPMENT, type Equipment } from '@common/docs.ts'
	import { MUSCLE_INFO } from '@common/muscle-info.ts'
	import { withPrimary, withSecondary } from '@common/muscles.ts'
	import { deleteExercise, duplicateExercise, saveExercise, setSetting } from '../lib/actions.ts'
	import { EQUIPMENT_NAMES } from '../lib/filters.ts'
	import { BASE_MEASURE, MEASURE_CHOICES, MEASURE_INFO, type MeasureChoice } from '../lib/measures.ts'
	import { go } from '../lib/router.svelte.ts'
	import { GROUP_NAMES, fromUnit, sideText, toUnit, unit } from '../lib/fmt.ts'
	import { t } from '../lib/i18n.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import { photoUrl, preparePhoto } from '../lib/photo.ts'
	import type { CatalogEntry } from '@common/catalog.ts'
	import { catalogDefaults, entryName, loadCatalog } from '../lib/catalog.ts'
	import CatalogPicker from './CatalogPicker.svelte'
	import Glyph from './Glyph.svelte'
	import MuscleFigure from './MuscleFigure.svelte'
	import Icon from './Icon.svelte'
	import Sheet from './Sheet.svelte'
	import Stepper from './Stepper.svelte'
	import Tip from './Tip.svelte'

	/** `stats`: nel catalogo, accanto agli esercizi che hai già, l'icona che apre la loro pagina (solo dove andarsene non perde nulla). */
	let { id = null, name: startName = '', stats = false, onclose, onsaved, ondeleted }: {
		id?: string | null; name?: string; stats?: boolean; onclose: () => void; onsaved?: (id: string) => void; ondeleted?: () => void
	} = $props()

	const m = getModel()
	const existing = id ? m.exById.get(id) : undefined
	let name = $state(existing?.name ?? startName)
	let group = $state<MuscleGroup>(existing?.muscleGroup ?? 'petto')
	let notes = $state(existing?.notes ?? '')
	let step = $state(existing?.incrementStep ?? 2.5)
	let barWeight = $state(toUnit(existing?.barWeight ?? defaultBarWeightFor(existing?.glyphName ?? existing?.glyph ?? '', existing?.name ?? '')))
	let weightDisplay = $state<'absolute' | 'relative'>(existing?.weightDisplay ?? 'absolute')
	let plateLoaded = $state(existing ? existing.plateLoaded : guessPlateLoaded('', startName))
	let perSide = $state(existing?.perSide ?? false)
	let glyph = $state<'' | GlyphName>(existing?.glyph ?? '')
	let photo = $state(existing?.photo ?? '')
	let offset = $state(existing?.photoOffset ?? 0)
	// come si fa: finché non si tocca, quello di base (dal catalogo o dal nome); un macchinario già salvato parte dal suo
	let pickedLimbs = $state<Limbs | null>(existing?.limbs ?? null)
	let rest = $state(existing?.restSeconds ?? 0)
	let archived = $state(existing?.isArchived ?? false)
	// i muscoli di un macchinario personalizzato: si tocca la figura. Collegato, valgono quelli della voce del catalogo
	// il primo muscolo è il principale, gli altri sono secondari; l'ordine di un esercizio già salvato resta com'è finché non tocchi la figura
	let muscles = $state<Muscle[]>(existing?.muscles ?? [])
	let muscleMode = $state<'primary' | 'secondary'>('primary')
	// come si misura una serie (assente nel documento = peso e ripetizioni) e l'attrezzo (solo per i personalizzati)
	let measure = $state<MeasureChoice>(existing?.measure ?? BASE_MEASURE)
	let equipment = $state<'' | Equipment>(existing?.equipment ?? '')
	let view = $state<'' | View>(existing?.view ?? '')
	let hidden = $state(existing?.hidden ?? false)
	// creato a mano di proposito: non gli si ricorda di collegarlo al catalogo
	let own = $state(existing?.custom ?? false)

	// il catalogo: un macchinario nuovo parte dalla ricerca; uno esistente può essere (ri)collegato
	let catalog = $state(existing?.catalog ?? '')
	let picking = $state<'new' | 'link' | null>(id ? null : 'new')
	// creazione passo per passo: tornando indietro dal passo 3 il catalogo riparte dal gruppo già scelto
	let chosenOnce = $state(false)
	let tipDone = $state(false)
	const tipsOn = $derived(!m.settings.machineTipsSeen && m.exercises.length === 0 && !tipDone)
	let linked = $state<CatalogEntry | null>(null)
	$effect(() => { const c = catalog; if (!c) { linked = null; return } void loadCatalog().then((l) => { if (catalog === c) linked = l.find((e) => e.id === c) ?? null }) })

	function chosen(e: CatalogEntry | null, g: MuscleGroup, typed = '') {
		const wasNew = picking === 'new'
		picking = null
		chosenOnce = true
		const wasLinked = !!catalog
		catalog = e?.id ?? ''
		if (!e) {
			if (wasNew) {
				group = g; own = true
				// tornato indietro da una voce del catalogo: via quello che aveva messo
				if (wasLinked) { name = startName; notes = ''; step = 2.5; barWeight = 0; plateLoaded = guessPlateLoaded('', startName) }
				// cercato e non trovato: quello che hai scritto è già il nome
				if (!name.trim() && typed) { name = typed; plateLoaded = guessPlateLoaded('', typed) }
			}
			return
		}
		if (wasNew) {
			own = false; muscles = []; glyph = ''; pickedLimbs = null
			// precompila: il nome si può cambiare subito con uno familiare
			const d = catalogDefaults(e, m.settings.unit)
			name = startName.trim() || d.name; group = d.group; step = d.step; notes = d.notes
			barWeight = toUnit(d.barWeight)
			plateLoaded = d.plateLoaded
			measure = e.measure ?? BASE_MEASURE
		}
	}

	// collegato: l'icona del suo attrezzo; personalizzato: quella che scegli, o nessuna
	const shown = $derived(glyphOf({ glyph, catalog }, linked?.glyph))
	let src = $state('')
	let aspect = $state(1)
	$effect(() => { const s = photo; src = ''; if (s) photoUrl(s).then((u) => { if (photo === s) src = u }) })

	async function pick(e: Event) {
		const file = (e.target as HTMLInputElement).files?.[0]
		;(e.target as HTMLInputElement).value = ''
		if (!file) return
		photo = await preparePhoto(file)
		offset = 0
	}

	// l'inquadratura si regola trascinando l'anteprima, sull'asse che sborda
	let drag: { x: number; y: number; off: number } | null = null
	function down(e: PointerEvent) { drag = { x: e.clientX, y: e.clientY, off: offset }; (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId) }
	function move(e: PointerEvent) {
		if (!drag) return
		const pts = PhotoFraming.isVertical(aspect) ? e.clientY - drag.y : e.clientX - drag.x
		offset = Math.max(-1, Math.min(1, drag.off + PhotoFraming.normalizedDelta(pts, aspect, 200)))
	}

	function tapMuscle(m: Muscle) {
		muscles = muscleMode === 'primary' ? withPrimary(muscles, m) : withSecondary(muscles, m)
	}
	const muscleName = (m: Muscle) => t(MUSCLE_INFO[m].it)
	// con delle serie o dei massimali, cambiare il tipo di misura cambia come si leggono: lo si dice, e prima di salvare si chiede
	const measureNow = $derived(measure === BASE_MEASURE ? undefined : measure)
	const measureChanged = $derived(!!existing && measureNow !== existing.measure)
	const hasData = $derived(!!existing && (existing.sets.length > 0 || existing.records.length > 0))
	const measureWarning = t('Cambiando il tipo di misura, i record di questo esercizio vengono ricalcolati con il nuovo tipo. Le serie già fatte restano come sono: nessuna viene cancellata né modificata.')
	function flipView() {
		view = (view || 'front') === 'front' ? 'back' : 'front'
	}

	const limbs = $derived<Limbs>(group === 'core' ? 'both' : pickedLimbs ?? defaultLimbs({ catalog, name, muscleGroup: group }))
	const limbsLabel = (l: Limbs) => l === 'both' ? t('Insieme') : l === 'one' ? sideText(group, 'long') : t('A scelta')
	const limbsHint = $derived(limbs === 'both' ? t('Insieme: si usano sempre tutti e due gli arti.')
		: limbs === 'one' ? t('{0}: si lavora sempre un arto alla volta, il peso è quello sull\'attrezzo.', sideText(group, 'long'))
		: t('A scelta: sulla serie scegli 2 o 1.'))
	const valid = $derived(name.trim().length > 0)
	function save() {
		if (!valid) return
		if (measureChanged && hasData && !confirm(measureWarning)) return
		const uuid = saveExercise(id, {
			name: name.trim(), muscleGroup: group, notes, incrementStep: step, isArchived: archived, glyph, photo,
			photoOffset: Math.round(offset * 1000) / 1000, isUnilateral: limbs === 'one', limbs, restSeconds: rest,
			catalog, hidden, custom: !catalog && own, muscles, view,
			barWeight: round2(fromUnit(Math.max(0, barWeight))),
			weightDisplay, plateLoaded, perSide,
			// il tipo di misura c'è sempre (anche assente = peso e ripetizioni): chi lo sceglie qui lo decide. L'attrezzo solo se non è del catalogo
			measure: measureNow, ...(!catalog && equipment ? { equipment } : {}),
		})
		if (!id) setSetting('machineTipsSeen', true) // ha creato un macchinario: i suggerimenti hanno fatto il loro
		onsaved?.(uuid)
		onclose()
	}
	async function dup() {
		if (!id) return
		const copy = await duplicateExercise(id, (n) => t('{0} (copia)', n))
		if (!copy) return
		onclose()
		go(`macchinari/${copy}`)
	}
	function del() {
		if (!id || !confirm(t('Eliminare questo macchinario? I suoi massimali vanno persi; le serie restano negli allenamenti.'))) return
		deleteExercise(id)
		ondeleted?.()
		onclose()
	}
</script>

{#snippet nameField()}
		<label class="field"><span>{t('Nome')}</span><input class="input" bind:value={name} placeholder={t('es. Chest Press')} maxlength="80" /></label>
{/snippet}

{#snippet catalogField()}
		<div class="field">
			<span class="sec-title" style="margin:0 4px 6px">{t('Catalogo')}</span>
			<div class="row card">
				<div class="grow">{#if catalog}<b>{linked ? entryName(linked) : catalog}</b>{:else}<span class="muted">{t('Non collegato: resta fuori dalle classifiche.')}</span>{/if}</div>
				<button class="btn small" onclick={() => (picking = 'link')}>{catalog ? t('Cambia') : t('Collega')}</button>
			</div>
		</div>
{/snippet}

{#snippet imageField()}
		<div class="field">
			<span class="sec-title" style="margin:0 4px 6px">{t('Immagine')}</span>
			<div class="row" style="align-items:flex-start">
				<div style="width:200px;height:200px;border-radius:18px;overflow:hidden;flex:none;position:relative;touch-action:none;background:color-mix(in srgb, var(--{group}) 20%, transparent);color:var(--{group});display:grid;place-items:center"
					onpointerdown={down} onpointermove={move} onpointerup={() => (drag = null)} onpointercancel={() => (drag = null)} role="presentation">
					{#if photo && src}
						<img {src} alt="" draggable="false" onload={(e) => { const i = e.currentTarget as HTMLImageElement; aspect = i.naturalWidth / i.naturalHeight }}
							style="width:100%;height:100%;object-fit:cover;object-position:{50 - offset * 50}% {50 - offset * 50}%" />
					{:else if shown}
						<div style="width:60%;height:60%"><Glyph name={shown} /></div>
					{/if}
				</div>
				<div class="stack" style="flex:1;gap:8px">
					<label class="btn small block" style="cursor:pointer"><Icon name="camera" size={18} />{t('Scatta')}<input type="file" accept="image/*" capture="environment" hidden onchange={pick} /></label>
					<label class="btn small block" style="cursor:pointer"><Icon name="upload" size={18} />{t('Dalla libreria')}<input type="file" accept="image/*" hidden onchange={pick} /></label>
					{#if photo}
						<button class="btn small block" onclick={() => (offset = 0)}>{t('Centra')}</button>
						<button class="btn small danger block" onclick={() => { photo = ''; offset = 0 }}>{t('Rimuovi')}</button>
						<p class="faint tiny">{t('Trascina l\'anteprima per inquadrare.')}</p>
					{/if}
				</div>
			</div>
		</div>
{/snippet}

{#snippet musclesField()}
		<div class="field">
			<span class="sec-title" style="margin:0 4px 6px">{t('Muscoli')}</span>
			{#if catalog}
				<p class="muted small" style="margin:0 4px 8px">{t('Sono quelli dell\'attrezzo del catalogo.')}</p>
				<div style="max-width:200px"><MuscleFigure muscles={linked?.muscles ?? []} view={linked?.view ?? ''} split /></div>
			{:else}
				<div class="seg" role="group" aria-label={t('Muscoli')} style="margin-bottom:var(--s-s)">
					<button class:on={muscleMode === 'primary'} aria-pressed={muscleMode === 'primary'} onclick={() => (muscleMode = 'primary')}>{t('Principale')}</button>
					<button class:on={muscleMode === 'secondary'} aria-pressed={muscleMode === 'secondary'} onclick={() => (muscleMode = 'secondary')}>{t('Secondari')}</button>
				</div>
				<p class="muted small" style="margin:0 4px 8px">{muscleMode === 'primary' ? t('Tocca il muscolo che lavora di più: uno solo.') : t('Tocca gli altri muscoli che lavorano.')}</p>
				<div style="max-width:220px"><MuscleFigure {muscles} view={view || 'front'} zoom={false} split ontap={tapMuscle} /></div>
				<p class="small" style="margin:var(--s-s) 4px 0"><b>{t('Principale')}:</b> {muscles[0] ? muscleName(muscles[0]) : t('nessuno')}<br /><b>{t('Secondari')}:</b> {muscles.length > 1 ? muscles.slice(1).map(muscleName).join(', ') : t('nessuno')}</p>
				<button class="chip" style="margin:8px 4px 0" onclick={flipView}>{(view || 'front') === 'front' ? t('Vedi di schiena') : t('Vedi di fronte')}</button>
			{/if}
		</div>
{/snippet}

{#snippet measureField()}
		<div class="field">
			<span class="sec-title" style="margin:0 4px 6px">{t('Tipo di misura')}</span>
			<div class="card list" role="radiogroup" aria-label={t('Tipo di misura')}>
				{#each MEASURE_CHOICES as c (c)}
					<button class="item" role="radio" aria-checked={measure === c} onclick={() => (measure = c)}>
						<div class="grow"><b>{MEASURE_INFO[c].name}</b><div class="small muted">{MEASURE_INFO[c].example}</div></div>
						{#if measure === c}<span style="color:var(--accent)"><Icon name="check" size={20} /></span>{/if}
					</button>
				{/each}
			</div>
			{#if measureChanged && hasData}<div class="banner warn" style="margin:var(--s-s) 0 0" role="status">{measureWarning}</div>{/if}
		</div>
{/snippet}

{#snippet equipmentField()}
		<label class="field"><span>{t('Attrezzo')}</span>
			<select class="select" bind:value={equipment}>
				<option value="">{t('Non indicato')}</option>
				{#each EQUIPMENT as e}<option value={e}>{EQUIPMENT_NAMES[e]}</option>{/each}
			</select>
		</label>
{/snippet}

{#snippet glyphField()}
		<div class="field">
			<span class="sec-title" style="margin:0 4px 6px">{t('Pittogramma')}</span>
			{#if catalog}
				<p class="muted small" style="margin:0 4px">{t('È quello dell\'attrezzo del catalogo.')}</p>
			{:else}
			<div class="chips">
				<button class="chip" class:on={glyph === ''} onclick={() => (glyph = '')}>{t('Nessuno')}</button>
				{#each GLYPHS as g}
					<button class="chip" class:on={glyph === g} onclick={() => (glyph = g)} title={t(GLYPH_TITLES[g])} aria-label={t(GLYPH_TITLES[g])} style="padding:0 10px">
						<span style="width:24px;height:24px;display:inline-block;vertical-align:middle"><Glyph name={g} /></span>
					</button>
				{/each}
			</div>
			{/if}
		</div>
{/snippet}

{#snippet groupField()}
		<div class="field">
			<span class="sec-title" style="margin:0 4px 6px">{t('Gruppo muscolare')}</span>
			<div class="tiles">
				{#each MUSCLE_GROUPS as g}
					<button class="chip" class:on={group === g} onclick={() => (group = g)} style="min-height:44px;border-radius:14px">{GROUP_NAMES[g]}</button>
				{/each}
			</div>
		</div>
{/snippet}

{#snippet stepField()}
		<div class="field">
			<span class="sec-title" style="margin:0 4px 6px">{t('Incremento del carico')}</span>
			<Stepper compact bind:value={step} step={0.25} min={0.25} max={50} unit="kg" />
		</div>
{/snippet}

{#snippet moreFields()}
		{#if !catalog}{@render equipmentField()}{/if}

		<div class="field">
			<span class="sec-title" style="margin:0 4px 6px">{t('Peso della sbarra')}</span>
			<Stepper compact bind:value={barWeight} step={unit() === 'kg' ? 1 : 2.5} min={0} max={unit() === 'kg' ? 60 : 135} unit={unit()} />
			<div class="chips" style="margin-top:8px">
				{#each (unit() === 'kg' ? [0, 10, 15, 20] : [0, 25, 35, 45]) as p}
					<button class="chip" class:on={Math.abs(barWeight - p) < 0.1} onclick={() => (barWeight = p)}>
						{p === 0 ? t('Nessuna (0)') : `${p} ${unit()}`}
					</button>
				{/each}
			</div>
			<p class="muted small" style="margin:6px 4px 0">
				{barWeight > 0 ? t('Inclusa nel calcolo del carico totale e dei dischi.') : t('Nessuna sbarra: il carico inserito è solo dei dischi o del macchinario.')}
			</p>
		</div>

		{#if barWeight <= 0}
			<div class="field">
				<label class="row between card"><span>{t('Carico a dischi')}</span><input class="toggle" type="checkbox" bind:checked={plateLoaded} /></label>
				<p class="muted small" style="margin:6px 4px 0">{t('Calcolatore dischi senza sbarra (es. macchinari plate loaded).')}</p>
			</div>
		{/if}

		<div class="field">
			<label class="row between card"><span>{t('Peso inserito per lato')}</span><input class="toggle" type="checkbox" bind:checked={perSide} /></label>
			<p class="muted small" style="margin:6px 4px 0">{t('Inserisci il peso di un lato: il totale è il doppio (più la sbarra).')}</p>
		</div>

		{#if barWeight > 0 && !perSide}
			<div class="field">
				<span class="sec-title" style="margin:0 4px 6px">{t('Visualizzazione del carico')}</span>
				<div class="seg">
					<button class:on={weightDisplay === 'absolute'} onclick={() => (weightDisplay = 'absolute')}>{t('Assoluto (totale)')}</button>
					<button class:on={weightDisplay === 'relative'} onclick={() => (weightDisplay = 'relative')}>{t('Relativo (dischi)')}</button>
				</div>
				<p class="muted small" style="margin:6px 4px 0">
					{weightDisplay === 'relative'
						? t('Nelle serie inserisci e visualizzi solo i dischi. Per classifiche e massimali vale sempre il totale con la sbarra.')
						: t('Mostra il carico totale sollevato, compreso il peso della sbarra.')}
				</p>
			</div>
		{/if}

		{#if group !== 'core'}
		<div class="field">
			<span class="sec-title" style="margin:0 4px 6px">{t('Come si fa')}</span>
			<div class="seg">{#each LIMBS as l (l)}<button class:on={limbs === l} onclick={() => (pickedLimbs = l)}>{limbsLabel(l)}</button>{/each}</div>
			<p class="muted small" style="margin:6px 4px 0">{limbsHint}</p>
		</div>
		{/if}

		{#if m.settings.restTimerEnabled}
			<div class="field">
				<span class="sec-title" style="margin:0 4px 6px">{t('Recupero')}</span>
				<Stepper integer bind:value={rest} step={15} min={0} max={600} unit={rest === 0 ? t('Come le impostazioni') : t('secondi')} />
			</div>
		{/if}

		<label class="field"><span>{t('Note')}</span><textarea class="textarea" bind:value={notes} maxlength="2000"></textarea></label>

		{#if !catalog}<label class="row between card"><span>{t('Macchinario mio, non è nel catalogo')}</span><input class="toggle" type="checkbox" bind:checked={own} /></label>{/if}
		<label class="row between card"><span>{t('Nascondi agli amici')}</span><input class="toggle" type="checkbox" bind:checked={hidden} /></label>
{/snippet}

{#snippet archiveFields()}
		{#if id}
			<button class="btn block" onclick={dup}><Icon name="plus" size={18} />{t('Duplica esercizio')}</button>
			<p class="muted small" style="margin:calc(var(--s-xs) * -1) 4px 0">{t('Una copia con le stesse impostazioni, senza serie, massimali né storia.')}</p>
			<label class="row between card"><span>{t('Archiviato')}</span><input class="toggle" type="checkbox" bind:checked={archived} /></label>
			<button class="btn danger block" onclick={del}><Icon name="trash" size={18} />{t('Elimina macchinario')}</button>
		{/if}
{/snippet}

{#if picking}
	<CatalogPicker {stats} title={picking === 'new' ? t('Nuovo macchinario') : t('Collega al catalogo')} custom={picking === 'new'} group={picking === 'link' || chosenOnce ? group : null} wizard={picking === 'new'} onpick={chosen} onclose={() => { if (picking === 'new') onclose(); picking = null }} />
{:else if !id}
<!-- Creazione passo per passo: 1-2 sono il catalogo (gruppo, lista), questo è il 3; il salvataggio è lo stesso `save()` -->
<Sheet title={t('Nuovo macchinario')} {onclose}>
	{#snippet action()}<button class="btn primary small" onclick={save} disabled={!valid}>{t('Aggiungi')}</button>{/snippet}
	<div class="stack">
		<div class="row between">
			<button class="chip" onclick={() => (picking = 'new')}><Icon name="left" size={16} />{t('Indietro')}</button>
			<span class="muted small">{t('Passo 3 di 3')}</span>
		</div>
		{@render nameField()}
		{#if !catalog}{@render musclesField()}{/if}
		{@render measureField()}
		<div class="stack" data-tour="tip-step">
			{@render stepField()}
			<details class="more">
				<summary><span class="grow"><b>{t('Altro')}</b><span class="muted small">{t('Attrezzo, sbarra, dischi, foto, recupero, note')}</span></span><Icon name="right" size={18} /></summary>
				<div class="stack" style="margin-top:14px">
					{#if catalog}{@render musclesField()}{/if}
					{@render imageField()}
					{@render glyphField()}
					{@render moreFields()}
				</div>
			</details>
		</div>
	</div>
	{#if tipsOn}
		<Tip target='[data-tour="tip-step"]' title={t('Incremento e Altro')} text={t('L\'incremento è il salto dei pulsanti + e −. Sotto «Altro» ci sono sbarra, dischi, foto e note: puoi lasciarli a dopo.')} last onnext={() => (tipDone = true)} />
	{/if}
</Sheet>
{:else}
<Sheet title={t('Modifica macchinario')} {onclose}>
	{#snippet action()}<button class="btn primary small" onclick={save} disabled={!valid}>{t('Salva')}</button>{/snippet}
	<div class="stack">
		{@render nameField()}
		{@render catalogField()}
		{@render imageField()}
		{@render musclesField()}
		{@render glyphField()}
		{@render measureField()}
		{@render groupField()}
		{@render stepField()}
		{@render moreFields()}
		{@render archiveFields()}
	</div>
</Sheet>
{/if}

<style>
	summary { cursor: pointer; display: flex; align-items: center; gap: 8px; padding: 4px; list-style: none; }
	summary::-webkit-details-marker { display: none; }
	summary > .grow { flex: 1; display: flex; flex-direction: column; gap: 2px; }
	summary > :global(svg) { color: var(--text-3); transition: transform .15s ease; }
	details[open] > summary > :global(svg) { transform: rotate(90deg); }
</style>
