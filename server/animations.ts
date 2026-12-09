// The exercise animations (GIF, © Gym visual): the files are NOT in the repository, only in `DATA_DIR/animations/` (`<file>.gif` and the still `<file>.jpg`) on the server;
// `common/animations.json` says which catalog entry uses which file. An entry whose file is missing simply has none.
import { existsSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

const MAP: Record<string, string> = JSON.parse(readFileSync(new URL('../common/animations.json', import.meta.url), 'utf8'))

type Ext = 'gif' | 'jpg'

export function createAnimations(dataDir: string) {
  const dir = join(dataDir, 'animations')
  const path = (id: string, ext: Ext = 'gif') => (Object.hasOwn(MAP, id) ? join(dir, `${MAP[id]}.${ext}`) : '')
  return {
    /** The catalog ids that have an animation on this server. */
    available: (): string[] => Object.keys(MAP).filter((id) => existsSync(path(id))),
    /** The animation (`gif`) or the still thumbnail (`jpg`, for the lists) for a catalog id, or null. */
    read: (id: string, ext: Ext = 'gif'): { body: Buffer; etag: string } | null => {
      const p = path(id, ext)
      return p && existsSync(p) ? { body: readFileSync(p), etag: `"${MAP[id]}.${ext}"` } : null
    },
  }
}
export type Animations = ReturnType<typeof createAnimations>
