'use server'

import { refresh } from 'next/cache'
import { z } from 'zod'
import { createClientTipado } from '@/lib/supabase/server'
import { ok, fallo, type Resultado } from '@/lib/acciones'
import { esCuentaDeIngreso } from '@/lib/gastos/formas'
import type { FacturaPendiente } from '@/lib/gastos/cuentaCorriente'

// Acciones de Tesorería (G4). La autorización (tesoreria.gestionar) y las
// reglas viven en las RPC: estas acciones son alcanzables por POST directo.

const Fecha = z.iso.date()
const Motivo = z.string().trim().min(1).max(300)

const Cuenta = z.object({
  id: z.uuid().nullable(),
  nombre: z.string().trim().min(1).max(80),
  tipo: z.enum(['efectivo', 'banco', 'mercado_pago', 'tarjeta', 'otra']),
  unidad: z.string().trim().max(80).nullable(),
  banco: z.string().trim().max(80).nullable(),
  aliasCbu: z.string().trim().max(80).nullable(),
  saldoInicial: z.number().nullable(),
  saldoInicialFecha: Fecha.nullable(),
  activo: z.boolean(),
  /** G8: solo tarjetas. */
  diaCierre: z.number().int().min(1).max(31).nullable().optional(),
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
        banco: d.banco ?? '',
        alias_cbu: d.aliasCbu ?? '',
        saldo_inicial: d.saldoInicial == null ? '' : String(d.saldoInicial),
        saldo_inicial_fecha: d.saldoInicialFecha ?? '',
        activo: d.activo,
        dia_cierre: d.diaCierre == null ? '' : String(d.diaCierre),
      },
    })
    refresh()
    if (error) return fallo(error, 'No se pudo guardar la cuenta.')
    return ok(data as string)
  } catch (e) {
    return fallo(e, 'No se pudo guardar la cuenta.')
  }
}

/** Las unidades para el alta de una cuenta desde un pago (en Parámetros › Cuentas las trae la página). */
export async function unidadesParaCuenta(): Promise<Resultado<{ nombre: string; activa: boolean; razonSocial: string | null }[]>> {
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.from('locales_config').select('sucursal, activo, orden, razones_sociales(nombre)').order('orden')
    if (error) return fallo(error, 'No pudimos traer las unidades.')
    return ok((data ?? []).map(u => ({ nombre: u.sucursal, activa: u.activo !== false, razonSocial: u.razones_sociales?.nombre ?? null })))
  } catch (e) {
    return fallo(e, 'No pudimos traer las unidades.')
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

// T6: un ingreso (aporte del socio, préstamo) entra a una cuenta desde afuera, con su cuenta del plan.
const Ingreso = z.object({
  fecha: Fecha,
  destino: z.uuid(),
  importe: z.number().positive(),
  cuentaPlan: z.string().trim().min(1).max(20),
  nota: z.string().trim().max(300).nullable(),
})

export async function registrarIngreso(entrada: z.input<typeof Ingreso>): Promise<Resultado<string>> {
  const p = Ingreso.safeParse(entrada)
  if (!p.success) return fallo(null, 'Revisá los datos del ingreso.')
  if (!esCuentaDeIngreso(p.data.cuentaPlan)) return fallo(null, 'Un ingreso es un aporte o un préstamo: elegí Capital y aportes o una cuenta de Deudas financieras.')
  const d = p.data
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('ingresos_registrar', {
      p_fecha: d.fecha, p_destino: d.destino, p_importe: d.importe, p_cuenta: d.cuentaPlan,
      p_motivo: d.nota || undefined,
    })
    refresh()
    if (error) return fallo(error, 'No se pudo guardar el ingreso.')
    return ok(data as string)
  } catch (e) {
    return fallo(e, 'No se pudo guardar el ingreso.')
  }
}

