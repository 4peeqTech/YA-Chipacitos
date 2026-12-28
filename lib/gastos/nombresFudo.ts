import type { Database } from '@/lib/database.types'

/** Un nombre de proveedor que viene de Fudo (gastos_fudo_proveedores_lista). */
export type NombreFudo = Database['public']['Functions']['gastos_fudo_proveedores_lista']['Returns'][number]

/** Nadie dijo todavía qué proveedor es, ni que no es uno. */
export const faltaVincular = (n: Pick<NombreFudo, 'proveedor_id' | 'no_es_proveedor'>) => !n.proveedor_id && !n.no_es_proveedor
