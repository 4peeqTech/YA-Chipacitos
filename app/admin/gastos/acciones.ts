'use server'

import { refresh } from 'next/cache'
import { z } from 'zod'
import { createClientTipado } from '@/lib/supabase/server'
import { ok, fallo, type Resultado } from '@/lib/acciones'
import type { AdjuntoFila, PagoFila } from '@/lib/gastos/modelo'
import type { ChequeFila } from '@/lib/gastos/cheques'
import { nombrePeriodo } from '@/lib/gastos/periodos'
import { faltaParaCreditoFiscal } from '@/lib/gastos/carga'
import { comprobanteCorto, identificarGasto } from '@/lib/gastos/pagos'
import { enviarPush } from '@/lib/push/sendPush'

export interface VencimientoSaldo { nro: number; fecha: string; importe: number; pagado: number; saldo: number }

// Acciones de la sección Gastos. La autorización y las reglas (un gasto que
// salió de una factura no cambia monto ni proveedor, ni se elimina) viven en
// las RPC: estas acciones son alcanzables por POST directo. Si la RPC rechaza,
// también se refresca, para que la pantalla quede con lo que hay en la base.

const Texto = z.string().trim().min(1)

const Pago = z.object({
  fechaPago: z.iso.date(),
  formaPago: Texto,
  caja: Texto,
  /** Ruta del archivo en el bucket privado de comprobantes. */
  comprobanteUrl: z.string().trim().min(1).max(500).nullable(),
})

const GuardarGasto = z.object({
  id: z.uuid().nullable(),
  fecha: z.iso.date(),
  local: Texto,
  // Código del plan. Vacío solo en un gasto de Fudo sin clasificar: la base lo exige en el resto.
  cuenta: z.string().trim().max(20),
  proveedorId: z.uuid().nullable(),
  monto: z.number().positive(),
  formaPago: Texto,
  observaciones: z.string().nullable(),
  fechaVencimiento: z.iso.date().nullable(),
  /** Solo en el alta: el gasto se carga ya pagado. */
  pago: Pago.omit({ formaPago: true }).nullable(),
  // G3. null = no se toca (gastos viejos, de Fudo o de facturas que no muestran el bloque).
  comprobante: z.object({
    tipo: z.enum(['A', 'B', 'C', 'NC', 'ticket', 'sin_factura']),
    numero: z.string().trim().max(30).nullable(),
    motivo: z.string().trim().max(300).nullable(),
    neto: z.number().nullable(),
    iva_21: z.number().nullable(),
    iva_10_5: z.number().nullable(),
    iva_27: z.number().nullable(),
    percep_iva: z.number().nullable(),
    percep_iibb: z.number().nullable(),
    otros: z.number().nullable(),
  }).nullable().optional(),
  sinProveedorMotivo: z.string().trim().max(300).nullable().optional(),
  /** AAAA-MM; null = el mes de la fecha. */
  periodo: z.string().regex(/^\d{4}-(0[1-9]|1[0-2])$/).nullable().optional(),
  /** null = no se toca; [] = todo al local. */
  reparto: z.array(z.object({ unidad: Texto, porcentaje: z.number().positive().nullable(), importe: z.number().positive().nullable() })).nullable().optional(),
  /** null = los del plazo del proveedor (alta) o no se tocan (edición). */
  vencimientos: z.array(z.object({ fecha: z.iso.date().nullable(), importe: z.number().positive() })).nullable().optional(),
  /** Obligatorio si el gasto ya tiene pagos. */
  motivo: z.string().trim().max(300).nullable().optional(),
})

