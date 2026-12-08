<script lang="ts">
	import { onMount } from 'svelte'
	import { relDay, timeOnly } from '../lib/fmt.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { setSocialPush, socialState, type PushState } from '../lib/push.ts'
	import { back, go } from '../lib/router.svelte.ts'
	import { getNotices, markNoticesRead, type Notice } from '../lib/social.svelte.ts'
	import { S } from '../lib/store.svelte.ts'
	import { stagger } from '../lib/fx.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import Icon from '../components/Icon.svelte'

	/** I mi piace e i commenti sui tuoi allenamenti arrivati dopo l'ultima lettura, uno per allenamento. */
	let list = $state<Notice[] | null>(null)
	let push = $state<PushState>('unsupported')
	onMount(() => {
		void getNotices().then((r) => (list = r ?? []))
		void socialState().then((s) => (push = s))
	})
	async function read() {
		if (!(await markNoticesRead())) return void toast(t('Non è andata: riprova.'))
		list = []
	}
	async function togglePush(on: boolean) {
		try { push = await setSocialPush(on, S.user?.vapid ?? '') } catch { toast(t('Non è andata: riprova.')); push = await socialState() }
	}
	const who = (n: Notice) => n.people.map((p) => p.name || '@' + p.username).join(', ')
	const what = (n: Notice) => [n.likes ? tn(n.likes, '1 mi piace', '{0} mi piace') : '', n.comments ? tn(n.comments, '1 commento', '{0} commenti') : ''].filter(Boolean).join(' · ')
</script>

<main class="screen no-tabs wide" use:stagger={list}>
	<div class="bar">
		<button class="icon-btn" onclick={() => back('amici')} aria-label={t('Indietro')}><Icon name="left" /></button>
		<h1 class="small">{t('Notifiche')}</h1>
		<span style="width:40px"></span>
	</div>

	{#if list === null}<div class="empty">…</div>
	{:else if !list.length}<div class="empty">{t('Nessuna novità sui tuoi allenamenti.')}</div>
	{:else}
		<div class="card list">
			{#each list as n (n.workout)}
				<button class="item" onclick={() => go(`amici/${n.owner}/allenamenti/${n.workout}`)}>
					<Icon name={n.comments ? 'chat' : 'heart'} size={22} />
					<div class="grow" style="min-width:0">
						<b class="ellipsis" style="display:block">{who(n)}</b>
						<div class="small muted ellipsis">{what(n)} · {n.name}</div>
						<div class="tiny faint">{relDay(n.last)} · {timeOnly(n.last)}</div>
					</div>
					<Icon name="right" size={20} />
				</button>
			{/each}
		</div>
		<button class="btn block" style="margin-top:var(--s-m)" onclick={read}><Icon name="check" size={18} />{t('Segna come lette')}</button>
	{/if}

	{#if push !== 'unsupported'}
		<label class="card row between" style="margin-top:var(--s-l)">
			<span>{t('Avvisi sul telefono')}<br /><span class="small muted">{push === 'needs-install' ? t('Su iPhone serve Peak aggiunta alla schermata Home (Condividi → Aggiungi alla schermata Home).') : push === 'denied' ? t('Le notifiche sono bloccate: riattivale dalle impostazioni del browser.') : t('Un solo avviso per i mi piace e i commenti ricevuti, anche a telefono bloccato.')}</span></span>
			<input class="toggle" type="checkbox" checked={push === 'on'} disabled={push === 'needs-install' || push === 'denied'} onchange={(e) => togglePush(e.currentTarget.checked)} />
		</label>
	{/if}
</main>