// Liquidación semanal simple (18-12): el efectivo rendido y la transferencia de un local
// pagan sus compras internas. Las reglas y el reparto viven en liquidacion_registrar.
const Liquidacion = z.object({
  local: z.string().trim().min(1).max(80),
  desde: Fecha,
  fecha: Fecha,
  efectivo: z.number().min(0),
  efectivoOrigen: z.uuid().nullable(),
  efectivoDestino: z.uuid().nullable(),
  transferencia: z.number().min(0),
  transferenciaOrigen: z.uuid().nullable(),
  transferenciaDestino: z.uuid().nullable(),
  nota: z.string().trim().max(300).nullable(),
  /** 22-12: las compras elegidas (null = todas, de la más vieja a la más nueva). */
  gastos: z.array(z.uuid()).max(2000).nullable(),
})

export async function registrarLiquidacion(entrada: z.input<typeof Liquidacion>): Promise<Resultado<{ queda: number; aFavor: number }>> {
  const p = Liquidacion.safeParse(entrada)
  if (!p.success) return fallo(null, 'Revisá los datos de la liquidación.')
  const d = p.data
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('liquidacion_registrar', {
      p: {
        local: d.local, desde: d.desde, fecha: d.fecha,
        efectivo: d.efectivo, efectivo_origen: d.efectivoOrigen ?? '', efectivo_destino: d.efectivoDestino ?? '',
        transferencia: d.transferencia, transferencia_origen: d.transferenciaOrigen ?? '', transferencia_destino: d.transferenciaDestino ?? '',
        nota: d.nota ?? '',
        ...(d.gastos ? { gastos: d.gastos } : {}),
      },
    })
    refresh()
    if (error) return fallo(error, 'No se pudo guardar la liquidación.')
    const r = (data ?? {}) as { queda?: number | string; a_favor?: number | string }
    return ok({ queda: Number(r.queda ?? 0), aFavor: Number(r.a_favor ?? 0) })
  } catch (e) {
    return fallo(e, 'No se pudo guardar la liquidación.')
  }
}

/** 22-12: las compras internas pendientes de un local hasta el domingo de la semana, para elegir cuáles se pagan. */
export async function comprasPendientesLiquidacion(local: string, desde: string): Promise<Resultado<CompraPendienteVista[]>> {
  if (!z.string().trim().min(1).max(80).safeParse(local).success || !Fecha.safeParse(desde).success) {
    return fallo(null, 'No pudimos traer las compras del local.')
  }
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('liquidacion_pendientes', { p_local: local, p_desde: desde })
    if (error) return fallo(error, 'No pudimos traer las compras del local.')
    return ok((data ?? []).map(r => ({
      gastoId: r.gasto_id, fecha: r.fecha, monto: Number(r.monto), saldo: Number(r.saldo),
      detalle: r.detalle, comprobante: r.comprobante,
    })))
  } catch (e) {
    return fallo(e, 'No pudimos traer las compras del local.')
  }
}

export interface CompraPendienteVista {
  gastoId: string
  fecha: string
  monto: number
  saldo: number
  detalle: string | null
  comprobante: string | null
}

