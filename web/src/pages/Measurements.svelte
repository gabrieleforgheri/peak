<script lang="ts">
	import { round2, toDisplay } from '@common/domain.ts'
	import { VALUE_FIELDS, lengthShown, seriesOf, weeklyTrend, type ValueField } from '@common/measurements.ts'
	import { dateLong, dateShort, toUnit, unit } from '../lib/fmt.ts'
	import { locale, t, tn } from '../lib/i18n.ts'
	import { FIELD_NAMES } from '../lib/measure-names.ts'
	import { entriesOf, photoStats, removePhotosFromAccount, setPhotosOnAccount } from '../lib/progress.ts'
	import { back } from '../lib/router.svelte.ts'
	import { setSetting } from '../lib/actions.ts'
	import { S, getModel } from '../lib/store.svelte.ts'
	import { stagger } from '../lib/fx.ts'
	import type { Bw, Meas } from '../lib/types.ts'
	import BodyWeightSheet from '../components/BodyWeightSheet.svelte'
	import Icon from '../components/Icon.svelte'
	import LineChart from '../components/LineChart.svelte'
	import MeasureSheet from '../components/MeasureSheet.svelte'
	import ProgressPhotos from '../components/ProgressPhotos.svelte'

	const LENGTH_UNITS = ['cm', 'in'] as const
	const m = $derived(getModel())
	const lu = $derived(m.settings.lengthUnit)
	type Pill = 'weight' | ValueField
	let picked = $state<Pill | null>(null)
	let sheet = $state<Meas | 'new' | null>(null)
	let weighSheet = $state<Bw | null>(null)
	let showAll = $state(false)

	// ---- una pillola per misura, solo quelle con dei dati (il peso viene da `bodyweight`) ----
	const pills = $derived<Pill[]>([
		...(m.bodyweights.length ? (['weight'] as const) : []),
		...VALUE_FIELDS.filter((f) => m.measurements.some((x) => x[f] !== undefined)),
	])
	const cur = $derived<Pill | null>(picked && pills.includes(picked) ? picked : (pills[0] ?? null))
	const nameOf = (p: Pill): string => (p === 'weight' ? t('Peso') : FIELD_NAMES[p])
	const unitOf = (p: Pill): string => (p === 'weight' || p === 'leanMass' ? unit() : p === 'bodyFat' ? '%' : lu)
	const shown = (p: Pill, v: number): number => (p === 'weight' || p === 'leanMass' ? toUnit(v) : p === 'bodyFat' ? v : lu === 'cm' ? v : lengthShown(v, lu))
	const nf = $derived(new Intl.NumberFormat(locale, { maximumFractionDigits: 1 }))
	const nfSigned = $derived(new Intl.NumberFormat(locale, { maximumFractionDigits: 1, signDisplay: 'exceptZero' }))

	const series = $derived.by((): { date: number; value: number }[] => {
		if (cur === 'weight') return m.bodyweights.map((b) => ({ date: b.dateMs, value: b.weight }))
		return cur ? seriesOf(entriesOf(), cur) : []
	})
	const points = $derived(series.map((p) => ({ y: round2(shown(cur!, p.value)), label: dateShort(p.date) })))
	// la media settimanale va accanto alle pesate (5.2)
	const trend = $derived(cur === 'weight' ? weeklyTrend(m.bodyweights.map((b) => ({ date: b.dateMs, weight: b.weight }))).map((v) => round2(toDisplay(v, m.settings.unit))) : undefined)
	const domain = $derived.by((): [number, number] => {
		const ys = [...points.map((p) => p.y), ...(trend ?? [])]
		if (!ys.length) return [0, 1]
		const lo = Math.min(...ys), hi = Math.max(...ys), pad = Math.max(0.5, (hi - lo) * 0.2)
		return [lo - pad, hi + pad]
	})
	const latest = $derived(series.at(-1))
	const change = $derived.by(() => {
		const before = series.at(-2)
		if (!latest || !before) return null
		const d = round2(shown(cur!, latest.value)) - round2(shown(cur!, before.value))
		return Math.abs(d) >= 0.05 ? d : null
	})
	const weekAvg = $derived(trend?.at(-1))

	// ---- storico: voci delle misure e pesate, dalla piu' recente ----
	type Row = { kind: 'm'; at: number; m: Meas } | { kind: 'w'; at: number; w: Bw }
	const history = $derived<Row[]>([
		...m.measurements.map((x): Row => ({ kind: 'm', at: x.dateMs, m: x })),
		...m.bodyweights.map((w): Row => ({ kind: 'w', at: w.dateMs, w })),
	].sort((a, b) => b.at - a.at))
	const visible = $derived(showAll ? history : history.slice(0, 8))
	function summary(x: Meas): string {
		const parts = VALUE_FIELDS.filter((f) => x[f] !== undefined).map((f) => `${FIELD_NAMES[f]} ${nf.format(shown(f, x[f]!))}`)
		if (!parts.length) return x.note ? x.note : t('Solo foto')
		return parts.slice(0, 3).join(' · ') + (parts.length > 3 ? ` · +${parts.length - 3}` : '')
	}

	// ---- foto sull'account ----
	async function togglePhotos(e: Event & { currentTarget: HTMLInputElement }) {
		const box = e.currentTarget
		const on = box.checked
		const st = await photoStats()
		if (on) {
			const msg = st.deviceOnly
				? tn(st.deviceOnly, 'La foto che ora è solo su questo dispositivo verrà caricata sul tuo account yG. Gli amici non le vedono mai. Continuare?', 'Le {0} foto che ora sono solo su questo dispositivo verranno caricate sul tuo account yG. Gli amici non le vedono mai. Continuare?')
				: t('Le foto dei progressi saranno salvate anche sul tuo account yG: le ritrovi sugli altri dispositivi e nel backup. Gli amici non le vedono mai. Continuare?')
			if (!confirm(msg)) { box.checked = false; return }
			setPhotosOnAccount(true)
		} else {
			setPhotosOnAccount(false)
			if (st.onAccount > 0 && confirm(tn(st.onAccount, 'Togliere dall\'account la foto già caricata? Resta su questo dispositivo.', 'Togliere dall\'account le {0} foto già caricate? Restano su questo dispositivo.'))) await removePhotosFromAccount()
		}
	}