export async function guardarGasto(entrada: z.input<typeof GuardarGasto>): Promise<Resultado<string>> {
  const p = GuardarGasto.safeParse(entrada)
  if (!p.success) return fallo(null, 'Revisá el gasto: faltan datos o el monto no es válido.')
  const d = p.data
  try {
    const supabase = await createClientTipado()
    // 21-12: un comprobante solo para el crédito fiscal suma solo su IVA (el formulario ya lo pide).
    // Sin el bloque del comprobante (de Fudo o de una factura) no hay qué controlar.
    if (d.cuenta && d.comprobante) {
      const { data: cuenta } = await supabase.from('plan_cuentas').select('uso_gastos').eq('codigo', d.cuenta).maybeSingle()
      if (cuenta?.uso_gastos === 'solo_iva') {
        const c = d.comprobante
        const falta = faltaParaCreditoFiscal(c.tipo, { neto: c.neto, iva21: c.iva_21, iva105: c.iva_10_5, iva27: c.iva_27 })
        if (falta) return fallo(null, falta.mensaje)
      }
    }
    const { data, error } = await supabase.rpc('gastos_guardar', {
      p_id: d.id ?? undefined,
      p_fecha: d.fecha,
      p_local: d.local,
      p_cuenta: d.cuenta || undefined,
      p_proveedor_id: d.proveedorId ?? undefined,
      p_monto: d.monto,
      p_forma_pago: d.formaPago,
      p_observaciones: d.observaciones ?? undefined,
      p_pago: d.id || !d.pago ? undefined : {
        fecha_pago: d.pago.fechaPago, caja: d.pago.caja, comprobante_url: d.pago.comprobanteUrl,
      },
      p_fecha_vencimiento: d.fechaVencimiento ?? undefined,
      p_comprobante: d.comprobante ?? undefined,
      p_sin_proveedor_motivo: d.sinProveedorMotivo || undefined,
      p_periodo: d.periodo ?? undefined,
      p_reparto: d.reparto == null ? undefined : d.reparto.map(r => (r.porcentaje != null ? { unidad: r.unidad, porcentaje: r.porcentaje } : { unidad: r.unidad, importe: r.importe })),
      p_vencimientos: d.vencimientos ?? undefined,
      p_motivo: d.motivo || undefined,
    })
    refresh()
    if (error) return fallo(error, 'No se pudo guardar el gasto.')
    return ok(data)
  } catch (e) {
    return fallo(e, 'No se pudo guardar el gasto.')
  }
}

const RegistrarPago = z.object({
  fecha: z.iso.date(),
  forma: Texto,
  /** Nula solo con la forma «Saldo a favor». */
  cuentaId: z.uuid().nullable(),
  importe: z.number().nonnegative(),
  usarAFavor: z.number().nonnegative(),
  comprobanteUrl: z.string().trim().min(1).max(500).nullable(),
  nota: z.string().trim().max(300).nullable(),
  /** Sin montos, la base reparte sola (NC primero, después de lo que vence antes). */
  aplicaciones: z.array(z.object({ gastoId: z.uuid(), monto: z.number().nullable() })).min(1).max(1000),
  /** G6: con «Cheque» o «E-Cheq», los cheques nuevos (el importe es su suma). */
  cheques: z.array(z.object({ numero: z.string().trim().min(1).max(40), fechaCobro: z.iso.date(), importe: z.number().positive() })).max(50).optional(),
  /** G6: con «Cheque de terceros», los de la cartera (el importe es su suma). */
  chequeIds: z.array(z.uuid()).max(50).optional(),
  /** G8: con tarjeta, en cuántas cuotas (1 a 24). */
  cuotas: z.number().int().min(1).max(24).optional(),
})

/** G5: un pago de uno o varios gastos del mismo proveedor (pagos_registrar valida todo). */
export async function registrarPago(entrada: z.input<typeof RegistrarPago>): Promise<Resultado<string>> {
  const p = RegistrarPago.safeParse(entrada)
  if (!p.success) return fallo(null, 'Revisá el pago: hacen falta la fecha, la forma, la cuenta y el importe.')
  const d = p.data
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('pagos_registrar', {
      p_pago: {
        fecha: d.fecha, forma: d.forma, cuenta_id: d.cuentaId ?? '', importe: d.importe, usar_a_favor: d.usarAFavor,
        comprobante_url: d.comprobanteUrl ?? '', nota: d.nota ?? '',
        ...(d.cheques ? { cheques: d.cheques.map(c => ({ numero: c.numero, fecha_cobro: c.fechaCobro, importe: c.importe })) } : {}),
        ...(d.chequeIds ? { cheque_ids: d.chequeIds } : {}),
        ...(d.cuotas ? { cuotas: d.cuotas } : {}),
      },
      p_aplicaciones: d.aplicaciones.map(a => (a.monto == null ? { gasto_id: a.gastoId } : { gasto_id: a.gastoId, monto: a.monto })),
    })
    refresh()
    if (error) return fallo(error, 'No se pudo registrar el pago.')
    return ok(data as string)
  } catch (e) {
    return fallo(e, 'No se pudo registrar el pago.')
  }
}