export async function anularLiquidacion(id: string, motivo: string): Promise<Resultado<null>> {
  if (!z.uuid().safeParse(id).success || !Motivo.safeParse(motivo).success) return fallo(null, 'Contá por qué se anula la liquidación.')
  try {
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('liquidacion_anular', { p_id: id, p_motivo: motivo.trim() })
    refresh()
    if (error) return fallo(error, 'No se pudo anular la liquidación.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo anular la liquidación.')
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

// ---------------------------------------------------------------------------- cheques (G6)

const MarcarCheque = z.discriminatedUnion('accion', [
  z.object({ accion: z.literal('debitar'), id: z.uuid(), fecha: Fecha }),
  z.object({ accion: z.literal('depositar'), id: z.uuid(), fecha: Fecha, cuentaId: z.uuid() }),
  z.object({ accion: z.literal('rechazar'), id: z.uuid(), fecha: Fecha, motivo: Motivo }),
  z.object({ accion: z.literal('anular'), id: z.uuid(), motivo: Motivo }),
])

/** Debitar, depositar, rechazar o anular un cheque. Devuelve lo que volvió a deberse en los gastos (rechazo). */
export async function marcarCheque(entrada: z.input<typeof MarcarCheque>): Promise<Resultado<{ estado: string; revertido: number }>> {
  const p = MarcarCheque.safeParse(entrada)
  if (!p.success) return fallo(null, 'Revisá los datos: hacen falta la fecha y, si lo rechazaron, el motivo.')
  const d = p.data
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('cheques_marcar', {
      p_id: d.id,
      p_accion: d.accion,
      p_datos: d.accion === 'depositar' ? { fecha: d.fecha, cuenta_id: d.cuentaId } : d.accion === 'anular' ? {} : { fecha: d.fecha },
      p_motivo: d.accion === 'rechazar' || d.accion === 'anular' ? d.motivo : undefined,
    })
    refresh()
    if (error) return fallo(error, 'No se pudo actualizar el cheque.')
    const r = (data ?? {}) as { estado?: string; revertido?: number }
    return ok({ estado: r.estado ?? '', revertido: Number(r.revertido ?? 0) })
  } catch (e) {
    return fallo(e, 'No se pudo actualizar el cheque.')
  }
}

// ---------------------------------------------------------------------------- cobros (G7)

const ChequeCobro = z.object({
  numero: z.string().trim().min(1).max(40),
  banco: z.string().trim().min(1).max(80),
  librador: z.string().trim().max(120).nullable(),
  cuitLibrador: z.string().trim().max(20).nullable(),
  importe: z.number().positive(),
  fechaEmision: Fecha.nullable(),
  fechaCobro: Fecha,
})

const Cobro = z.object({
  fecha: Fecha,
  clienteId: z.uuid(),
  unidad: z.string().trim().min(1).max(80),
  forma: z.string().trim().min(1).max(80),
  /** Nula con cheques: van a la cartera. */
  cuentaId: z.uuid().nullable(),
  importe: z.number().nonnegative(),
  concepto: z.string().trim().max(300).nullable(),
  cheques: z.array(ChequeCobro).max(50),
  /** Cuenta corriente: las facturas que cancela (una NC en negativo). Lo que sobra queda a cuenta. */
  aplicaciones: z.array(z.object({ facturaId: z.uuid(), monto: z.number() })).max(500).optional(),
})

const Aplicaciones = z.array(z.object({ facturaId: z.uuid(), monto: z.number() })).min(1).max(500)

/** Un cobro a mano. Con cheque de terceros, los cheques van a la cartera (cobros_registrar valida todo). */
export async function registrarCobro(entrada: z.input<typeof Cobro>): Promise<Resultado<string>> {
  const p = Cobro.safeParse(entrada)
  if (!p.success) return fallo(null, 'Revisá el cobro: hacen falta la fecha, el cliente, la unidad y cómo se cobró.')
  const d = p.data
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('cobros_registrar_y_aplicar', {
      p_cobro: {
        fecha: d.fecha, cliente_id: d.clienteId, unidad: d.unidad, forma: d.forma, cuenta_id: d.cuentaId ?? '',
        importe: d.importe, concepto: d.concepto ?? '',
      },
      p_cheques: d.cheques.map(c => ({
        numero: c.numero, banco: c.banco, librador: c.librador ?? '', cuit_librador: c.cuitLibrador ?? '',
        importe: c.importe, fecha_emision: c.fechaEmision ?? '', fecha_cobro: c.fechaCobro,
      })),
      p_aplicaciones: (d.aplicaciones ?? []).filter(a => a.monto !== 0).map(a => ({ factura_id: a.facturaId, monto: a.monto })),
    })
    refresh()
    if (error) return fallo(error, 'No se pudo registrar el cobro.')
    return ok(data as string)
  } catch (e) {
    return fallo(e, 'No se pudo registrar el cobro.')
  }
}

