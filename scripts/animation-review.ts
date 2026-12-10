// Pagina locale per decidere a occhio quale animazione (GIF Gym visual) va a ogni esercizio del catalogo, soprattutto quelle dubbie.
// Uso: node scripts/animation-review.ts [exercises.json] [uscita.html]   (predefiniti: ~/Downloads/exercises.json e ~/Downloads/animation-review.html)
// La pagina e' un file solo, fuori dal repo: le GIF si caricano da GitHub (hasaneyldrm/exercises-dataset) mentre scorri, non si scarica niente.
// «Scarica decisioni» da' la mappa finale (stesso formato di common/animations.json): si copia sopra quel file.
import { readFileSync, writeFileSync } from 'node:fs'
import { homedir } from 'node:os'
import { join } from 'node:path'

interface Entry { id: string; it: string; en: string; es?: string; alias?: string[]; group: string; equipment: string; muscles: string[]; notes?: string }
interface Cand { id: string; name: string; category: string; body_part: string; equipment: string; target: string; secondary_muscles: string[]; instruction_steps: Record<string, string[]>; media_id: string; gif_url: string }

const [src = join(homedir(), 'Downloads/exercises.json'), out = join(homedir(), 'Downloads/animation-review.html')] = process.argv.slice(2)
const read = (f: string) => JSON.parse(readFileSync(f, 'utf8'))
const catalog: Entry[] = read(new URL('../common/catalog.json', import.meta.url).pathname)
const howto: Record<string, { it?: string[]; en?: string[] }> = read(new URL('../common/howto.json', import.meta.url).pathname)
const current: Record<string, string> = read(new URL('../common/animations.json', import.meta.url).pathname)
const dataset: Cand[] = read(src)

// ---- somiglianza: nome (parole in comune), attrezzo e muscolo ----------------------------------------------------------------------
const STOP = new Set(['the', 'a', 'of', 'with', 'on', 'to', 'and', 'in', 'machine', 'version', 'il', 'la', 'di', 'con', 'del', 'su'])
const SYN: Record<string, string> = { lever: 'machine', leverage: 'machine', pulldown: 'pulldown', 'pull-down': 'pulldown', raise: 'raise', raises: 'raise', curls: 'curl', presses: 'press', rows: 'row', squats: 'squat', lunges: 'lunge', crunches: 'crunch', extensions: 'extension', flys: 'fly', flyes: 'fly', dips: 'dip', ups: 'up' }
const words = (s: string): Set<string> =>
  new Set(s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9 ]+/g, ' ').split(/\s+/).filter((w) => w && !STOP.has(w)).map((w) => SYN[w] ?? w))
const jaccard = (a: Set<string>, b: Set<string>) => { const i = [...a].filter((w) => b.has(w)).length; return a.size + b.size - i ? i / (a.size + b.size - i) : 0 }

const EQUIP: Record<string, string[]> = {
  bodyweight: ['body weight', 'assisted', 'weighted'], barbell: ['barbell', 'ez barbell', 'olympic barbell', 'trap bar'], dumbbell: ['dumbbell'],
  machine: ['leverage machine', 'sled machine', 'hammer'], cable: ['cable', 'rope'], band: ['band', 'resistance band'], smith: ['smith machine'], kettlebell: ['kettlebell'],
  cardio: ['stationary bike', 'elliptical machine', 'stepmill machine', 'skierg machine', 'upper body ergometer'], plates: ['weighted'],
}
const MUSCLE: Record<string, string[]> = {
  chest: ['pectorals'], triceps: ['triceps'], biceps: ['biceps'], deltoids: ['delts'], upperBack: ['upper back', 'lats', 'traps'], gluteal: ['glutes'], quadriceps: ['quads'],
  hamstring: ['hamstrings'], calves: ['calves'], abs: ['abs'], obliques: ['abs'], lowerBack: ['spine'], forearm: ['forearms'], trapezius: ['traps'], adductors: ['adductors', 'abductors'], tibialis: ['calves'],
}

function score(e: Entry, c: Cand) {
  const cw = words(c.name)
  const name = Math.max(...[e.en, e.it, ...(e.alias ?? [])].map((n) => jaccard(words(n), cw)))
  const equip = e.equipment === 'other' ? 0.5 : (EQUIP[e.equipment] ?? []).includes(c.equipment) ? 1 : 0
  const wanted = new Set(e.muscles.flatMap((m) => MUSCLE[m] ?? []))
  const muscle = wanted.has(c.target) ? 1 : c.secondary_muscles.some((m) => wanted.has(m)) ? 0.4 : 0
  return { total: Math.round((0.6 * name + 0.2 * equip + 0.2 * muscle) * 100), name: Math.round(name * 100), equip, muscle }
}

