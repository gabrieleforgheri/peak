// Nomi dei campi delle misure e loro raggruppamento (coppie sinistra/destra affiancate).

import type { LengthField } from '@common/docs.ts'
import type { ValueField } from '@common/measurements.ts'
import { t } from './i18n.ts'

/** Il nome mostrato; per le coppie il nome senza il lato (il lato lo dice `SIDE`). */
export const FIELD_NAMES: Record<ValueField, string> = {
	get bodyFat() { return t('Massa grassa') }, get leanMass() { return t('Massa magra') },
	get neck() { return t('Collo') }, get shoulders() { return t('Spalle') }, get chest() { return t('Petto') },
	get waist() { return t('Vita') }, get abdomen() { return t('Addome') }, get hips() { return t('Fianchi') },
	get bicepsL() { return t('Bicipite sinistro') }, get bicepsR() { return t('Bicipite destro') },
	get forearmL() { return t('Avambraccio sinistro') }, get forearmR() { return t('Avambraccio destro') },
	get thighL() { return t('Coscia sinistra') }, get thighR() { return t('Coscia destra') },
	get calfL() { return t('Polpaccio sinistro') }, get calfR() { return t('Polpaccio destro') },
}

/** Le lunghezze singole, poi le coppie (sinistra, destra) con il nome del muscolo. */
export const SINGLES: LengthField[] = ['neck', 'shoulders', 'chest', 'waist', 'abdomen', 'hips']
export const PAIRS: { name: () => string; left: LengthField; right: LengthField }[] = [
	{ name: () => t('Bicipite'), left: 'bicepsL', right: 'bicepsR' },
	{ name: () => t('Avambraccio'), left: 'forearmL', right: 'forearmR' },
	{ name: () => t('Coscia'), left: 'thighL', right: 'thighR' },
	{ name: () => t('Polpaccio'), left: 'calfL', right: 'calfR' },
]
