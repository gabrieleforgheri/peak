// Le animazioni degli esercizi (GIF di Gym visual): stanno solo sul server, non nel repository. Il server dice quali voci del
// catalogo ne hanno una; chi non c'è non ne ha, e la vista resta com'era (foto tua o pittogramma).
let ids = $state<ReadonlySet<string>>(new Set())
let started = false

/** Chiede al server l'elenco, una volta sola. Senza rete o senza file sul server l'elenco resta vuoto. */
export function loadAnimations(): void {
	if (started) return
	started = true
	fetch('/api/animations').then((r) => (r.ok ? r.json() : null)).then((j: { ids?: string[] } | null) => { if (j?.ids) ids = new Set(j.ids) }, () => { started = false })
}

/** La prima domanda fa partire la richiesta dell'elenco: chi chiede non deve ricordarsi di caricarlo. */
export function hasAnimation(catalog: string | undefined): boolean {
	loadAnimations()
	return !!catalog && ids.has(catalog)
}
/** `gif` animata (sessione, scheda), `jpg` ferma (elenchi). */
export const animationUrl = (catalog: string, kind: 'gif' | 'jpg' = 'gif'): string => `/api/animations/${catalog}.${kind}`
