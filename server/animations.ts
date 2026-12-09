// The exercise animations (GIF, © Gym visual): the files are NOT in the repository, only in `DATA_DIR/animations/` on the server;
// `common/animations.json` says which catalog entry uses which file. An entry whose file is missing simply has none.
import { existsSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

const MAP: Record<string, string> = JSON.parse(readFileSync(new URL('../common/animations.json', import.meta.url), 'utf8'))

export function createAnimations(dataDir: string) {
  const dir = join(dataDir, 'animations')
  const path = (id: string) => (Object.hasOwn(MAP, id) ? join(dir, `${MAP[id]}.gif`) : '')
  return {
    /** The catalog ids that have an animation on this server. */
    available: (): string[] => Object.keys(MAP).filter((id) => existsSync(path(id))),
    /** The file for a catalog id, or null. */
    read: (id: string): { body: Buffer; etag: string } | null => {
      const p = path(id)
      return p && existsSync(p) ? { body: readFileSync(p), etag: `"${MAP[id]}"` } : null
    },
  }
}
export type Animations = ReturnType<typeof createAnimations>
