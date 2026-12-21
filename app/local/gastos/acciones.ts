'use server'

import { refresh } from 'next/cache'
import { z } from 'zod'
import { cargarAcceso, sucursalesDeLocales } from '@/lib/permisos/servidor'
import { fallo, ok, type Resultado } from '@/lib/acciones'

// Gastos en efectivo del local (20-12). El local sale de la sesión (la sucursal elegida),
// nunca del navegador; la base igual controla que sea uno de los suyos.

const Gasto = z.object({
  fecha: z.iso.date(),
  monto: z.number().positive(),
  detalle: z.string().trim().min(1).max(300),
  proveedor: z.string().trim().max(120).nullable(),
  comprobante: z.enum(['ticket', 'sin_factura']),
  numero: z.string().trim().max(40).nullable(),
  motivoSin: z.string().trim().max(300).nullable(),
  ticket: z.string().trim().max(300).nullable(),
  /** 22-12: la cuenta del plan y si ya se pagó con la caja del local. */
  cuenta: z.string().trim().min(1).max(30),
  pagado: z.boolean(),
})

export async function cargarGastoLocal(entrada: z.input<typeof Gasto>): Promise<Resultado<string>> {
  const p = Gasto.safeParse(entrada)
  if (!p.success) return fallo(null, 'Revisá los datos del gasto.')
  const d = p.data
  try {
    const { supabase, acceso } = await cargarAcceso()
    if (!acceso) return fallo(null, 'Tu sesión venció. Volvé a ingresar.')
    const { actual } = await sucursalesDeLocales()
    if (!actual) return fallo(null, 'No tenés un local para cargar gastos.')
    const { data, error } = await supabase.rpc('gastos_local_cargar', {
      p: {
        local: actual.nombre, fecha: d.fecha, monto: d.monto, detalle: d.detalle, proveedor: d.proveedor ?? '',
        comprobante: d.comprobante, numero: d.numero ?? '', motivo_sin: d.motivoSin ?? '', ticket: d.ticket ?? '',
        cuenta: d.cuenta, pagado: d.pagado,
      },
    })
    refresh()
    if (error) return fallo(error, 'No se pudo guardar el gasto.')
    return ok(data as string)
  } catch (e) {
    return fallo(e, 'No se pudo guardar el gasto.')
  }
}

export async function anularGastoLocal(id: string, motivo: string): Promise<Resultado<null>> {
  if (!z.uuid().safeParse(id).success || !motivo.trim()) return fallo(null, 'Contá por qué se anula el gasto.')
  try {
    const { supabase } = await cargarAcceso()
    const { error } = await supabase.rpc('gastos_local_anular', { p_id: id, p_motivo: motivo.trim().slice(0, 300) })
    refresh()
    if (error) return fallo(error, 'No se pudo anular el gasto.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo anular el gasto.')
  }
}
