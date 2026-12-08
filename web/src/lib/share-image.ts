// «Condividere come immagine» (7.3 di HEVY.md): una scheda (titolo, numeri grandi, un elenco, se serve un disegno) diventa un PNG con canvas 2D,
// con sfondo chiaro, scuro o trasparente, e si manda al foglio di condivisione di sistema (`navigator.share` con un file) o si scarica.
// Niente viene caricato da nessuna parte e non servono dipendenze. Lo usano il report del mese, il riepilogo dell'anno e, poi, quello dell'allenamento.
//
// Il disegno è su una tela di 1080 x 1350 (4:5), a `scale` volte (2 = 2160 x 2700 pixel, nitida anche su uno schermo grande). I colori sono
// quelli dell'app (`--accent` si legge dalla pagina, così segue l'accento scelto); la scritta Peak sta piccola in fondo.

export type ShareBackground = 'light' | 'dark' | 'transparent'
export const SHARE_BACKGROUNDS: readonly ShareBackground[] = ['light', 'dark', 'transparent']

export interface ShareStat { value: string; label: string; /** Una riga piccola sotto l'etichetta, per esempio la differenza. */ note?: string }
export interface ShareRow { label: string; value?: string }

/** I colori dello sfondo scelto: `bg` è null se trasparente (il testo è chiaro, come sul tema scuro). */
export interface SharePalette { bg: string | null; text: string; text2: string; text3: string; stroke: string; accent: string; onAccent: string }
/** Il rettangolo che `draw` può riempire, in unità della tela (1080 di larghezza). */
export interface ShareBox { x: number; y: number; w: number; h: number }

export interface ShareCard {
  title: string
  subtitle?: string
  /** Da 1 a 4 numeri grandi: in due colonne (una sola se ce n'è uno). */
  stats?: ShareStat[]
  listTitle?: string
  /** Fino a 6 righe: l'etichetta a sinistra, il valore a destra. */
  list?: ShareRow[]
  /** Un disegno libero sotto l'elenco (barre, un radar...): `height` è l'altezza che serve, `paint` lo dipinge dentro `box`. */
  draw?: { height: number; paint: (ctx: CanvasRenderingContext2D, box: ShareBox, p: SharePalette) => void }
}

export const CARD_W = 1080
export const CARD_H = 1350
const PAD = 80

const LIGHT: Omit<SharePalette, 'accent'> = { bg: '#ffffff', text: '#0b0d14', text2: '#5b6070', text3: '#9aa0b0', stroke: '#e3e6ee', onAccent: '#0b0d14' }
const DARK: Omit<SharePalette, 'accent'> = { bg: '#0b0d14', text: '#f4f5f8', text2: '#9ea3b4', text3: '#6a7082', stroke: '#242838', onAccent: '#0b0d14' }

const rootVar = (name: string, fallback: string): string => {
  const v = getComputedStyle(document.documentElement).getPropertyValue(name).trim()
  return v || fallback
}

export function paletteFor(bg: ShareBackground): SharePalette {
  const accent = rootVar('--accent', '#b8f04d')
  return bg === 'light' ? { ...LIGHT, accent } : bg === 'dark' ? { ...DARK, accent } : { ...DARK, bg: null, accent }
}

function wrap(ctx: CanvasRenderingContext2D, text: string, maxW: number, maxLines: number): string[] {
  const words = text.split(/\s+/).filter(Boolean)
  const lines: string[] = []
  let line = ''
  for (const w of words) {
    const next = line ? `${line} ${w}` : w
    if (line && ctx.measureText(next).width > maxW) { lines.push(line); line = w } else line = next
  }
  if (line) lines.push(line)
  if (lines.length > maxLines) {
    const kept = lines.slice(0, maxLines)
    let last = kept[maxLines - 1]!
    while (last.length > 1 && ctx.measureText(`${last}…`).width > maxW) last = last.slice(0, -1)
    kept[maxLines - 1] = `${last}…`
    return kept
  }
  return lines
}

/** Il testo che sta in `maxW`: se è più largo, si accorcia con i puntini (le etichette lunghe di un elenco). */
function fit(ctx: CanvasRenderingContext2D, text: string, maxW: number): string {
  if (ctx.measureText(text).width <= maxW) return text
  let s = text
  while (s.length > 1 && ctx.measureText(`${s}…`).width > maxW) s = s.slice(0, -1)
  return `${s}…`
}