/** Anula un pago entero (todos sus gastos): deja de sumar, pero queda en el historial con quién, cuándo y por qué. */
export async function anularPagoGasto(pagoId: string, motivo: string): Promise<Resultado<null>> {
  if (!z.uuid().safeParse(pagoId).success) return fallo(null, 'No encontramos ese pago. Recargá la página.')
  if (!motivo.trim()) return fallo(null, 'Contá por qué se anula el pago.')
  try {
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('pagos_anular', { p_id: pagoId, p_motivo: motivo.trim().slice(0, 300) })
    refresh()
    if (error) return fallo(error, 'No se pudo anular el pago.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo anular el pago.')
  }
}

/** 22-12: confirmar la cuenta que eligió el local, sin cambiarla. */
export async function confirmarCuentaGasto(id: string): Promise<Resultado<null>> {
  if (!z.uuid().safeParse(id).success) return fallo(null, 'No encontramos el gasto. Recargá la página.')
  try {
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('gastos_revisar_confirmar', { p_id: id })
    refresh()
    if (error) return fallo(error, 'No se pudo confirmar la cuenta.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo confirmar la cuenta.')
  }
}

/** Lo que el proveedor tiene a favor (pagos con sobrante). Solo lectura. */
export async function saldoFavorProveedor(proveedorId: string): Promise<Resultado<number>> {
  if (!z.uuid().safeParse(proveedorId).success) return ok(0)
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('proveedores_saldo_favor', { p_proveedor: proveedorId })
    if (error) return fallo(error, 'No pudimos ver el saldo a favor del proveedor.')
    return ok(Number(data ?? 0))
  } catch (e) {
    return fallo(e, 'No pudimos ver el saldo a favor del proveedor.')
  }
}

/** G6: los cheques de terceros en la cartera, para pagar con ellos. Solo lectura (RLS: pagar o tesorería). */
export async function chequesEnCartera(): Promise<Resultado<ChequeFila[]>> {
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.from('v_cheques').select('*')
      .eq('estado', 'en_cartera').in('tipo', ['terceros', 'echeq_terceros']).order('fecha_cobro').limit(500)
    if (error) return fallo(error, 'No pudimos traer los cheques de la cartera.')
    return ok(data ?? [])
  } catch (e) {
    return fallo(e, 'No pudimos traer los cheques de la cartera.')
  }
}

/** Cuenta del débito automático de un gasto que se repite (null la saca). */
export async function cuentaDebitoRecurrente(id: string, cuentaId: string | null): Promise<Resultado<null>> {
  if (!z.uuid().safeParse(id).success || (cuentaId != null && !z.uuid().safeParse(cuentaId).success)) {
    return fallo(null, 'Elegí la cuenta del débito.')
  }
  try {
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('gastos_recurrente_cuenta_debito', {
      p_id: id,
      // null saca la cuenta (la función lo acepta; el tipo generado no lo dice).
      p_cuenta_id: cuentaId as string,
    })
    refresh()
    if (error) return fallo(error, 'No se pudo guardar la cuenta del débito.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo guardar la cuenta del débito.')
  }
}

const Adjunto = z.object({
  gastoId: z.uuid(),
  ruta: z.string().trim().min(1).max(500),
  nombre: z.string().trim().min(1).max(200),
  tipo: z.string().max(100).nullable(),
  tamano: z.number().int().nonnegative().nullable(),
})

/** Registra un archivo ya subido al bucket (la factura o el ticket del gasto). */
export async function agregarAdjuntoGasto(entrada: z.input<typeof Adjunto>): Promise<Resultado<null>> {
  const p = Adjunto.safeParse(entrada)
  if (!p.success) return fallo(null, 'No se pudo registrar el archivo. Probá subirlo de nuevo.')
  try {
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('gastos_agregar_adjunto', {
      p_gasto_id: p.data.gastoId,
      p_ruta: p.data.ruta,
      p_nombre: p.data.nombre,
      p_tipo: p.data.tipo ?? undefined,
      p_tamano: p.data.tamano ?? undefined,
    })
    refresh()
    if (error) return fallo(error, 'No se pudo registrar el archivo.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo registrar el archivo.')
  }
}