/** Lo que le queda por cobrar a un cliente: facturas con saldo y NC a favor, de la más vieja a la más nueva. */
export async function pendientesDeCliente(clienteId: string): Promise<Resultado<FacturaPendiente[]>> {
  if (!z.uuid().safeParse(clienteId).success) return ok([])
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.from('v_facturas_venta')
      .select('id, tipo, es_nc, punto_venta, numero, fecha, total, pendiente, dias')
      .eq('cliente_id', clienteId).neq('pendiente', 0)
      .order('fecha', { ascending: true }).limit(500)
    if (error) return fallo(error, 'No pudimos traer lo que debe el cliente.')
    return ok((data ?? []).map(f => ({
      id: f.id!, tipo: f.tipo!, es_nc: !!f.es_nc, punto_venta: f.punto_venta, numero: f.numero, fecha: f.fecha!,
      total: Number(f.total), pendiente: Number(f.pendiente), dias: Number(f.dias),
    })))
  } catch (e) {
    return fallo(e, 'No pudimos traer lo que debe el cliente.')
  }
}

/** Aplica a facturas lo que quedó a cuenta de un cobro ya registrado. */
export async function aplicarCobro(cobroId: string, aplicaciones: z.input<typeof Aplicaciones>): Promise<Resultado<null>> {
  const a = Aplicaciones.safeParse(aplicaciones)
  if (!z.uuid().safeParse(cobroId).success || !a.success) return fallo(null, 'Elegí qué facturas cancela.')
  try {
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('cobros_aplicar', {
      p_cobro: cobroId,
      p_aplicaciones: a.data.filter(x => x.monto !== 0).map(x => ({ factura_id: x.facturaId, monto: x.monto })),
    })
    refresh()
    if (error) return fallo(error, 'No se pudo aplicar el cobro.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo aplicar el cobro.')
  }
}

/** Saca una aplicación mal hecha: lo aplicado vuelve a quedar a cuenta del cliente. */
export async function quitarAplicacion(id: string): Promise<Resultado<null>> {
  if (!z.uuid().safeParse(id).success) return fallo(null, 'No encontramos esa aplicación. Recargá la página.')
  try {
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('cobros_quitar_aplicacion', { p_id: id })
    refresh()
    if (error) return fallo(error, 'No se pudo sacar la aplicación.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo sacar la aplicación.')
  }
}

/** T10: el local de un cliente «Suc. …», para comparar la liquidación con Posberry. null lo desvincula. */
export async function guardarLocalCliente(clienteId: string, local: string | null): Promise<Resultado<null>> {
  if (!z.uuid().safeParse(clienteId).success) return fallo(null, 'No encontramos ese cliente. Recargá la página.')
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.from('clientes').update({ local: local || null }).eq('id', clienteId).select('id')
    refresh()
    if (error) return fallo(error, 'No se pudo guardar el local.')
    if (!data?.length) return fallo(null, 'No tenés permiso para cambiar este cliente.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo guardar el local.')
  }
}

/** Anula un cobro: deja de sumar y sus cheques salen de la cartera. No anula si un cheque ya se usó. */
export async function anularCobro(id: string, motivo: string): Promise<Resultado<null>> {
  if (!z.uuid().safeParse(id).success) return fallo(null, 'No encontramos ese cobro. Recargá la página.')
  const m = Motivo.safeParse(motivo)
  if (!m.success) return fallo(null, 'Contá por qué se anula el cobro.')
  try {
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('cobros_anular', { p_id: id, p_motivo: m.data })
    refresh()
    if (error) return fallo(error, 'No se pudo anular el cobro.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo anular el cobro.')
  }
}