export function renderCard(card: ShareCard, bg: ShareBackground, scale = 2): HTMLCanvasElement {
  const canvas = document.createElement('canvas')
  canvas.width = CARD_W * scale
  canvas.height = CARD_H * scale
  const ctx = canvas.getContext('2d')!
  ctx.scale(scale, scale)
  const p = paletteFor(bg)
  const font = rootVar('--font', 'system-ui, sans-serif')
  const f = (size: number, weight = 600) => `${weight} ${size}px ${font}`
  if (p.bg) { ctx.fillStyle = p.bg; ctx.fillRect(0, 0, CARD_W, CARD_H) }
  ctx.textBaseline = 'alphabetic'
  const inner = CARD_W - 2 * PAD
  let y = PAD + 20

  // titolo e sottotitolo, con una piccola barra d'accento a sinistra
  ctx.fillStyle = p.accent
  ctx.fillRect(PAD, y, 64, 10)
  y += 90
  ctx.fillStyle = p.text
  ctx.font = f(72, 800)
  ctx.textAlign = 'left'
  for (const l of wrap(ctx, card.title, inner, 2)) { ctx.fillText(l, PAD, y); y += 80 }
  if (card.subtitle) {
    ctx.fillStyle = p.text2
    ctx.font = f(36, 600)
    ctx.fillText(fit(ctx, card.subtitle, inner), PAD, y)
    y += 50
  }
  y += 40

  if (card.stats?.length) {
    const stats = card.stats.slice(0, 4)
    const cols = stats.length === 1 ? 1 : 2
    const colW = inner / cols
    const rowH = stats.some((s) => s.note) ? 250 : 210
    stats.forEach((s, i) => {
      const x = PAD + (i % cols) * colW, top = y + Math.floor(i / cols) * rowH
      ctx.fillStyle = p.text
      ctx.font = f(stats.length === 1 ? 150 : 104, 800)
      ctx.fillText(fit(ctx, s.value, colW - 30), x, top + 110)
      ctx.fillStyle = p.text2
      ctx.font = f(34, 600)
      ctx.fillText(fit(ctx, s.label, colW - 30), x, top + 160)
      if (s.note) { ctx.fillStyle = p.text3; ctx.font = f(30, 600); ctx.fillText(fit(ctx, s.note, colW - 30), x, top + 204) }
    })
    y += Math.ceil(stats.length / cols) * rowH + 20
  }

  const bottom = CARD_H - 150
  if (card.list?.length) {
    if (card.listTitle) {
      ctx.fillStyle = p.text3
      ctx.font = f(28, 800)
      ctx.fillText(card.listTitle.toUpperCase(), PAD, y + 24)
      y += 56
    }
    for (const r of card.list.slice(0, 6)) {
      if (y + 84 > bottom) break
      ctx.strokeStyle = p.stroke
      ctx.lineWidth = 2
      ctx.beginPath(); ctx.moveTo(PAD, y); ctx.lineTo(CARD_W - PAD, y); ctx.stroke()
      ctx.font = f(40, 700)
      ctx.textAlign = 'right'
      ctx.fillStyle = p.text
      const valueW = r.value ? ctx.measureText(r.value).width : 0
      if (r.value) ctx.fillText(r.value, CARD_W - PAD, y + 56)
      ctx.textAlign = 'left'
      ctx.font = f(40, 600)
      ctx.fillText(fit(ctx, r.label, inner - valueW - 30), PAD, y + 56)
      y += 84
    }
    y += 30
  }

  if (card.draw) {
    const h = Math.min(card.draw.height, bottom - y)
    if (h > 40) {
      ctx.save()
      card.draw.paint(ctx, { x: PAD, y, w: inner, h }, p)
      ctx.restore()
    }
  }

  // la scritta Peak, piccola, al centro in fondo
  ctx.textAlign = 'center'
  ctx.fillStyle = p.text3
  ctx.font = f(34, 800)
  ctx.fillText('Peak', CARD_W / 2, CARD_H - 70)
  return canvas
}

const toBlob = (c: HTMLCanvasElement): Promise<Blob> =>
  new Promise((ok, no) => c.toBlob((b) => (b ? ok(b) : no(new Error('toBlob'))), 'image/png'))

/** 'shared' = il foglio di sistema ha mandato l'immagine; 'saved' = scaricata (nessun foglio, o non accetta file); 'cancelled' = hai chiuso il foglio. */
export type ShareResult = 'shared' | 'saved' | 'cancelled'

/** Disegna la scheda e la condivide col foglio di sistema; dove non c'è (o non accetta file) la scarica. `filename` senza estensione. */
export async function shareCard(card: ShareCard, bg: ShareBackground, filename: string, title = card.title): Promise<ShareResult> {
  const blob = await toBlob(renderCard(card, bg))
  const file = new File([blob], `${filename}.png`, { type: 'image/png' })
  if (typeof navigator.canShare === 'function' && navigator.canShare({ files: [file] })) {
    try {
      await navigator.share({ files: [file], title })
      return 'shared'
    } catch (e) {
      if ((e as DOMException).name === 'AbortError') return 'cancelled'
      // il foglio non si apre (permesso, schermo non attivo): si ripiega sul file scaricato
    }
  }
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  a.href = url
  a.download = file.name
  document.body.append(a)
  a.click()
  a.remove()
  setTimeout(() => URL.revokeObjectURL(url), 10_000)
  return 'saved'
}
