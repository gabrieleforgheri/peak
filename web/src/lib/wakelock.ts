// Schermo sempre acceso durante l'allenamento (Screen Wake Lock API). Il browser rilascia il blocco quando la pagina va in secondo piano:
// si riprende appena torna visibile. Dove l'API non c'e' (`wakeLockSupported`) l'impostazione si nasconde e questo non fa nulla.

export const wakeLockSupported = (): boolean => typeof navigator !== 'undefined' && 'wakeLock' in navigator

let lock: WakeLockSentinel | null = null
let want = false

async function acquire() {
	if (!want || lock || document.visibilityState !== 'visible') return
	try {
		const l = await navigator.wakeLock.request('screen')
		// nel frattempo potremmo aver cambiato idea
		if (!want) { void l.release(); return }
		lock = l
		l.addEventListener('release', () => { if (lock === l) lock = null })
	} catch { /* batteria scarica o permesso negato: resta il blocco dello schermo di sempre */ }
}

document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') void acquire() })

/** Accende o spegne il blocco; chiamarlo piu' volte con lo stesso valore non fa niente. */
export function keepAwake(on: boolean): void {
	want = on && wakeLockSupported()
	if (want) void acquire()
	else if (lock) { void lock.release(); lock = null }
}