// Le prime FIRST proposte; per chi ha risposto «Nessuna adatta» la pagina mostra le successive (fino a 24).
const FIRST = 8
const byFile = (c: Cand) => c.gif_url.replace(/^videos\//, '').replace(/\.gif$/, '')
const data = catalog.map((e) => {
  const top = dataset.map((c) => ({ c, s: score(e, c) })).sort((a, b) => b.s.total - a.s.total).slice(0, 24)
  const cur = current[e.id] ? dataset.find((c) => byFile(c) === current[e.id]) : undefined
  const list = [...(cur ? [{ c: cur, s: score(e, cur) }] : []), ...top.filter((x) => x.c !== cur)].slice(0, 24)
  return {
    id: e.id, it: e.it, en: e.en, es: e.es, alias: e.alias ?? [], group: e.group, equipment: e.equipment, muscles: e.muscles, notes: e.notes ?? '',
    steps: howto[e.id]?.it ?? [], current: current[e.id] ?? null,
    cands: list.map(({ c, s }, i) => ({
      file: byFile(c), name: c.name, equipment: c.equipment, target: c.target, secondary: c.secondary_muscles, category: c.category, part: c.body_part,
      steps: i < FIRST ? (c.instruction_steps.it ?? c.instruction_steps.en ?? []) : [], score: s,
    })),
  }
})

const RAW = 'https://raw.githubusercontent.com/hasaneyldrm/exercises-dataset/main/videos/'
const html = `<!doctype html><html lang="it"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Animazioni: decidi</title>
<style>
:root{color-scheme:dark;--bg:#0b0d14;--card:#151824;--line:#262b3d;--t:#eef0f6;--m:#9aa1b5;--a:#b6f24d;--bad:#ff6b6b}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--t);font:15px/1.4 system-ui,sans-serif}
header{position:sticky;top:0;z-index:5;background:var(--bg);border-bottom:1px solid var(--line);padding:12px 16px;display:flex;gap:10px;flex-wrap:wrap;align-items:center}
button,select,input{font:inherit;color:inherit;background:var(--card);border:1px solid var(--line);border-radius:10px;padding:7px 12px}button{cursor:pointer}
button.on{background:var(--a);color:#111;border-color:var(--a);font-weight:700}.grow{flex:1}.m{color:var(--m)}
main{padding:16px;display:flex;flex-direction:column;gap:16px;max-width:1500px;margin:auto}
.row{background:var(--card);border:1px solid var(--line);border-radius:16px;padding:14px;display:grid;grid-template-columns:300px 1fr;gap:16px}
.row.done{border-color:var(--a)}.row.none{border-color:var(--bad)}
h2{margin:0 0 4px;font-size:18px}.tag{display:inline-block;background:#202538;border-radius:8px;padding:1px 8px;margin:2px 4px 2px 0;font-size:12px;color:var(--m)}
details{margin-top:6px;color:var(--m)}details ol{margin:6px 0;padding-left:20px}
.cands{display:flex;gap:12px;overflow-x:auto;padding-bottom:6px;align-items:flex-start}
.c{flex:0 0 230px;background:#0f1220;border:2px solid var(--line);border-radius:14px;padding:10px;display:flex;flex-direction:column;gap:6px}
.c.sel{border-color:var(--a)}.c img{width:100%;aspect-ratio:1;object-fit:contain;background:#fff;border-radius:10px}
.c b{font-size:14px}.sc{font-size:12px}.hi{color:var(--a)}
@media(max-width:800px){.row{grid-template-columns:1fr}}
</style>
<header><b>Animazioni</b><span id="count" class="m"></span><span class="grow"></span>
<button data-f="todo" class="on">Da decidere</button><button data-f="mapped">Già abbinate</button><button data-f="decided">Decise da me</button><button data-f="all">Tutte</button>
<input id="q" type="search" placeholder="cerca…"><button id="dl">Scarica decisioni</button></header>
<main id="list"></main>
<script>
const D=${JSON.stringify(data)}, RAW=${JSON.stringify(RAW)}, KEY='peak.animation-review'
// scelta: stringa = file scelto; null = «nessuna adatta»; assente = non deciso (vale quella attuale, se c'è)
const dec=JSON.parse(localStorage.getItem(KEY)||'{}'); let filter='todo', q=''
const save=()=>{localStorage.setItem(KEY,JSON.stringify(dec));render()}
const final=e=>e.id in dec?dec[e.id]:e.current
const esc=s=>String(s).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]))
function render(){
  const rows=D.filter(e=>{
    if(q&&!(e.id+e.it+e.en+e.alias.join(' ')).toLowerCase().includes(q))return false
    const d=e.id in dec
    return filter==='all'||(filter==='todo'&&typeof dec[e.id]!=='string'&&(!e.current||dec[e.id]===null))||(filter==='mapped'&&e.current)||(filter==='decided'&&d)
  })
  document.getElementById('count').textContent=rows.length+' voci · '+Object.keys(dec).length+' decise · '+D.filter(e=>final(e)).length+' con animazione'
  document.getElementById('list').innerHTML=rows.map(e=>{
    const f=final(e), st=e.id in dec?(dec[e.id]===null?'none':'done'):''
    return '<section class="row '+st+'"><div><h2>'+esc(e.it)+'</h2><div class="m">'+esc(e.en)+(e.es?' · '+esc(e.es):'')+'</div>'
      +'<div><span class="tag">'+esc(e.group)+'</span><span class="tag">'+esc(e.equipment)+'</span>'+e.muscles.map(m=>'<span class="tag">'+esc(m)+'</span>').join('')+'</div>'
      +(e.alias.length?'<div class="m">alias: '+esc(e.alias.join(', '))+'</div>':'')+(e.notes?'<div class="m">'+esc(e.notes)+'</div>':'')
      +(e.steps.length?'<details><summary>Come si fa (Peak)</summary><ol>'+e.steps.map(s=>'<li>'+esc(s)+'</li>').join('')+'</ol></details>':'')
      +'<p><button data-none="'+e.id+'" class="'+(e.id in dec&&dec[e.id]===null?'on':'')+'">Nessuna adatta</button>'
      +(e.id in dec?' <button data-undo="'+e.id+'">Annulla scelta</button>':'')+'</p></div>'
      +'<div class="cands">'+(e.id in dec&&dec[e.id]===null?'<div class="m" style="flex:0 0 110px">Altre proposte: le prime non andavano</div>':'')+(e.id in dec&&dec[e.id]===null?e.cands.slice(8):e.cands.slice(0,8)).map(c=>{
        const sel=f===c.file, s=c.score
        return '<div class="c'+(sel?' sel':'')+'"><img loading="lazy" src="'+RAW+c.file+'.gif" alt="">'
          +'<b>'+esc(c.name)+'</b><div class="sc"><span class="'+(s.total>=60?'hi':'')+'">'+s.total+'%</span> · nome '+s.name+'% · attrezzo '+(s.equip?'sì':'no')+' · muscolo '+(s.muscle===1?'sì':s.muscle?'secondario':'no')+'</div>'
          +'<div class="m sc">'+esc(c.equipment)+' · '+esc(c.target)+(c.secondary.length?' (+'+esc(c.secondary.join(', '))+')':'')+'<br>'+esc(c.category)+' · '+esc(c.part)+'</div>'
          +(e.current===c.file?'<div class="sc hi">abbinamento attuale</div>':'')
          +'<details><summary>Come si fa</summary><ol>'+c.steps.map(x=>'<li>'+esc(x)+'</li>').join('')+'</ol></details>'
          +'<button data-pick="'+e.id+'|'+c.file+'" class="'+(sel?'on':'')+'">'+(sel?'Scelta':'Scegli')+'</button></div>'
      }).join('')+'</div></section>'
  }).join('')
}
document.addEventListener('click',ev=>{
  const b=ev.target.closest('button');if(!b)return
  if(b.dataset.f){filter=b.dataset.f;document.querySelectorAll('header [data-f]').forEach(x=>x.classList.toggle('on',x===b));render()}
  else if(b.dataset.pick){const[i,f]=b.dataset.pick.split('|');dec[i]=f;save()}
  else if(b.dataset.none){dec[b.dataset.none]=null;save()}
  else if(b.dataset.undo){delete dec[b.dataset.undo];save()}
  else if(b.id==='dl'){
    const out={};for(const e of D){const f=final(e);if(f)out[e.id]=f}
    const a=document.createElement('a');a.href=URL.createObjectURL(new Blob([JSON.stringify(out,null,1)+'\\n'],{type:'application/json'}));a.download='animations.json';a.click()
  }
})
document.getElementById('q').addEventListener('input',e=>{q=e.target.value.toLowerCase();render()})
render()
</script></html>`
writeFileSync(out, html)
console.log(`${out}: ${data.length} voci, ${data.filter((e) => !e.current).length} senza animazione, ${(html.length / 1e6).toFixed(1)} MB`)
