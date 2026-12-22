<script lang="ts">
	import { onMount, untrack } from 'svelte'
	import { entryName, loadCatalog } from '../lib/catalog.ts'
	import { V, W, barFraction, relDay } from '../lib/fmt.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { go } from '../lib/router.svelte.ts'
	import { F, getLeague, getNotices, loadFriends, loadNews, moreFeed, refreshFeed, type FeedItem, type LeagueRow } from '../lib/social.svelte.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import { flip } from 'svelte/animate'
	import { inview, move, rowIn, rowOut, stagger } from '../lib/fx.ts'
	import CommentsSheet from '../components/CommentsSheet.svelte'
	import FeedCard from '../components/FeedCard.svelte'
	import FriendsList from '../components/FriendsList.svelte'
	import WelcomeLetter from '../components/WelcomeLetter.svelte'
	import Icon from '../components/Icon.svelte'
	import Podium from '../components/Podium.svelte'

	const m = $derived(getModel())
	let league = $state<LeagueRow[] | null>(null)
	let names = $state(new Map<string, string>())
	// l'attività degli amici (come Hevy) o la lega, con la ricerca e le classifiche
	let view = $state<'feed' | 'lega'>('feed')
	let notices = $state(0)
	let commenting = $state<FeedItem | null>(null)
	let loadingMore = $state(false)
	let feedReady = $state(false)
	let asked = $state(false)
	onMount(() => {
		void loadFriends().then(() => (asked = true))
		void getNotices().then((n) => (notices = (n ?? []).reduce((a, g) => a + g.likes + g.comments, 0)))
		void loadCatalog().then((c) => (names = new Map(c.map((e) => [e.id, entryName(e)]))))
	})

	// lega, novità e attività dipendono da chi sono gli amici: si richiedono all'apertura e quando se ne aggiunge o toglie uno
	const friendIds = $derived((F.friends?.friends ?? []).map((p) => p.id).sort((a, b) => a - b).join())
	$effect(() => {
		void friendIds
		if (!asked && !F.friends) return // il primo elenco deve ancora arrivare
		untrack(() => {
			void loadNews()
			void getLeague().then((r) => { if (r) league = r })
			void refreshFeed().then(() => (feedReady = true))
		})
	})

	// ---- l'attività: la lista a pagine, la pagina dopo si chiede quando il fondo si avvicina ----
	async function more() {
		if (loadingMore || !F.feedNext) return
		loadingMore = true
		await moreFeed()
		loadingMore = false
	}
	function sentinel(node: HTMLElement) {
		const io = new IntersectionObserver((e) => { if (e[0]?.isIntersecting) void more() }, { rootMargin: '400px' })
		io.observe(node)
		return { destroy: () => io.disconnect() }
	}

	// ---- la lega: una metrica alla volta ----
	type Metric = 'volume30' | 'sessions30' | 'streak'
	let metric = $state<Metric>('volume30')
	const fmt = (r: LeagueRow, k: Metric) => (k === 'volume30' ? V(r[k]) : String(r[k]))
	const ranked = $derived([...(league ?? [])].sort((a, b) => b[metric] - a[metric] || Number(b.you) - Number(a.you)))
	const podium = $derived(ranked.slice(0, 3).map((r) => ({ id: r.id, name: r.you ? t('Tu') : '@' + r.username, value: fmt(r, metric), amount: r[metric], you: r.you })))
	const top = $derived(Math.max(1, ...ranked.map((r) => r[metric])))
	const myRank = $derived(ranked.findIndex((r) => r.you) + 1)
	const hasFriends = $derived((F.friends?.friends.length ?? 0) > 0)
	const METRICS: { k: Metric; label: string }[] = [{ k: 'volume30', label: t('Volume 30 giorni') }, { k: 'sessions30', label: t('Allenamenti 30 giorni') }, { k: 'streak', label: t('Settimane di fila') }]
	const news = $derived((F.news ?? []).slice(0, 6))
</script>