/** Saca el adjunto y devuelve la ruta para que el navegador borre el archivo. */
export async function quitarAdjuntoGasto(id: string): Promise<Resultado<string | null>> {
  if (!z.uuid().safeParse(id).success) return fallo(null, 'No encontramos ese archivo. Recargá la página.')
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('gastos_quitar_adjunto', { p_id: id })
    refresh()
    if (error) return fallo(error, 'No se pudo quitar el archivo.')
    return ok(data ?? null)
  } catch (e) {
    return fallo(e, 'No se pudo quitar el archivo.')
  }
}

/** Pagos (vigentes y anulados) y adjuntos de un gasto, para su formulario. */
export async function detalleGasto(id: string): Promise<Resultado<{ pagos: PagoFila[]; adjuntos: AdjuntoFila[]; vencimientos: VencimientoSaldo[] }>> {
  if (!z.uuid().safeParse(id).success) return fallo(null, 'No encontramos el gasto. Recargá la página.')
  try {
    const supabase = await createClientTipado()
    const [pagos, adjuntos, vencimientos] = await Promise.all([
      supabase.from('v_gastos_pagos').select('*').eq('gasto_id', id).order('fecha', { ascending: false }),
      supabase.from('gastos_adjuntos').select('*').eq('gasto_id', id).order('created_at'),
      supabase.rpc('gastos_vencimientos_saldo', { p_gasto: id }),
    ])
    if (pagos.error || adjuntos.error) return fallo(pagos.error ?? adjuntos.error, 'No pudimos traer los pagos y archivos del gasto.')
    return ok({ pagos: pagos.data ?? [], adjuntos: adjuntos.data ?? [], vencimientos: (vencimientos.data ?? []) as VencimientoSaldo[] })
  } catch (e) {
    return fallo(e, 'No pudimos traer los pagos y archivos del gasto.')
  }
}

/** 28-12: cómo describió cada gasto quien lo cargó (o Fudo), para reconocerlo al pagar. Solo lectura. */
export async function descripcionesGastos(ids: string[]): Promise<Resultado<Record<string, string>>> {
  const p = z.array(z.uuid()).max(1000).safeParse(ids)
  if (!p.success) return fallo(null, 'No pudimos traer el detalle de los gastos.')
  try {
    const supabase = await createClientTipado()
    // De a tandas: los ids van en la dirección y no puede ser tan larga.
    const tandas = Array.from({ length: Math.ceil(p.data.length / 100) }, (_, i) => p.data.slice(i * 100, (i + 1) * 100))
    const rs = await Promise.all(tandas.map(t => supabase.from('gastos').select('id, observaciones, fudo_descripcion').in('id', t)))
    const error = rs.find(r => r.error)?.error
    if (error) return fallo(error, 'No pudimos traer el detalle de los gastos.')
    return ok(Object.fromEntries(rs.flatMap(r => r.data ?? []).flatMap(g => {
      const d = g.fudo_descripcion?.trim() || g.observaciones?.trim()
      return g.id && d ? [[g.id, d]] : []
    })))
  } catch (e) {
    return fallo(e, 'No pudimos traer el detalle de los gastos.')
  }
}

export interface GastoDelPago { gastoId: string; nombre: string; detalle: string; monto: number }

/** 28-12: qué canceló un pago ya hecho, gasto por gasto; las notas de crédito, al final y en negativo. */
export async function gastosDelPago(pagoId: string): Promise<Resultado<GastoDelPago[]>> {
  if (!z.uuid().safeParse(pagoId).success) return fallo(null, 'No encontramos ese pago. Recargá la página.')
  const mensaje = 'No pudimos traer qué canceló ese pago. Probá de nuevo.'
  try {
    const supabase = await createClientTipado()
    // Las filas con cheque son la vuelta atrás de un cheque rechazado, no algo que el pago canceló.
    const { data: filas, error } = await supabase.from('v_gastos_pagos').select('gasto_id, monto').eq('id', pagoId).is('cheque_id', null)
    if (error) return fallo(error, mensaje)
    const montos = new Map<string, number>()
    for (const f of filas ?? []) if (f.gasto_id) montos.set(f.gasto_id, (montos.get(f.gasto_id) ?? 0) + Number(f.monto ?? 0))
    const { data: gastos, error: errorGastos } = await supabase.from('v_gastos')
      .select('id, fecha, cuenta_nombre, observaciones, fudo_descripcion, comprobante_tipo, comprobante_numero').in('id', [...montos.keys()])
    if (errorGastos) return fallo(errorGastos, mensaje)
    const por = new Map((gastos ?? []).map(g => [g.id, g]))
    return ok([...montos].map(([gastoId, monto]) => {
      const g = por.get(gastoId)
      return {
        gastoId, monto: Math.round(monto * 100) / 100, fecha: g?.fecha ?? '',
        ...identificarGasto({
          esNc: g?.comprobante_tipo === 'NC', cuenta: g?.cuenta_nombre ?? null, descripcion: g?.fudo_descripcion?.trim() || g?.observaciones || null,
          comprobante: comprobanteCorto(g?.comprobante_tipo ?? null, g?.comprobante_numero ?? null),
        }),
      }
    }).sort((a, b) => Number(a.monto < 0) - Number(b.monto < 0) || a.fecha.localeCompare(b.fecha))
      .map(({ gastoId, nombre, detalle, monto }) => ({ gastoId, nombre, detalle, monto })))
  } catch (e) {
    return fallo(e, mensaje)
  }
}

