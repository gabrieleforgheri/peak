// Come si scrivono le serie nell'allenamento: «sheet» = foglio con peso e ripetizioni (come prima), «table» = tabella da spuntare (come Hevy).
// Vale per questo dispositivo, non si sincronizza (niente campo nuovo nel formato): predefinito il foglio.
const KEY = 'peak.entry'
const read = (): 'table' | 'sheet' => { try { return localStorage.getItem(KEY) === 'table' ? 'table' : 'sheet' } catch { return 'sheet' } }
let mode = $state<'table' | 'sheet'>(read())

export const entry = {
	get mode() { return mode },
	set(v: 'table' | 'sheet') { mode = v; try { localStorage.setItem(KEY, v) } catch { /* vale finché la pagina è aperta */ } },
}
