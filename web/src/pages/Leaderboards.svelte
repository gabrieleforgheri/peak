<script lang="ts">
	import { onMount } from 'svelte'
	import { entryName, loadCatalog } from '../lib/catalog.ts'
	import { W, barFraction } from '../lib/fmt.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { back, go } from '../lib/router.svelte.ts'
	import { F, PERIODS, getBoard, getBoards, loadFriends, type BoardItem, type BoardRowW } from '../lib/social.svelte.ts'
	import { stagger } from '../lib/fx.ts'
	import Icon from '../components/Icon.svelte'

	/** Le classifiche per esercizio fra te e i tuoi amici: il periodo a scelta, l'elenco degli esercizi, e per ognuno chi è in testa. */
	let days = $state<number>(30)
	let items = $state<BoardItem[] | null>(null)
	let names = $state(new Map<string, string>())
	let open = $state('')
	let board = $state<BoardRowW[] | null>(null)
	const LABEL: Record<number, () => string> = { 7: () => t('7 giorni'), 30: () => t('30 giorni'), 90: () => t('90 giorni'), 365: () => t('1 anno'), 0: () => t('Sempre') }

	onMount(() => {
		void loadFriends()
		void loadCatalog().then((c) => (names = new Map(c.map((e) => [e.id, entryName(e)]))))
	})
	// il periodo cambia l'elenco e, se uno è aperto, la sua classifica
	$effect(() => {
		const d = days
		items = null
		void getBoards(d).then((r) => { if (d === days) items = r ?? [] })
	})
	$effect(() => {
		const d = days, c = open
		board = null
		if (c) void getBoard(c, d).then((r) => { if (d === days && c === open) board = r ?? [] })
	})
	const top = $derived(Math.max(1, ...(board ?? []).map((r) => r.oneRm)))
	const toggle = (c: string) => (open = open === c ? '' : c)
	// il record si apre sull'allenamento da cui viene, se lo vedi; altrimenti sul profilo
	const target = (r: BoardRowW) => (r.workout ? `amici/${r.id}/allenamenti/${r.workout}` : r.you ? '' : `amici/${r.id}`)
</script>

<main class="screen no-tabs wide" use:stagger={items}>
	<div class="bar">
		<button class="icon-btn" onclick={() => back('amici')} aria-label={t('Indietro')}><Icon name="left" /></button>
		<h1 class="small">{t('Classifiche')}</h1>
		<span style="width:40px"></span>
	</div>
	<div class="chips scroll">{#each PERIODS as p}<button class="chip" class:on={days === p} onclick={() => (days = p)}>{LABEL[p]!()}</button>{/each}</div>

	{#if items === null}
		<div class="empty">…</div>
	{:else if !(F.friends?.friends.length)}
		<div class="empty">{t('Aggiungi un amico per fare le classifiche.')}</div>
	{:else if !items.length}
		<div class="empty">{t('Nessun risultato in questo periodo.')}</div>
	{:else}
		<div class="card list">
			{#each items as x (x.catalog)}
				<button class="item" onclick={() => toggle(x.catalog)} aria-expanded={open === x.catalog}>
					<div class="grow ellipsis"><b>{names.get(x.catalog) ?? x.name}</b></div>
					<span class="small muted num">{tn(x.participants, '1 persona', '{0} persone')}{x.me ? '' : ' · ' + t('non ci sei')}</span>
					<span class="chev" class:open={open === x.catalog}><Icon name="right" size={18} /></span>
				</button>
				{#if open === x.catalog}
					<div class="board">
						{#if !board}<div class="empty">…</div>
						{:else}
							{#each board as r, i (r.id)}
								{@const to = target(r)}
								<button class="brow" disabled={!to} onclick={() => to && go(to)}>
									<div class="row between">
										<span class="row" style="gap:10px"><b class="num rk" class:first={i === 0}>{i + 1}</b><span style="font-weight:{r.you ? 800 : 600}">{r.you ? t('Tu') : '@' + r.username}</span></span>
										<span class="row" style="gap:6px"><span class="num"><b>{W(r.oneRm)}</b> <span class="small muted">{W(r.weight)} × {r.reps}</span></span>{#if r.workout}<Icon name="right" size={16} />{/if}</span>
									</div>
									<div class="hbar" style="margin-top:6px"><div style="width:{barFraction(r.oneRm, top) * 100}%;background:{r.you ? 'var(--accent)' : 'var(--text-3)'}"></div></div>
								</button>
							{/each}
							<p class="tiny faint" style="margin-top:10px">{t('1RM stimato dalle serie migliori. Dove c\'è la freccia si apre l\'allenamento del record.')}</p>
						{/if}
					</div>
				{/if}
			{/each}
		</div>
	{/if}
</main>

<style>
	.chips.scroll { flex-wrap: nowrap; overflow-x: auto; scrollbar-width: none; margin: 0 calc(-1 * var(--s-xs)) var(--s-m); padding: 0 var(--s-xs); }
	.chev { display: grid; transition: transform var(--dur-2) var(--ease-out); color: var(--text-3); }
	.chev.open { transform: rotate(90deg); }
	.board { display: flex; flex-direction: column; gap: var(--s-m); padding: var(--s-m); border-top: 1px solid var(--stroke); }
	.brow { border: 0; background: none; color: inherit; text-align: left; padding: 0; width: 100%; min-height: 44px; display: block; }
	.brow:not(:disabled):active { opacity: 0.7; }
	.rk { width: 18px; color: var(--text-3); }
	.rk.first { color: var(--accent); }
</style>