/** G3 (D4): un gasto no se borra, se anula con motivo y queda en el historial. */
export async function anularGasto(id: string, motivo: string): Promise<Resultado<null>> {
  if (!z.uuid().safeParse(id).success) return fallo(null, 'No encontramos el gasto. Recargá la página.')
  if (!motivo.trim()) return fallo(null, 'Contá por qué se anula el gasto.')
  try {
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('gastos_anular', { p_id: id, p_motivo: motivo.trim() })
    refresh()
    if (error) return fallo(error, 'No se pudo anular el gasto.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo anular el gasto.')
  }
}

export interface PosibleDuplicado { id: string; fecha: string; monto: number; comprobante_numero: string | null; local: string; motivo: 'numero' | 'importe' }

/** D2: mismo proveedor y número, o mismo proveedor e importe a menos de 7 días. Solo avisa. */
export async function posiblesDuplicados(entrada: { proveedorId: string; numero: string | null; monto: number; fecha: string; excluir: string | null }): Promise<Resultado<PosibleDuplicado[]>> {
  if (!z.uuid().safeParse(entrada.proveedorId).success) return ok([])
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('gastos_posibles_duplicados', {
      p_proveedor_id: entrada.proveedorId,
      p_numero: entrada.numero ?? undefined,
      p_monto: entrada.monto,
      p_fecha: entrada.fecha,
      p_excluir: entrada.excluir ?? undefined,
    })
    if (error) return fallo(error, 'No se pudo revisar si está repetido.')
    return ok((data ?? []) as PosibleDuplicado[])
  } catch (e) {
    return fallo(e, 'No se pudo revisar si está repetido.')
  }
}

/** B1: alta rápida de proveedor desde el formulario. Queda «a revisar». */
export async function altaRapidaProveedor(entrada: { nombre: string; cuit: string; cuenta: string | null; tipo?: 'proveedor' | 'nomina' }): Promise<Resultado<{ id: string; nombre: string; cuenta: string | null }>> {
  const nombre = entrada.nombre.trim()
  const tipo = entrada.tipo === 'nomina' ? 'nomina' : 'proveedor'
  if (!nombre) return fallo(null, tipo === 'nomina' ? 'Falta el nombre del empleado.' : 'Falta el nombre del proveedor.')
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('proveedores_alta_rapida', {
      p_nombre: nombre, p_cuit: entrada.cuit.trim() || undefined, p_cuenta: entrada.cuenta ?? undefined, p_tipo: tipo,
    })
    if (error) return fallo(error, 'No se pudo dar de alta el proveedor.')
    refresh()
    return ok({ id: data as string, nombre, cuenta: entrada.cuenta })
  } catch (e) {
    return fallo(e, 'No se pudo dar de alta el proveedor.')
  }
}

// ---------------------------------------------------------------------------
// Equivalencias de Fudo: lo que dice Fudo → cuenta del plan.
// ---------------------------------------------------------------------------

const Equivalencia = z.object({
  /** Lo que dice Fudo (categoría, o proveedor si no tiene). */
  texto: Texto.max(200),
  /** '' = sacar la equivalencia. */
  cuenta: z.string().trim().max(20),
})

