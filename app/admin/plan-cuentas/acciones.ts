'use server'

import { refresh } from 'next/cache'
import { z } from 'zod'
import { createClientTipado } from '@/lib/supabase/server'
import { ok, fallo, type Resultado } from '@/lib/acciones'
import { leerUso, type CambioPlan, type UsoCuenta, type VistoCuenta } from '@/lib/gastos/planEditar'

// Editar el plan de cuentas. El permiso («Editar el plan de cuentas») y las reglas viven en las funciones
// de la base. Si rechazan, igual se refresca: la pantalla queda con lo que hay. `visto` es cómo estaba la cuenta (o la
// línea) al abrirla: si otra persona la cambió mientras tanto, la base rechaza en vez de pisarla.

type Cliente = Awaited<ReturnType<typeof createClientTipado>>

const Codigo = z.string().trim().regex(/^\d+(\.\d+)*$/).max(20)
const Linea = z.string().trim().min(1).max(200)

const Datos = z.object({
  padre: Codigo.optional(),
  nombre: z.string().trim().min(1).max(80).optional(),
  incluye: z.string().trim().max(500).optional(),
  tablero_locales: Linea.optional(),
  tablero_fabrica: Linea.optional(),
  se_elige: z.boolean().optional(),
})
export type DatosCuenta = z.input<typeof Datos>

// Tal como se leyó, sin recortar: se compara con lo que hay.
const Visto: z.ZodType<VistoCuenta> = z.object({
  nombre: z.string(),
  incluye: z.string().nullable(),
  tablero_locales: z.string().nullable(),
  tablero_fabrica: z.string().nullable(),
  activa: z.boolean(),
})

async function correr<T>(mensaje: string, hacer: (supabase: Cliente) => PromiseLike<{ data: T; error: unknown }>): Promise<Resultado<T>> {
  try {
    const { data, error } = await hacer(await createClientTipado())
    refresh()
    return error ? fallo(error, mensaje) : ok(data)
  } catch (e) {
    return fallo(e, mensaje)
  }
}

/** `codigo` y `visto` null = agregar. Devuelve el número de la cuenta. */
export async function guardarCuenta(codigo: string | null, datos: DatosCuenta, visto: VistoCuenta | null): Promise<Resultado<string | null>> {
  const c = Codigo.nullable().safeParse(codigo)
  const d = Datos.safeParse(datos)
  const v = Visto.nullable().safeParse(visto)
  if (!c.success || !d.success || !v.success || (c.data != null && v.data == null)) return fallo(null, 'Revisá los datos: falta algo o el texto es demasiado largo.')
  return correr('No se pudo guardar.', s => s.rpc('plan_cuenta_guardar', { p_codigo: c.data, p_datos: d.data, p_visto: v.data ? { ...v.data } : undefined }))
}

export async function apagarCuenta(codigo: string, pasaA: string | null, visto: VistoCuenta): Promise<Resultado<unknown>> {
  if (!Codigo.safeParse(codigo).success || !Codigo.nullable().safeParse(pasaA).success || !Visto.safeParse(visto).success) return fallo(null, 'No se pudo apagar la cuenta.')
  return correr('No se pudo apagar la cuenta.', s => s.rpc('plan_cuenta_apagar', { p_codigo: codigo, p_pasa_a: pasaA ?? undefined, p_visto: { ...visto } }))
}

export async function encenderCuenta(codigo: string, visto: VistoCuenta): Promise<Resultado<unknown>> {
  if (!Codigo.safeParse(codigo).success || !Visto.safeParse(visto).success) return fallo(null, 'No se pudo encender la cuenta.')
  return correr('No se pudo encender la cuenta.', s => s.rpc('plan_cuenta_encender', { p_codigo: codigo, p_visto: { ...visto } }))
}

export async function moverCuenta(codigo: string, padre: string, visto: VistoCuenta): Promise<Resultado<string | null>> {
  if (!Codigo.safeParse(codigo).success || !Codigo.safeParse(padre).success || !Visto.safeParse(visto).success) return fallo(null, 'Elegí a qué categoría va.')
  return correr('No se pudo mover la cuenta.', s => s.rpc('plan_cuenta_mover', { p_codigo: codigo, p_padre: padre, p_visto: { ...visto } }))
}

export async function borrarCuenta(codigo: string, visto: VistoCuenta): Promise<Resultado<unknown>> {
  if (!Codigo.safeParse(codigo).success || !Visto.safeParse(visto).success) return fallo(null, 'No se pudo borrar.')
  return correr('No se pudo borrar.', s => s.rpc('plan_cuenta_borrar', { p_codigo: codigo, p_visto: { ...visto } }))
}

export async function guardarLinea(tablero: 'locales' | 'fabrica', agrupacion: string, comportamiento: 'variable' | 'fijo' | 'fuera', visto: string): Promise<Resultado<unknown>> {
  const p = z.object({ t: z.enum(['locales', 'fabrica']), a: Linea, c: z.enum(['variable', 'fijo', 'fuera']), v: z.string().min(1) }).safeParse({ t: tablero, a: agrupacion, c: comportamiento, v: visto })
  if (!p.success) return fallo(null, 'No se pudo cambiar la línea.')
  return correr('No se pudo cambiar la línea.', s => s.rpc('tablero_comportamiento_guardar', { p_tablero: p.data.t, p_agrupacion: p.data.a, p_comportamiento: p.data.c, p_visto: p.data.v }))
}

export async function deshacerCambio(id: number): Promise<Resultado<unknown>> {
  if (!z.number().int().positive().safeParse(id).success) return fallo(null, 'No se pudo deshacer.')
  return correr('No se pudo deshacer.', s => s.rpc('plan_cuentas_deshacer', { p_cambio: id }))
}

/** Qué usa la cuenta y su historial, al abrirla. Solo lee: no refresca. */
export async function detalleCuenta(codigo: string): Promise<Resultado<{ uso: UsoCuenta; cambios: CambioPlan[] }>> {
  if (!Codigo.safeParse(codigo).success) return fallo(null, 'No pudimos traer el detalle de la cuenta.')
  try {
    const supabase = await createClientTipado()
    const [uso, cambios] = await Promise.all([
      supabase.rpc('plan_cuenta_uso', { p_codigo: codigo }),
      supabase.rpc('plan_cuentas_cambios', { p_codigo: codigo, p_limite: 30 }),
    ])
    if (uso.error || cambios.error) return fallo(uso.error ?? cambios.error, 'No pudimos traer el detalle de la cuenta.')
    return ok({ uso: leerUso(uso.data), cambios: (cambios.data ?? []) as CambioPlan[] })
  } catch (e) {
    return fallo(e, 'No pudimos traer el detalle de la cuenta.')
  }
}
