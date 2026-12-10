/* Il service worker di Peak (registrato da src/main.ts, scope /).
 *
 * - Il guscio dell'app (pagina, script, stile, icone) si tiene sul dispositivo: Peak si apre anche senza rete.
 *   La lista dei file la scrive Vite alla build (vite.config.ts, serviceWorker()).
 * - La pagina "/" prima va in rete (il server controlla la sessione); senza rete si apre il guscio. Una risposta
 *   che è un reindirizzamento (sessione scaduta → login) non si mette mai in cache.
 * - Le foto dei macchinari (/api/photos/<sha256>) non cambiano mai: prima la cache.
 * - L'API non si tocca: i dati stanno in IndexedDB e li sincronizza l'app. */

const SHELL = ["/","/assets/index-gTwZ2Cic.js","/assets/catalog-D4FBLE4M.js","/assets/howto-DCmvOlR3.js","/assets/programs-1l_EBaWg.js","/assets/day1-CmerdDsK.m4a","/assets/day2-ClDcIYqc.m4a","/assets/day3-ClyWpz9_.m4a","/assets/day4-D2SDwU0m.m4a","/assets/day5-BJx2N6jx.m4a","/assets/day6-DfznrENH.m4a","/assets/day7-D7IMfGAa.m4a","/assets/finish-Cbs1SR7_.m4a","/assets/goal-Dh2wX4ZL.m4a","/assets/index-C1xaB69-.css","/assets/medal-DLhEwGvt.m4a","/assets/record-ripQ09NX.m4a","/assets/remove-1isPNzvf.m4a","/assets/set-DQIF1Gp8.m4a","/assets/streak-BsVjrHqX.m4a","/manifest.webmanifest","/icon-192.png"]
const VERSION = "e687f47947"
const SHELL_CACHE = `peak-guscio-${VERSION}`
const PHOTOS = 'peak-foto'

self.addEventListener('install', (e) => {
	e.waitUntil(
		caches.open(SHELL_CACHE).then(async (c) => {
			await c.addAll(SHELL.filter((f) => f !== '/'))
			// la pagina "/" risponde solo con una sessione: se non c'è (reindirizza al login) non si mette in cache,
			// e l'installazione non fallisce per questo
			try {
				const res = await fetch('/', { credentials: 'same-origin', redirect: 'manual' })
				if (res.ok) await c.put('/', res)
			} catch { /* senza rete: al prossimo avvio */ }
		}).then(() => self.skipWaiting())
	)
})

self.addEventListener('activate', (e) => {
	e.waitUntil(
		caches.keys()
			.then((keys) => Promise.all(keys.filter((k) => k.startsWith('peak-guscio-') && k !== SHELL_CACHE).map((k) => caches.delete(k))))
			.then(() => self.clients.claim())
	)
})

self.addEventListener('fetch', (e) => {
	const req = e.request
	if (req.method !== 'GET') return
	const url = new URL(req.url)
	if (url.origin !== location.origin) return

	if (req.mode === 'navigate' && (url.pathname === '/' || url.pathname === '/index.html')) {
		e.respondWith(
			fetch(req).then(
				async (res) => {
					if (res.ok && !res.redirected) await (await caches.open(SHELL_CACHE)).put('/', res.clone())
					return res
				},
				async () => (await caches.match('/')) ?? Response.error()
			)
		)
		return
	}

	if (url.pathname.startsWith('/api/photos/')) {
		e.respondWith(caches.open(PHOTOS).then(async (c) => {
			const hit = await c.match(req)
			if (hit) return hit
			const res = await fetch(req)
			if (res.ok) c.put(req, res.clone())
			return res
		}))
		return
	}

	if (url.pathname.startsWith('/assets/') || SHELL.includes(url.pathname)) {
		e.respondWith(caches.match(req).then((r) => r || fetch(req)))
	}
})

/* Web Push: il server manda un avviso senza testo; il testo è qui, tradotto. Gli avvisi sono due: la fine del recupero e (solo per chi li ha
 * accesi, «/social» in «peak-pref») i mi piace e i commenti degli amici. Sono uguali sul filo: è recupero se la pagina ha detto che finiva
 * adesso («/recupero» = ora di fine, scritta da src/lib/push.ts), altrimenti sono novità e il testo viene da /api/notifications. */
const pref = (name) => caches.open('peak-pref').then((c) => c.match(name)).then((r) => (r ? r.text() : null)).catch(() => null)

async function socialText(it) {
	try {
		const res = await fetch('/api/notifications', { credentials: 'same-origin' })
		const { unread } = await res.json()
		const likes = unread.reduce((n, g) => n + g.likes, 0), comments = unread.reduce((n, g) => n + g.comments, 0)
		if (!likes && !comments) throw new Error('niente')
		const who = [...new Set(unread.flatMap((g) => g.people.map((p) => p.name || '@' + p.username)))].slice(0, 2).join(', ')
		const parts = []
		if (likes) parts.push(it ? (likes === 1 ? '1 mi piace' : likes + ' mi piace') : (likes === 1 ? '1 like' : likes + ' likes'))
		if (comments) parts.push(it ? (comments === 1 ? '1 commento' : comments + ' commenti') : (comments === 1 ? '1 comment' : comments + ' comments'))
		return (who ? who + ': ' : '') + parts.join(', ')
	} catch { return it ? 'Novità sui tuoi allenamenti.' : 'News on your workouts.' }
}

self.addEventListener('push', (e) => {
	const it = (self.navigator.language || 'it').toLowerCase().startsWith('it')
	// suoni spenti nell'app (la pagina lo scrive in «peak-pref», vedi src/lib/sound.ts): avviso muto
	e.waitUntil(Promise.all([pref('/suoni'), pref('/social'), pref('/recupero')]).then(async ([sound, social, rest]) => {
		const silent = sound === '0'
		const ends = Number(rest)
		if (social === '1' && !(ends && Math.abs(Date.now() - ends) < 90_000)) {
			return self.registration.showNotification('Peak', { body: await socialText(it), tag: 'social', icon: '/icon-192.png', silent, data: { url: '/#/amici/notifiche' } })
		}
		return self.registration.showNotification(it ? 'Recupero finito' : 'Rest over', {
			body: it ? 'Tocca alla prossima serie.' : 'Time for your next set.', tag: 'recupero', icon: '/icon-192.png', silent,
		})
	}))
})

self.addEventListener('notificationclick', (e) => {
	e.notification.close()
	const url = e.notification.data && e.notification.data.url
	e.waitUntil(self.clients.matchAll({ type: 'window' }).then(async (cs) => {
		if (!cs.length) return self.clients.openWindow(url || '/')
		const c = await cs[0].focus()
		if (url && c && c.navigate) await c.navigate(url).catch(() => {})
	}))
})
