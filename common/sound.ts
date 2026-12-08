// Volume dei suoni dell'allenamento (HEVY 1.17): dal valore 0..100 delle impostazioni al guadagno con cui suona. I valori di base
// (`timerVolume` 100, `checkVolume` 80, `recordVolume` 80) danno esattamente i guadagni di prima della scelta. Fixture: fixtures/sound.json.

export type VolumeKind = 'timer' | 'check' | 'record'

/** Il guadagno massimo del bip del timer (0.25 prima delle impostazioni) e dei suoni di spunta e record (0.8, il volume generale). */
const FULL: Record<VolumeKind, number> = { timer: 0.25, check: 1, record: 1 }

/** Guadagno (0..1) per un volume 0..100; fuori scala si riporta nei limiti, 0 = muto. */
export function soundGain(kind: VolumeKind, volume: number): number {
  const v = Math.min(100, Math.max(0, Number.isFinite(volume) ? volume : 0))
  return Math.round(((FULL[kind] * v) / 100) * 1000) / 1000
}