/** Devuelve cuántos gastos cambiaron de cuenta. */
export async function guardarEquivalenciaFudo(entrada: z.input<typeof Equivalencia>): Promise<Resultado<number>> {
  const p = Equivalencia.safeParse(entrada)
  if (!p.success) return fallo(null, 'Revisá la equivalencia: falta lo que dice Fudo.')
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('gastos_fudo_equivalencia_guardar', {
      p_texto: p.data.texto,
      p_cuenta: p.data.cuenta || undefined,
    })
    refresh()
    if (error) return fallo(error, 'No se pudo guardar la equivalencia.')
    return ok(data ?? 0)
  } catch (e) {
    return fallo(e, 'No se pudo guardar la equivalencia.')
  }
}

// ---------------------------------------------------------------------------
// Proveedores de Fudo: el nombre que viene de Fudo → proveedor del sistema.
// ---------------------------------------------------------------------------

const ProveedorFudo = z.object({
  /** El nombre como viene de Fudo. */
  texto: Texto.max(200),
  /** null y noEsProveedor en false = volver a «sin vincular». */
  proveedorId: z.uuid().nullable(),
  noEsProveedor: z.boolean(),
})

/** Devuelve cuántos gastos cambiaron de proveedor. */
export async function guardarProveedorFudo(entrada: z.input<typeof ProveedorFudo>): Promise<Resultado<number>> {
  const p = ProveedorFudo.safeParse(entrada)
  if (!p.success) return fallo(null, 'Revisá el vínculo: falta el nombre de Fudo.')
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('gastos_fudo_proveedor_guardar', {
      p_texto: p.data.texto,
      p_proveedor_id: p.data.proveedorId ?? undefined,
      p_no_es_proveedor: p.data.noEsProveedor,
    })
    refresh()
    if (error) return fallo(error, 'No se pudo guardar el proveedor.')
    return ok(data ?? 0)
  } catch (e) {
    return fallo(e, 'No se pudo guardar el proveedor.')
  }
}

// ---------------------------------------------------------------------------
// Gastos que se repiten (plantillas).
// ---------------------------------------------------------------------------

const Recurrente = z.object({
  id: z.uuid().nullable(),
  nombre: Texto.max(120),
  local: Texto,
  cuenta: Texto.max(20),
  proveedorId: z.uuid().nullable(),
  monto: z.number().positive(),
  montoVariable: z.boolean(),
  formaPago: Texto,
  venceDia: z.number().int().min(1).max(31),
  venceMesSiguiente: z.boolean(),
  desde: z.iso.date(),
  hasta: z.iso.date().nullable(),
  observaciones: z.string().max(500).nullable(),
})

export async function guardarRecurrente(entrada: z.input<typeof Recurrente>): Promise<Resultado<string>> {
  const p = Recurrente.safeParse(entrada)
  if (!p.success) return fallo(null, 'Revisá el gasto que se repite: faltan datos o hay alguno inválido.')
  const d = p.data
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('gastos_recurrente_guardar', {
      p_id: d.id ?? undefined,
      p_nombre: d.nombre,
      p_local: d.local,
      p_cuenta: d.cuenta,
      p_proveedor_id: d.proveedorId ?? undefined,
      p_monto: d.monto,
      p_monto_variable: d.montoVariable,
      p_forma_pago: d.formaPago,
      p_vence_dia: d.venceDia,
      p_vence_mes_siguiente: d.venceMesSiguiente,
      p_desde: d.desde,
      p_hasta: d.hasta ?? undefined,
      p_observaciones: d.observaciones?.trim() || undefined,
    })
    if (error) { refresh(); return fallo(error, 'No se pudo guardar el gasto que se repite.') }
    // Genera ya lo que corresponda (por ejemplo, el de este mes si el día ya pasó).
    await supabase.rpc('gastos_generar_recurrentes', {})
    refresh()
    return ok(data)
  } catch (e) {
    return fallo(e, 'No se pudo guardar el gasto que se repite.')
  }
}

export async function activarRecurrente(id: string, activo: boolean): Promise<Resultado<null>> {
  if (!z.uuid().safeParse(id).success) return fallo(null, 'No encontramos ese gasto que se repite. Recargá la página.')
  try {
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('gastos_recurrente_activar', { p_id: id, p_activo: activo })
    if (!error && activo) await supabase.rpc('gastos_generar_recurrentes', {})
    refresh()
    if (error) return fallo(error, activo ? 'No se pudo reactivar.' : 'No se pudo pausar.')
    return ok(null)
  } catch (e) {
    return fallo(e, activo ? 'No se pudo reactivar.' : 'No se pudo pausar.')
  }
}