</script>

<main class="screen no-tabs wide" use:stagger>
	<div class="bar">
		<button class="icon-btn" onclick={() => back('me')} aria-label={t('Indietro')}><Icon name="left" /></button>
		<h1 class="small">{t('Misure')}</h1>
		<button class="icon-btn" onclick={() => (sheet = 'new')} aria-label={t('Aggiungi misure')}><Icon name="plus" /></button>
	</div>

	{#if !pills.length && !m.measurements.length}
		<div class="card empty">
			<Icon name="scale" size={32} />
			<div class="mid">{t('Nessuna misura')}</div>
			<p>{t('Peso, massa grassa, circonferenze e foto: ogni voce è facoltativa e vale per un giorno.')}</p>
			<button class="btn primary" style="margin-top:var(--s-m)" onclick={() => (sheet = 'new')}><Icon name="plus" size={18} />{t('Aggiungi misure')}</button>
		</div>
	{:else}
		<div class="card">
			{#if pills.length}
				<div class="chips" role="group" aria-label={t('Misura da mostrare')}>
					{#each pills as p (p)}<button class="chip" class:on={cur === p} aria-pressed={cur === p} onclick={() => (picked = p)}>{nameOf(p)}</button>{/each}
				</div>
				{#if cur && latest}
					<div class="row" style="margin:var(--s-m) 0 var(--s-xs);align-items:baseline;flex-wrap:wrap">
						<span class="big num">{nf.format(shown(cur, latest.value))}</span><span class="mid muted">{unitOf(cur)}</span>
						{#if change !== null}<span class="badge">{nfSigned.format(change)} {unitOf(cur)}</span>{/if}
					</div>
					<div class="small muted">{dateLong(latest.date)}</div>
					{#if points.length >= 2}
						<div style="margin-top:var(--s-m)">
							<LineChart {points} {domain} {trend} label={`${nameOf(cur)}: ${nf.format(shown(cur, latest.value))} ${unitOf(cur)}`} />
						</div>
						{#if trend && weekAvg !== undefined}
							<p class="small muted" style="margin-top:var(--s-s)">
								<span class="key" aria-hidden="true"></span>{t('Media della settimana')}: <b class="num" style="color:var(--text)">{nf.format(weekAvg)} {unit()}</b>
							</p>
						{/if}
					{:else}
						<p class="small muted center" style="padding:var(--s-l) 0">{t('Servono almeno due voci per vedere l\'andamento.')}</p>
					{/if}
				{/if}
			{:else}
				<p class="small muted">{t('Compila qualche misura per vedere i grafici.')}</p>
			{/if}
		</div>

		<div class="sec-title">{t('Storico')}</div>
		<div class="card">
			<div class="list">
				{#each visible as r (r.kind + (r.kind === 'm' ? r.m.uuid : r.w.uuid))}
					{#if r.kind === 'm'}
						<button class="item" onclick={() => (sheet = r.m)} aria-label={t('Modifica voce del {0}', dateLong(r.at))}>
							<div class="grow"><div class="small muted">{dateLong(r.at)}</div><div class="line">{summary(r.m)}</div></div>
							{#if r.m.photo}<Icon name="camera" size={18} />{/if}<Icon name="right" size={18} />
						</button>
					{:else}
						<button class="item" onclick={() => (weighSheet = r.w)} aria-label={t('Modifica pesata del {0}', dateLong(r.at))}>
							<div class="grow"><div class="small muted">{dateLong(r.at)}</div><div class="line">{t('Peso')} <b class="num">{nf.format(toUnit(r.w.weight))} {unit()}</b></div></div><Icon name="right" size={18} />
						</button>
					{/if}
				{/each}
			</div>
			{#if history.length > 8}
				<button class="btn small block" style="margin-top:var(--s-m)" aria-expanded={showAll} onclick={() => (showAll = !showAll)}>{showAll ? t('Mostra meno') : t('Mostra tutto ({0})', history.length)}</button>
			{/if}
		</div>
	{/if}

	<ProgressPhotos />

	<div class="sec-title">{t('Opzioni')}</div>
	<div class="card stack">
		<div class="field"><span class="sec-title" style="margin:0 var(--s-xs) var(--s-s)">{t('Unità delle lunghezze')}</span>
			<div class="seg" role="group" aria-label={t('Unità delle lunghezze')}>
				{#each LENGTH_UNITS as u (u)}<button class:on={lu === u} aria-pressed={lu === u} onclick={() => setSetting('lengthUnit', u)}>{u}</button>{/each}
			</div>
		</div>
		<label class="row between"><span>{t('Foto anche sull\'account')}<br /><span class="small muted">{t('Di base le foto restano su questo dispositivo. Se le salvi sull\'account le ritrovi sugli altri dispositivi e nel backup. Gli amici non le vedono mai.')}</span></span>
			<input class="toggle" type="checkbox" checked={m.settings.photosOnAccount} onchange={togglePhotos} /></label>
		{#if S.photosFull}<div class="banner warn" role="alert">{t('Hai raggiunto il limite di foto sull\'account: alcune restano solo su questo dispositivo. Elimina qualche foto (anche degli esercizi) per caricarle.')}</div>{/if}
	</div>
</main>

{#if sheet}<MeasureSheet entry={sheet === 'new' ? null : sheet} onclose={() => (sheet = null)} />{/if}
{#if weighSheet}<BodyWeightSheet entry={weighSheet} onclose={() => (weighSheet = null)} />{/if}

<style>
	.line { overflow-wrap: anywhere; }
	.key { display: inline-block; width: var(--s-l); margin-right: var(--s-s); vertical-align: middle; border-top: 2px dashed var(--text); opacity: 0.75; }
	.center { text-align: center; }
</style>
