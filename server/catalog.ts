// The exercise catalog, read once: for the migration, the leaderboard and the file for the clients.
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import type { CatalogEntry } from '../common/catalog.ts'

const file = readFileSync(new URL('../common/catalog.json', import.meta.url))

export const CATALOG: CatalogEntry[] = JSON.parse(file.toString('utf8'))
export const CATALOG_BODY: Buffer = file
/** Changes only if the file changes: the clients use it to know whether to download again. */
export const CATALOG_ETAG = `"${createHash('sha256').update(file).digest('hex').slice(0, 16)}"`
