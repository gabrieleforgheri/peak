<script lang="ts">
	import { S, getModel } from './lib/store.svelte.ts'
	import { route } from './lib/router.svelte.ts'
	import { go } from './lib/router.svelte.ts'
	import { applyLang, lang, t } from './lib/i18n.ts'
	import { T } from './lib/toast.svelte.ts'
	import { pageIn, toastFx } from './lib/fx.ts'
	import { adoptLooseTemplates } from './lib/actions.ts'
	import { keepAwake } from './lib/wakelock.ts'
	import { ONBOARDING_KEY } from './lib/onboarding.ts'
	import ActiveBar from './components/ActiveBar.svelte'
	import StillWorking from './components/StillWorking.svelte'
	import Icon from './components/Icon.svelte'
	import Onboarding from './pages/Onboarding.svelte'
	import ProfileSetup from './pages/ProfileSetup.svelte'
	import Maxes from './pages/Maxes.svelte'
	import ExerciseDetail from './pages/ExerciseDetail.svelte'
	import Workouts from './pages/Workouts.svelte'
	import Explore from './pages/Explore.svelte'
	import ExploreProgram from './pages/ExploreProgram.svelte'
	import Coach from './pages/Coach.svelte'
	import CoachQuestions from './pages/CoachQuestions.svelte'
	import CoachReport from './pages/CoachReport.svelte'
	import Session from './pages/Session.svelte'
	import Summary from './pages/Summary.svelte'
	import SaveWorkout from './pages/SaveWorkout.svelte'
	import WorkoutDetail from './pages/WorkoutDetail.svelte'
	import Me from './pages/Me.svelte'
	import Statistics from './pages/Statistics.svelte'
	import MonthReport from './pages/MonthReport.svelte'
	import YearReview from './pages/YearReview.svelte'
	import Calendar from './pages/Calendar.svelte'
	import Measurements from './pages/Measurements.svelte'
	import Friends from './pages/Friends.svelte'
	import FriendProfile from './pages/FriendProfile.svelte'
	import Invite from './pages/Invite.svelte'
	import SharedPlan from './pages/SharedPlan.svelte'
	import Notifications from './pages/Notifications.svelte'
	import Leaderboards from './pages/Leaderboards.svelte'
	import FriendWorkout from './pages/FriendWorkout.svelte'
	import Compare from './pages/Compare.svelte'
	import Tour from './components/Tour.svelte'
	import GoalPicker from './components/GoalPicker.svelte'
	import Settings from './pages/Settings.svelte'
	import Archived from './pages/Archived.svelte'

	const m = $derived(getModel())
	const TABS = ['allenamento', 'macchinari', 'me', 'amici', 'impostazioni']
	const tab = $derived(TABS.includes(route.parts[0] ?? '') ? route.parts[0]! : route.parts[0] === 'invite' ? 'invite' : route.parts[0] === 'shared' ? 'shared' : 'allenamento')
	const deep = $derived(route.parts.length > 1)
	const tabs = [
		{ id: 'allenamento', icon: 'dumbbell', label: 'Allenamento' },
		{ id: 'macchinari', icon: 'machine', label: 'Macchinari' },
		{ id: 'me', icon: 'user', label: 'Me' },
		{ id: 'amici', icon: 'users', label: 'Amici' },
	]

	$effect(() => { document.documentElement.dataset.accent = m.settings.accent })
	// lo schermo resta acceso finché c'è un allenamento in corso (anche ridotto a icona), se l'hai chiesto
	$effect(() => { keepAwake(m.settings.keepAwake && m.workouts.some((w) => w.isActive)) })
	// la lingua scelta su un altro dispositivo arriva con la sincronizzazione
	$effect(() => { const l = m.settings.language; if (l && l !== lang) applyLang(l) })
	// i giorni di prima delle schede generali vanno in «La mia scheda»
	$effect(() => { if (S.ready && S.synced) adoptLooseTemplates(t('La mia scheda')) })
	// il primo avvio di un account vuoto: resta finché non finisce, anche se nel frattempo i dati ci sono (li crea lui)
	let onboardHeld = $state(false)
	let onboarded = $state(false)
	// vuoto lo dice il server, non la copia locale: i dati possono essere nati su un altro dispositivo dopo l'ultima apertura
	const checked = $derived(S.lastSync > 0 || !S.online || !!S.error || S.auth !== 'ok')
	const onboarding = $derived(!onboarded && S.ready && (onboardHeld || (checked && ( (S.synced && !m.hasData) || (!!localStorage.getItem(ONBOARDING_KEY) && !m.exercises.length && !m.workouts.length)))))
	$effect(() => { if (onboarding) onboardHeld = true })
	// il tutorial parte da solo (dopo il primo avvio, o da «Rivedi il tutorial») e resta finché non lo chiudi, anche se intanto le impostazioni cambiano
	let tutorialHeld = $state(false)
	// chi arriva da un invito o da un link vede prima quello: il giro parte quando torna alle pagine principali
	const linked = $derived(tab === 'invite' || tab === 'shared' || (tab === 'amici' && route.parts.length > 1))
	const wantTutorial = $derived(!linked && S.ready && S.synced && !onboarding && m.settings.weeklyGoal > 0 && (!m.settings.tutorialDone || m.settings.tourSeen < 2))
	$effect(() => { if (wantTutorial) tutorialHeld = true })
	const loading = $derived(!S.ready || (!checked && !m.hasData && !onboardHeld) || (!S.synced && !m.hasData && S.auth !== 'expired'))
	// le schede (barra in basso o binario a sinistra) si vedono solo nelle pagine principali
	const showNav = $derived(!deep && tab !== 'impostazioni')
	const offline = $derived(S.error === 'offline' && !S.user)
	// l'allenamento in corso ridotto a icona: la barra c'e' su ogni pagina tranne la sua sessione
	const running = $derived(m.workouts.find((w) => w.isActive))
	const bar = $derived(!!running && !offline && !loading && !onboarding && !(tab === 'allenamento' && route.parts[1] === running.uuid && (!route.parts[2] || route.parts[2] === 'salva')))
