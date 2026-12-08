// Avvisi a telefono bloccato (Web Push): la fine del recupero e, se li accendi, i mi piace e i commenti degli amici.
// Il server tiene l'orario di fine e manda l'avviso; qui si gestisce l'iscrizione di questo browser (una sola, con o senza `social`).
// Su iPhone funziona solo con Peak aggiunta alla schermata Home (iOS 16.4+).

import { call } from './sync.ts'

const FLAG = 'peak.push'
const SOCIAL = 'peak.push.social'

export type PushState = 'unsupported' | 'needs-install' | 'denied' | 'off' | 'on'

export const pushSupported = (): boolean => 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window
export const standalone = (): boolean => matchMedia('(display-mode: standalone)').matches || (navigator as unknown as { standalone?: boolean }).standalone === true
const isIos = (): boolean => /iPad|iPhone|iPod/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1)
const enabled = (): boolean => { try { return localStorage.getItem(FLAG) === '1' } catch { return false } }
export const socialEnabled = (): boolean => { try { return localStorage.getItem(SOCIAL) === '1' } catch { return false } }
// il service worker non vede localStorage: quello che gli serve sta nella Cache API (come «/suoni», vedi sound.ts)
const tell = (name: string, value: string | null) => {
	try { void caches.open('peak-pref').then((c) => (value === null ? void c.delete(name) : c.put(name, new Response(value)))).catch(() => {}) } catch { /* niente Cache API */ }
}

export async function pushState(): Promise<PushState> {
	if (isIos() && !standalone()) return 'needs-install'
	if (!pushSupported()) return 'unsupported'
	if (Notification.permission === 'denied') return 'denied'
	if (!enabled() || Notification.permission !== 'granted') return 'off'
	const sub = await (await navigator.serviceWorker.ready).pushManager.getSubscription()
	return sub ? 'on' : 'off'
}

const key = (b64: string) => Uint8Array.from(atob(b64.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0))

/** Da chiamare da un tocco: il permesso si può chiedere solo così. Ritorna l'iscrizione, o null se il permesso non c'è. */
async function subscribe(vapid: string, social: boolean): Promise<PushSubscription | null> {
	if (await Notification.requestPermission() !== 'granted') return null
	const reg = await navigator.serviceWorker.ready
	const sub = (await reg.pushManager.getSubscription()) ?? (await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: key(vapid) }))
	const res = await call('/api/push', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ endpoint: sub.endpoint, ...(social ? { social: true } : {}) }) })
	if (!res.ok) { if (!enabled() && !socialEnabled()) await sub.unsubscribe(); throw new Error(String(res.status)) }
	return sub
}

async function dropSubscription() {
	const sub = await (await navigator.serviceWorker.ready).pushManager.getSubscription()
	if (sub) {
		await call('/api/push', { method: 'DELETE', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ endpoint: sub.endpoint }) }).catch(() => {})
		await sub.unsubscribe()
	}
}

export async function enablePush(vapid: string): Promise<PushState> {
	if (!(await subscribe(vapid, socialEnabled()))) return pushState()
	localStorage.setItem(FLAG, '1')
	return 'on'
}

/** Spegne l'avviso di fine recupero; l'iscrizione resta se servono ancora gli avvisi degli amici. */
export async function disablePush(): Promise<PushState> {
	localStorage.removeItem(FLAG)
	if (!socialEnabled()) await dropSubscription()
	return pushState()
}

/** Gli avvisi per i mi piace e i commenti: la stessa iscrizione del recupero, ma con `social` (solo il service worker nuovo li sa mostrare). */
export async function socialState(): Promise<PushState> {
	if (isIos() && !standalone()) return 'needs-install'
	if (!pushSupported()) return 'unsupported'
	if (Notification.permission === 'denied') return 'denied'
	if (!socialEnabled() || Notification.permission !== 'granted') return 'off'
	return (await (await navigator.serviceWorker.ready).pushManager.getSubscription()) ? 'on' : 'off'
}

export async function setSocialPush(on: boolean, vapid: string): Promise<PushState> {
	if (on) {
		if (!(await subscribe(vapid, true))) return socialState()
		localStorage.setItem(SOCIAL, '1'); tell('/social', '1')
	} else {
		localStorage.removeItem(SOCIAL); tell('/social', null)
		// l'iscrizione resta solo se serve ancora al recupero, e si riscrive senza `social`
		if (enabled()) await subscribe(vapid, false).catch(() => {})
		else await dropSubscription()
	}
	return socialState()
}

export const pushEnabled = enabled

async function endpoint(): Promise<string | null> {
	if (!enabled() || !pushSupported() || Notification.permission !== 'granted') return null
	return (await (await navigator.serviceWorker.ready).pushManager.getSubscription())?.endpoint ?? null
}

/** Dice al server quando finisce il recupero (anche dopo +15/−15). Senza rete resta solo il timer nella pagina. */
export async function scheduleRestPush(endsAt: number): Promise<void> {
	try {
		const ep = await endpoint()
		if (ep) {
			await call('/api/recupero', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ endpoint: ep, fine: endsAt }) })
			tell('/recupero', String(endsAt)) // così il service worker distingue l'avviso di recupero da quello degli amici
		}
	} catch { /* offline: vale il timer nella pagina */ }
}

export async function cancelRestPush(): Promise<void> {
	try {
		const ep = await endpoint()
		if (ep) { await call('/api/recupero', { method: 'DELETE', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ endpoint: ep }) }); tell('/recupero', null) }
	} catch { /* come sopra */ }
}

/** Tornando nell'app l'avviso di fine recupero non serve più. */
export function clearRestNotification() {
	navigator.serviceWorker?.ready.then((r) => r.getNotifications({ tag: 'recupero' }).then((ns) => ns.forEach((n) => n.close()))).catch(() => {})
}