export async function eliminarRecurrente(id: string): Promise<Resultado<null>> {
  if (!z.uuid().safeParse(id).success) return fallo(null, 'No encontramos ese gasto que se repite. Recargá la página.')
  try {
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('gastos_recurrente_eliminar', { p_id: id })
    refresh()
    if (error) return fallo(error, 'No se pudo eliminar.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo eliminar.')
  }
}

/** QA de G8: lo que queda de la deuda que la tarjeta tenía al cargarla (sin cuotas). Solo lectura. */
export async function deudaAnteriorTarjeta(cuentaId: string): Promise<Resultado<number>> {
  if (!z.uuid().safeParse(cuentaId).success) return ok(0)
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('tarjeta_deuda_anterior', { p_cuenta: cuentaId })
    if (error) return fallo(error, 'No pudimos ver la deuda anterior de la tarjeta.')
    return ok(Number(data ?? 0))
  } catch (e) {
    return fallo(e, 'No pudimos ver la deuda anterior de la tarjeta.')
  }
}

/** G8: las cuotas sin pagar de una tarjeta, para «Pagar resumen». Solo lectura. */
export async function cuotasPendientesTarjeta(cuentaId: string): Promise<Resultado<{
  id: string; nro: number; de: number; mes: string; importe: number; fechaCompra: string; proveedor: string; detalle: string | null
}[]>> {
  if (!z.uuid().safeParse(cuentaId).success) return fallo(null, 'No encontramos esa tarjeta. Recargá la página.')
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('tarjeta_cuotas_pendientes', { p_cuenta: cuentaId })
    if (error) return fallo(error, 'No pudimos traer las cuotas de la tarjeta.')
    return ok((data ?? []).map(c => ({
      id: c.id, nro: c.nro, de: c.de, mes: c.mes, importe: Number(c.importe), fechaCompra: c.fecha_compra, proveedor: c.proveedor, detalle: c.detalle,
    })))
  } catch (e) {
    return fallo(e, 'No pudimos traer las cuotas de la tarjeta.')
  }
}

// ---------------------------------------------------------------------------
// G9 · Mes cerrado

const Periodo = z.string().regex(/^\d{4}-(0[1-9]|1[0-2])$/)

/** Cierra un mes. Devuelve cuántos gastos de Fudo de ese mes quedaron en espera. */
export async function cerrarMes(periodo: string): Promise<Resultado<{ enEspera: number }>> {
  if (!Periodo.safeParse(periodo).success) return fallo(null, 'El mes viene mal armado. Recargá la página.')
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('periodos_cerrar', { p_periodo: periodo })
    refresh()
    if (error) return fallo(error, 'No se pudo cerrar el mes.')
    const enEspera = Number((data as { en_espera?: unknown } | null)?.en_espera ?? 0)
    return ok({ enEspera: Number.isFinite(enEspera) ? enEspera : 0 })
  } catch (e) {
    return fallo(e, 'No se pudo cerrar el mes.')
  }
}

/** Los ids a avisar que devuelve una RPC de períodos ({ avisar: [...] }). */
function idsAvisar(data: unknown): string[] {
  const a = (data as { avisar?: unknown } | null)?.avisar
  return Array.isArray(a) ? a.filter((x): x is string => typeof x === 'string' && x.length > 0) : []
}

/** Aviso de la campanita (y push) de los pedidos para reabrir: si falla, el pedido ya quedó. */
async function avisarPeriodo(userIds: string[], periodo: string, title: string, body: string) {
  if (userIds.length === 0) return
  try {
    // El aviso abre Cerrar mes en ese mes.
    const url = /^\d{4}-\d{2}$/.test(periodo) ? `/admin/gastos/meses?mes=${periodo}` : '/admin/gastos/meses'
    await enviarPush({ userIds, title, body, url, tipo: 'periodo', tag: 'periodo' })
  } catch (e) {
    console.error('No se pudo avisar del pedido para reabrir', e)
  }
}

