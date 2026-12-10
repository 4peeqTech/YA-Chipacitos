'use server'

import { refresh } from 'next/cache'
import { z } from 'zod'
import { createClientTipado } from '@/lib/supabase/server'
import { ok, fallo, type Resultado } from '@/lib/acciones'

// Acciones de Tesorería (G4). La autorización (tesoreria.gestionar) y las
// reglas viven en las RPC: estas acciones son alcanzables por POST directo.

const Fecha = z.iso.date()
const Motivo = z.string().trim().min(1).max(300)

const Cuenta = z.object({
  id: z.uuid().nullable(),
  nombre: z.string().trim().min(1).max(80),
  tipo: z.enum(['efectivo', 'banco', 'mercado_pago', 'tarjeta', 'otra']),
  unidad: z.string().trim().max(80).nullable(),
  razonSocialId: z.uuid().nullable(),
  banco: z.string().trim().max(80).nullable(),
  aliasCbu: z.string().trim().max(80).nullable(),
  saldoInicial: z.number().nullable(),
  saldoInicialFecha: Fecha.nullable(),
  activo: z.boolean(),
})

export async function guardarCuenta(entrada: z.input<typeof Cuenta>): Promise<Resultado<string>> {
  const p = Cuenta.safeParse(entrada)
  if (!p.success) return fallo(null, 'Revisá los datos de la cuenta.')
  const d = p.data
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('cuentas_guardar', {
      p_id: d.id ?? undefined,
      p_datos: {
        nombre: d.nombre,
        tipo: d.tipo,
        unidad: d.unidad ?? '',
        razon_social_id: d.razonSocialId ?? '',
        banco: d.banco ?? '',
        alias_cbu: d.aliasCbu ?? '',
        saldo_inicial: d.saldoInicial == null ? '' : String(d.saldoInicial),
        saldo_inicial_fecha: d.saldoInicialFecha ?? '',
        activo: d.activo,
      },
    })
    refresh()
    if (error) return fallo(error, 'No se pudo guardar la cuenta.')
    return ok(data as string)
  } catch (e) {
    return fallo(e, 'No se pudo guardar la cuenta.')
  }
}

const Movimiento = z.object({
  fecha: Fecha,
  origen: z.uuid(),
  destino: z.uuid(),
  importe: z.number().positive(),
  tipo: z.enum(['transferencia', 'rendicion_efectivo', 'deposito', 'extraccion']),
  motivo: z.string().trim().max(300).nullable(),
})

export async function registrarMovimiento(entrada: z.input<typeof Movimiento>): Promise<Resultado<string>> {
  const p = Movimiento.safeParse(entrada)
  if (!p.success) return fallo(null, 'Revisá los datos del movimiento.')
  const d = p.data
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('movimientos_registrar', {
      p_fecha: d.fecha, p_origen: d.origen, p_destino: d.destino, p_importe: d.importe, p_tipo: d.tipo,
      p_motivo: d.motivo || undefined,
    })
    refresh()
    if (error) return fallo(error, 'No se pudo guardar el movimiento.')
    return ok(data as string)
  } catch (e) {
    return fallo(e, 'No se pudo guardar el movimiento.')
  }
}

const Ajuste = z.object({
  cuenta: z.uuid(),
  fecha: Fecha,
  saldoReal: z.number(),
  motivo: Motivo,
})

export async function ajustarSaldo(entrada: z.input<typeof Ajuste>): Promise<Resultado<string>> {
  const p = Ajuste.safeParse(entrada)
  if (!p.success) return fallo(null, 'Revisá el saldo real y el motivo.')
  const d = p.data
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('cuentas_ajustar_saldo', {
      p_cuenta: d.cuenta, p_fecha: d.fecha, p_saldo_real: d.saldoReal, p_motivo: d.motivo,
    })
    refresh()
    if (error) return fallo(error, 'No se pudo guardar el ajuste.')
    return ok(data as string)
  } catch (e) {
    return fallo(e, 'No se pudo guardar el ajuste.')
  }
}

/** Movimiento o ajuste: se anula con motivo (nada se borra). */
export async function anularDocumento(documento: 'movimientos_cuentas' | 'ajustes_saldo', id: string, motivo: string): Promise<Resultado<null>> {
  if (!z.uuid().safeParse(id).success) return fallo(null, 'No encontramos ese movimiento. Recargá la página.')
  const m = Motivo.safeParse(motivo)
  if (!m.success) return fallo(null, 'Escribí el motivo de la anulación.')
  try {
    const supabase = await createClientTipado()
    const { error } = documento === 'movimientos_cuentas'
      ? await supabase.rpc('movimientos_anular', { p_id: id, p_motivo: m.data })
      : await supabase.rpc('ajustes_anular', { p_id: id, p_motivo: m.data })
    refresh()
    if (error) return fallo(error, 'No se pudo anular.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo anular.')
  }
}

/** Saldo del sistema al final de un día (lo muestra «Ajustar saldo» antes de guardar). Solo lectura. */
export async function saldoAFecha(cuenta: string, fecha: string): Promise<Resultado<number | null>> {
  if (!z.uuid().safeParse(cuenta).success || !Fecha.safeParse(fecha).success) return fallo(null, 'Elegí la cuenta y la fecha.')
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('cuentas_saldo', { p_cuenta: cuenta, p_hasta: fecha })
    if (error) return fallo(error, 'No se pudo calcular el saldo.')
    return ok(data == null ? null : Number(data))
  } catch (e) {
    return fallo(e, 'No se pudo calcular el saldo.')
  }
}