</script>

<div class="app" class:rail={showNav && !offline && !loading && !onboarding} class:has-bar={bar}>
	{#if offline}
		<main class="screen no-tabs"><div class="empty"><div class="mid">{t('Senza rete')}</div>{t('Apri Peak una volta con la connessione, poi funzionerà anche offline.')}</div></main>
	{:else if loading}
		<main class="screen no-tabs"><div class="empty">{t('Carico i tuoi dati…')}</div></main>
	{:else if onboarding}
		<Onboarding onfinish={() => (onboarded = true)} />
	{:else}
		{#if S.auth === 'expired'}
			<div class="screen" style="padding-bottom:0;padding-top:calc(env(safe-area-inset-top) + 8px);margin-bottom:-4px">
				<div class="banner warn"><div class="grow"><b>{t('Sessione scaduta')}</b>{t('I tuoi dati sono al sicuro sul telefono; accedi di nuovo per sincronizzarli.')}</div><a class="btn small" href="/auth/login">{t('Accedi')}</a></div>
			</div>
		{/if}
		<!-- la pagina nuova entra con una breve dissolvenza e uno scivolo (fx.pageIn); nessuna uscita: la vecchia sparisce subito -->
		{#key route.parts.join('/')}
		<div class="view" use:pageIn={route.dir}>
			{#if tab === 'invite'}
				<Invite code={route.parts[1] ?? ''} />
			{:else if tab === 'shared'}
				<SharedPlan token={route.parts[1] ?? ''} />
			{:else if tab === 'macchinari'}
				{#if route.parts[1]}<ExerciseDetail id={route.parts[1]} />{:else}<Maxes />{/if}
			{:else if tab === 'allenamento'}
				{#if route.parts[2] === 'riepilogo'}<Summary id={route.parts[1]} />
				{:else if route.parts[2] === 'salva'}<SaveWorkout id={route.parts[1]} />
				{:else if route.parts[2] === 'dettaglio'}<WorkoutDetail id={route.parts[1]} />
				{:else if route.parts[1] === 'esplora'}{#if route.parts[2]}<ExploreProgram id={route.parts[2]} />{:else}<Explore />{/if}
				{:else if route.parts[1] === 'allenatore'}{#if route.parts[2] === 'domande'}<CoachQuestions redo={route.parts[3] === 'rifai'} />{:else if route.parts[2] === 'report'}<CoachReport />{:else}<Coach />{/if}
				{:else if route.parts[1]}<Session id={route.parts[1]} />
				{:else}<Workouts />{/if}
			{:else if tab === 'me'}
				{#if route.parts[1] === 'statistiche'}
					{#if route.parts[2] === 'mese'}<MonthReport month={route.parts[3] ?? ''} />
					{:else if route.parts[2] === 'anno'}<YearReview year={Number(route.parts[3]) || 0} />
					{:else}<Statistics />{/if}
				{:else if route.parts[1] === 'calendario'}<Calendar />
				{:else if route.parts[1] === 'misure'}<Measurements />
				{:else if route.parts[1] === 'profilo'}<ProfileSetup />
				{:else}<Me />{/if}
			{:else if tab === 'amici'}
				{#if route.parts[1] === 'notifiche'}<Notifications />
				{:else if route.parts[1] === 'classifiche'}<Leaderboards />
				{:else if route.parts[2] === 'allenamenti' && route.parts[3]}<FriendWorkout owner={route.parts[1]!} uuid={route.parts[3]} />
				{:else if route.parts[2] === 'confronto'}<Compare id={route.parts[1]!} />
				{:else if route.parts[1]}<FriendProfile id={route.parts[1]} />{:else}<Friends />{/if}
			{:else if route.parts[1] === 'archivio'}
				<Archived />
			{:else}
				<Settings />
			{/if}
		</div>
		{/key}
		{#if bar && running}<ActiveBar wk={running} tabs={showNav} />{/if}
		{#if running && !onboarding && !loading && route.parts[2] !== 'salva'}<StillWorking wk={running} />{/if}
		{#if showNav}
			<nav class="tabbar"><div class="tabbar-in" data-tour="tabs">
				{#each tabs as x}
					<button class="tab" class:on={tab === x.id} onclick={() => go(x.id)}><Icon name={x.icon} />{t(x.label)}</button>
				{/each}
			</div></nav>
		{/if}
	{/if}
	<!-- la prima volta: prima l'obiettivo (nel primo avvio l'ha già scelto), poi il tutorial -->
	{#if !loading && !onboarding && S.synced && !m.settings.weeklyGoal}<GoalPicker onclose={() => {}} />
	{:else if !loading && !onboarding && (tutorialHeld || wantTutorial)}<Tour onend={() => (tutorialHeld = false)} />{/if}
	{#if T.on}<div class="toast" role="status" transition:toastFx>{#if T.icon}<Icon name={T.icon} size={18} />{/if}{T.msg}</div>{/if}
</div>