async function miNombre(supabase: Awaited<ReturnType<typeof createClientTipado>>): Promise<string> {
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) return 'Alguien'
  const { data } = await supabase.from('profiles').select('nombre').eq('id', user.id).maybeSingle()
  return data?.nombre ?? 'Alguien'
}

/** Reabre un mes (solo quien tiene «Reabrir meses»). Si había un pedido, le avisa a quien lo hizo. */
export async function reabrirMes(periodo: string, motivo: string): Promise<Resultado<null>> {
  if (!Periodo.safeParse(periodo).success) return fallo(null, 'El mes viene mal armado. Recargá la página.')
  if (!motivo.trim()) return fallo(null, 'Contá por qué se reabre el mes: queda en el historial.')
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('periodos_reabrir', { p_periodo: periodo, p_motivo: motivo.trim() })
    refresh()
    if (error) return fallo(error, 'No se pudo reabrir el mes.')
    await avisarPeriodo(idsAvisar(data), periodo, `Se reabrió ${nombrePeriodo(periodo)}`, `${await miNombre(supabase)}: ${motivo.trim()}`)
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo reabrir el mes.')
  }
}

/** Pide que reabran un mes (quien cierra meses). Les avisa a quienes pueden reabrir. */
export async function pedirReabrirMes(periodo: string, motivo: string): Promise<Resultado<null>> {
  if (!Periodo.safeParse(periodo).success) return fallo(null, 'El mes viene mal armado. Recargá la página.')
  if (!motivo.trim()) return fallo(null, 'Contá por qué hay que reabrir el mes.')
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('periodos_pedir_reabrir', { p_periodo: periodo, p_motivo: motivo.trim() })
    refresh()
    if (error) return fallo(error, 'No se pudo pedir que reabran el mes.')
    await avisarPeriodo(idsAvisar(data), periodo, `Piden reabrir ${nombrePeriodo(periodo)}`, `${await miNombre(supabase)}: ${motivo.trim()}`)
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo pedir que reabran el mes.')
  }
}

export async function cancelarPedidoReabrir(id: string): Promise<Resultado<null>> {
  if (!z.uuid().safeParse(id).success) return fallo(null, 'No encontramos el pedido. Recargá la página.')
  try {
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('periodos_pedido_cancelar', { p_id: id })
    refresh()
    if (error) return fallo(error, 'No se pudo cancelar el pedido.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo cancelar el pedido.')
  }
}

/** Responde un pedido: reabre (con el motivo del pedido si no se escribe otro) o no, con motivo. */
export async function responderPedidoReabrir(id: string, reabrir: boolean, motivo: string): Promise<Resultado<null>> {
  if (!z.uuid().safeParse(id).success) return fallo(null, 'No encontramos el pedido. Recargá la página.')
  if (!reabrir && !motivo.trim()) return fallo(null, 'Contá por qué no se reabre: le llega a quien lo pidió.')
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('periodos_pedido_responder', { p_id: id, p_reabrir: reabrir, p_motivo: motivo.trim() })
    refresh()
    if (error) return fallo(error, reabrir ? 'No se pudo reabrir el mes.' : 'No se pudo responder el pedido.')
    const periodo = String((data as { periodo?: unknown } | null)?.periodo ?? '')
    const quien = await miNombre(supabase)
    await avisarPeriodo(idsAvisar(data), periodo,
      reabrir ? `${quien} reabrió ${nombrePeriodo(periodo)}` : `${quien} no reabre ${nombrePeriodo(periodo)}`,
      reabrir ? 'Ya se puede corregir. Cuando termines, volvé a cerrarlo.' : motivo.trim())
    return ok(null)
  } catch (e) {
    return fallo(e, reabrir ? 'No se pudo reabrir el mes.' : 'No se pudo responder el pedido.')
  }
}

/** Un gasto de Fudo en espera va al mes elegido; ahí se crean sus pagos. */
export async function resolverEspera(id: string, periodo: string): Promise<Resultado<null>> {
  if (!z.uuid().safeParse(id).success) return fallo(null, 'No encontramos el gasto. Recargá la página.')
  if (!Periodo.safeParse(periodo).success) return fallo(null, 'Elegí el mes al que va el gasto.')
  try {
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('gastos_espera_resolver', { p_id: id, p_periodo: periodo })
    refresh()
    if (error) return fallo(error, 'No se pudo pasar el gasto a ese mes.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo pasar el gasto a ese mes.')
  }
}