/** Alta rápida de un cliente desde Registrar cobro (clientes_alta_rapida, de G2). */
export async function altaRapidaCliente(entrada: { nombre: string; cuit: string | null }): Promise<Resultado<{ id: string; nombre: string; cuit: string | null }>> {
  const nombre = entrada.nombre.trim()
  if (!nombre) return fallo(null, 'Falta el nombre del cliente.')
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('clientes_alta_rapida', { p_nombre: nombre, p_cuit: entrada.cuit?.trim() || undefined })
    if (error) return fallo(error, 'No se pudo dar de alta el cliente.')
    const { data: c } = await supabase.from('clientes').select('id, nombre, cuit').eq('id', data as string).maybeSingle()
    return ok(c ?? { id: data as string, nombre, cuit: entrada.cuit?.trim() || null })
  } catch (e) {
    return fallo(e, 'No se pudo dar de alta el cliente.')
  }
}

const MedioFudo = z.object({
  id: z.uuid(), cuentaId: z.uuid().nullable(), noSuma: z.boolean(),
  /** T8: días que tarda en acreditarse (para la proyección). Sin él, no se toca. */
  diasAcreditacion: z.number().int().min(0).max(60).optional(),
})

/** Parámetros › Medios de pago: a qué cuenta va un medio (o que no suma en ninguna) y cuántos días tarda en acreditarse. */
export async function guardarMedioFudo(entrada: z.input<typeof MedioFudo>): Promise<Resultado<null>> {
  const p = MedioFudo.safeParse(entrada)
  if (!p.success) return fallo(null, 'Elegí la cuenta o marcá que no suma.')
  try {
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('cuentas_medios_fudo_guardar', {
      // Null saca la cuenta (los tipos generados no lo dicen, la función lo acepta).
      p_id: p.data.id, p_cuenta_id: p.data.cuentaId as string, p_no_suma: p.data.noSuma,
      p_dias_acreditacion: p.data.diasAcreditacion,
    })
    refresh()
    if (error) return fallo(error, 'No se pudo guardar el medio.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo guardar el medio.')
  }
}

// ---------------------------------------------------------------------------- tarjeta (G8)

const PagoResumen = z.object({
  fecha: Fecha,
  origen: z.uuid(),
  tarjeta: z.uuid(),
  importe: z.number().positive(),
  cuotas: z.array(z.uuid()).max(500),
  /** QA de G8: la parte que paga deuda que la tarjeta tenía al cargarla (sin cuotas). */
  deudaAnterior: z.number().nonnegative(),
})

/** Pagar el resumen de una tarjeta: un movimiento de la cuenta a la tarjeta que paga esas cuotas (movimientos_registrar valida). */
export async function pagarResumenTarjeta(entrada: z.input<typeof PagoResumen>): Promise<Resultado<string>> {
  const p = PagoResumen.safeParse(entrada)
  if (!p.success) return fallo(null, 'Elegí la cuenta, la fecha y las cuotas (o la deuda anterior) que paga el resumen.')
  const d = p.data
  try {
    const supabase = await createClientTipado()
    const { data, error } = await supabase.rpc('movimientos_registrar', {
      p_fecha: d.fecha, p_origen: d.origen, p_destino: d.tarjeta, p_importe: d.importe, p_tipo: 'pago_tarjeta', p_cuotas: d.cuotas,
      p_deuda_anterior: d.deudaAnterior,
    })
    refresh()
    if (error) return fallo(error, 'No se pudo registrar el pago del resumen.')
    return ok(data as string)
  } catch (e) {
    return fallo(e, 'No se pudo registrar el pago del resumen.')
  }
}

/** G9: «Entendido» en el aviso de cobros de Fudo de un mes cerrado. */
export async function avisoCobrosMesCerradoVisto(ids: string[]): Promise<Resultado<null>> {
  const validos = ids.filter(id => z.uuid().safeParse(id).success)
  if (validos.length === 0) return ok(null)
  try {
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('fudo_cobros_aviso_visto', { p_ids: validos })
    refresh()
    if (error) return fallo(error, 'No se pudo marcar el aviso como visto.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo marcar el aviso como visto.')
  }
}