<main class="screen page" use:stagger={league}>
	<div class="bar span">
		<h1>{t('Amici')}</h1>
		<button class="icon-btn bell" onclick={() => go('amici/notifiche')} aria-label={notices ? t('Notifiche ({0} nuove)', notices) : t('Notifiche')}>
			<Icon name="bell" />{#if notices}<span class="dot num">{notices > 9 ? '9+' : notices}</span>{/if}
		</button>
	</div>
	<div class="seg span" role="tablist">
		<button role="tab" aria-selected={view === 'feed'} class:on={view === 'feed'} onclick={() => (view = 'feed')}>{t('Attività')}</button>
		<button role="tab" aria-selected={view === 'lega'} class:on={view === 'lega'} onclick={() => (view = 'lega')}>{t('Lega')}</button>
	</div>

	{#if view === 'feed'}
		<div class="blk span feedcol">
			{#if !m.settings.welcomeLetterClosed}<WelcomeLetter />{/if}
			{#if F.feed === null}
				<div class="empty">{#if feedReady}{F.offline ? t('Serve la connessione.') : t('Non riesco a caricare gli allenamenti.')}{:else}…{/if}</div>
			{:else if !F.feed.length}
				<div class="card empty-state">
					<div class="big-icon"><Icon name="users" size={44} /></div>
					{#if !hasFriends}
						<div class="mid">{t('Allenarsi è più bello insieme')}</div>
						<p class="muted small">{t('Invita un amico con il link o il QR, oppure cerca il suo username: qui vedrai i suoi allenamenti.')}</p>
						<button class="btn primary" onclick={() => (view = 'lega')}>{t('Invita un amico')}</button>
					{:else}
						<div class="mid">{t('Nessun allenamento da vedere')}</div>
						<p class="muted small">{t('I tuoi amici non hanno ancora condiviso un allenamento.')}</p>
					{/if}
					{#if m.settings.defaultVisibility === ''}
						<p class="muted small" style="margin-top:var(--s-m)">{t('E tu non stai condividendo niente: finché non scegli di mostrare un allenamento agli amici, i tuoi restano privati. Lo scegli alla fine di un allenamento.')}</p>
					{/if}
				</div>
			{:else}
				<div class="stack">
					{#each F.feed as item (item.uuid + item.owner.id)}
						<FeedCard {item} {names} oncomment={() => (commenting = item)} />
					{/each}
				</div>
				{#if F.feedNext}
					<div use:sentinel style="text-align:center;margin-top:var(--s-l)">
						<button class="btn" onclick={more} disabled={loadingMore}>{loadingMore ? '…' : t('Carica altri')}</button>
					</div>
				{:else}<p class="small faint" style="text-align:center;margin-top:var(--s-l)">{t('Hai visto tutto.')}</p>{/if}
			{/if}
		</div>
	{:else}
		<!-- a schermo largo: a sinistra cerca e lega, a destra novità; a tre colonne la sinistra si divide in due -->
		<div class="blk fan">
			<div class="blk"><FriendsList /></div>

			{#if !hasFriends}
				<div class="card empty-state">
					<div class="big-icon"><Icon name="users" size={44} /></div>
					<div class="mid">{t('Allenarsi è più bello insieme')}</div>
					<p class="muted small">{t('Invita un amico con il link o il QR, oppure cerca il suo username. Vedrete i massimali e le schede l\'uno dell\'altro, e potrete fare la classifica.')}</p>
				</div>
			{:else if league}
				<div class="blk">
					<div class="sec-title">{t('La lega')}</div>
					<div class="card">
						<div class="chips" style="margin-bottom:14px">{#each METRICS as x}<button class="chip" class:on={metric === x.k} onclick={() => (metric = x.k)}>{x.label}</button>{/each}</div>
						<Podium rows={podium} onpick={(id) => go(`amici/${id}`)} />
						{#if myRank}<p class="small muted" style="text-align:center;margin:14px 0 4px">{myRank === 1 ? t('Sei in testa. Tienila stretta.') : t('Sei {0}° su {1}.', myRank, ranked.length)}</p>{/if}
					</div>
					<div class="card list" use:inview>
						{#each ranked as r, i (r.id)}
							<button class="item" class:me={r.you} onclick={() => !r.you && go(`amici/${r.id}`)} animate:flip={move()} in:rowIn out:rowOut>
								<b class="rk num">{i + 1}</b>
								<div class="grow" style="min-width:0">
									<div class="row between"><b class="ellipsis">{r.you ? t('Tu') : '@' + r.username}</b><b class="num">{fmt(r, metric)}</b></div>
									<div class="hbar" style="margin-top:6px"><div style="width:{barFraction(r[metric], top) * 100}%;background:{r.you ? 'var(--accent)' : 'rgba(255,255,255,.35)'}"></div></div>
									<div class="tiny faint" style="margin-top:4px"><Icon name="flame" size={11} /> {r.streak} · {r.last ? relDay(r.last) : t('Mai allenato')}</div>
								</div>
							</button>
						{/each}
					</div>
				</div>
			{/if}
		</div>

		{#if hasFriends && league}
			<div class="blk">
				<div class="blk">
					<div class="card list">
						<button class="item" onclick={() => go('amici/classifiche')}><Icon name="trophy" size={22} /><div class="grow"><b>{t('Classifiche per esercizio')}</b><div class="small muted">{t('Chi solleva di più, con il periodo a scelta')}</div></div><Icon name="right" size={20} /></button>
					</div>
				</div>

				<div class="blk">
					<div class="sec-title">{t('Novità')}</div>
					{#if news.length}
						<div class="card list">
							{#each news as e, i (e.id + e.catalog + e.date + i)}
								<button class="item" onclick={() => go(`amici/${e.id}`)} animate:flip={move()} in:rowIn>
									<div class="grow ellipsis"><b>@{e.username}</b> · {names.get(e.catalog) ?? e.name}<div class="small muted">{relDay(e.date)}</div></div>
									<div style="text-align:right"><b class="num">{W(e.weight)} × {e.reps}</b>{#if e.overtook}<div class="small" style="color:var(--neg)">{t('Ti ha superato')}</div>{/if}</div>
								</button>
							{/each}
						</div>
					{:else}<div class="empty">{t('Nessun record dei tuoi amici negli ultimi giorni.')}</div>{/if}
				</div>
				<p class="small faint" style="text-align:center;margin-top:16px">{tn(F.friends?.friends.length ?? 0, '1 amico', '{0} amici')}</p>
			</div>
		{/if}
	{/if}
</main>

{#if commenting}<CommentsSheet item={commenting} onclose={() => (commenting = null)} />{/if}

<style>
	.empty-state { text-align: center; padding: 28px 20px; }
	/* sotto la ricerca: in una colonna lo stesso spazio della .stack sopra; a tre colonne è una colonna a sé */
	@media (max-width: 899.98px) { .page > .fan .empty-state { margin-top: 12px; } }
	@media (min-width: 900px) and (max-width: 1399.98px) { .page > .fan .empty-state { margin-top: 20px; } }
	.big-icon { width: 84px; height: 84px; margin: 0 auto 14px; border-radius: 50%; display: grid; place-items: center; color: var(--accent);
		background: radial-gradient(circle, rgba(var(--accent-rgb), .25), rgba(var(--accent-rgb), .05)); }
	.rk { width: 22px; text-align: center; color: var(--text-3); flex: none; }
	.item.me { background: rgba(var(--accent-rgb), .08); }
	.item.me .rk { color: var(--accent); }
	.seg { margin-bottom: var(--s-m); }
	.feedcol { width: 100%; max-width: 640px; justify-self: center; }
	.bell { position: relative; }
	.dot { position: absolute; top: 2px; right: 0; min-width: 18px; height: 18px; padding: 0 4px; border-radius: 9px; background: var(--accent); color: var(--on-accent); font-size: var(--fs-micro); font-weight: 800; display: grid; place-items: center; }
</style>
