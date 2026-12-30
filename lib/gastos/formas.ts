// Formas de pago y cuentas (G4). Las reglas espejan la base:
// - qué pago mueve su cuenta: v_cuentas_movimientos (_forma_mueve_cuenta);
// - qué movimiento entre cuentas vale: movimientos_registrar.
// Si cambia una, cambia la otra (y su test en formas.test.mjs).

export type TipoCuenta = 'efectivo' | 'banco' | 'mercado_pago' | 'tarjeta' | 'otra'

export type TipoForma =
  | 'efectivo'
  | 'transferencia'
  | 'debito_automatico'
  | 'cheque_propio'
  | 'echeq_propio'
  | 'cheque_terceros'
  | 'echeq_terceros'
  | 'tarjeta'
  | 'saldo_a_favor'
  | 'cta_cte'
  /** Liquidación semanal (18-12): paga compras internas; la plata se movió con transferencias. */
  | 'liquidacion'

export type TipoMovimiento = 'transferencia' | 'rendicion_efectivo' | 'deposito' | 'extraccion' | 'pago_tarjeta'

export const TIPOS_CUENTA: Record<TipoCuenta, string> = {
  efectivo: 'Efectivo',
  banco: 'Banco',
  mercado_pago: 'Mercado Pago',
  tarjeta: 'Tarjeta',
  otra: 'Otra',
}

const BANCARIAS: TipoCuenta[] = ['banco', 'mercado_pago', 'otra']

/**
 * Por tipo de forma: etiqueta, qué cuenta lleva (null = ninguna) y si el pago
 * mueve esa cuenta al registrarse. El cheque propio lleva la cuenta emisora,
 * pero la mueve recién al debitarse (G6).
 */
export const TIPOS_FORMA: Record<TipoForma, { etiqueta: string; cuenta: TipoCuenta[] | null; mueve: boolean }> = {
  efectivo: { etiqueta: 'Efectivo', cuenta: ['efectivo'], mueve: true },
  transferencia: { etiqueta: 'Transferencia', cuenta: BANCARIAS, mueve: true },
  debito_automatico: { etiqueta: 'Débito automático', cuenta: BANCARIAS, mueve: true },
  cheque_propio: { etiqueta: 'Cheque propio', cuenta: ['banco'], mueve: false },
  echeq_propio: { etiqueta: 'E-Cheq propio', cuenta: ['banco'], mueve: false },
  cheque_terceros: { etiqueta: 'Cheque de terceros', cuenta: null, mueve: false },
  // G7: para cobrar. Para pagar se usa «Cheque de terceros», que toma los dos de la cartera.
  echeq_terceros: { etiqueta: 'E-Cheq de terceros', cuenta: null, mueve: false },
  tarjeta: { etiqueta: 'Tarjeta de crédito', cuenta: ['tarjeta'], mueve: true },
  saldo_a_favor: { etiqueta: 'Saldo a favor', cuenta: null, mueve: false },
  cta_cte: { etiqueta: 'Cuenta corriente', cuenta: null, mueve: false },
  liquidacion: { etiqueta: 'Liquidación', cuenta: null, mueve: false },
}

export const TIPOS_MOVIMIENTO: Record<Exclude<TipoMovimiento, 'pago_tarjeta'>, { etiqueta: string; ayuda: string }> = {
  rendicion_efectivo: { etiqueta: 'Rendición de efectivo', ayuda: 'El efectivo que un local le lleva a la fábrica.' },
  transferencia: { etiqueta: 'Transferencia', ayuda: 'Entre dos cuentas cualesquiera.' },
  deposito: { etiqueta: 'Depósito', ayuda: 'De una caja a un banco o a Mercado Pago.' },
  extraccion: { etiqueta: 'Extracción', ayuda: 'De un banco o Mercado Pago a una caja.' },
}

/** Una forma que no está en la tabla no tiene tipo: no mueve nada (el pago queda «sin cuenta»). */
export function mueveCuenta(tipo: TipoForma | null | undefined): boolean {
  return tipo ? TIPOS_FORMA[tipo].mueve : false
}

/**
 * Si un pago mueve la cuenta que tiene: la forma mueve y el tipo de la cuenta es
 * uno de los que pide (_forma_mueve_cuenta en la base). Si no coincide (Fudo pone
 * la caja del local también a débito y transferencia), el pago queda «sin cuenta».
 */
export function pagoMueveCuenta(forma: TipoForma | null | undefined, cuenta: string): boolean {
  if (!forma || !mueveCuenta(forma)) return false
  return !!cuentaQuePide(forma)?.includes(cuenta as TipoCuenta)
}

export function cuentaQuePide(tipo: TipoForma): TipoCuenta[] | null {
  return TIPOS_FORMA[tipo].cuenta
}

export function cuentasParaForma<C extends { tipo: string }>(tipo: TipoForma, cuentas: C[]): C[] {
  const pide = cuentaQuePide(tipo)
  return pide ? cuentas.filter((c) => pide.includes(c.tipo as TipoCuenta)) : []
}

type CuentaMov = { nombre: string; tipo: string; saldo_inicial: number | null }

/** Los mismos rechazos que movimientos_registrar (salvo fechas), para avisar antes de guardar. */
export function validarMovimiento(m: {
  tipo: TipoMovimiento
  origen: (CuentaMov & { id: string }) | null
  destino: (CuentaMov & { id: string }) | null
  importe: number | null
}): string | null {
  const { tipo, origen: o, destino: d, importe } = m
  if (!o || !d) return 'Elegí de qué cuenta sale y en cuál entra.'
  if (o.id === d.id) return 'Elegí dos cuentas distintas.'
  if (importe == null || !(importe > 0)) return 'El importe tiene que ser mayor que cero.'
  for (const c of [o, d]) {
    if (c.saldo_inicial == null) return `Cargá el saldo inicial de ${c.nombre} en Parámetros › Cuentas.`
  }
  if (o.tipo === 'tarjeta' || d.tipo === 'tarjeta') return 'Las tarjetas se mueven desde Tarjeta de crédito.'
  if (tipo === 'rendicion_efectivo' && (o.tipo !== 'efectivo' || d.tipo !== 'efectivo')) {
    return 'La rendición de efectivo va de una caja a otra.'
  }
  if (tipo === 'deposito' && (o.tipo !== 'efectivo' || d.tipo === 'efectivo')) {
    return 'El depósito sale de una caja y entra en un banco o en Mercado Pago.'
  }
  if (tipo === 'extraccion' && (o.tipo === 'efectivo' || d.tipo !== 'efectivo')) {
    return 'La extracción sale de un banco o de Mercado Pago y entra en una caja.'
  }
  return null
}

/** T6: tipos del plan a los que puede ir un ingreso (aportes, préstamos): no van al resultado. */
export const TIPOS_PLAN_INGRESO = ['Patrimonial · Pasivo', 'Patrimonio neto'] as const

/**
 * Las cuentas de esos tipos que son plata que entra: Capital y aportes y las de Deudas financieras (2.4),
 * en cualquiera de sus categorías. El resto (Retiros del socio, Sueldos a pagar…) no se ofrece.
 * El mismo criterio está en la base: _plan_cuenta_es_ingreso (20261231170000).
 */
export function esCuentaDeIngreso(codigo: string): boolean {
  return codigo === '3.2.01.01' || /^2\.4\.\d+\.\d+$/.test(codigo)
}

/** Los mismos rechazos que ingresos_registrar (salvo fechas), para avisar antes de guardar. */
export function validarIngreso(m: {
  destino: CuentaMov | null
  cuentaPlan: { codigo: string; nombre: string } | null
  importe: number | null
}): string | null {
  const { destino: d, cuentaPlan: pc, importe } = m
  if (!d) return 'Elegí en qué cuenta entra la plata.'
  if (importe == null || !(importe > 0)) return 'El importe tiene que ser mayor que cero.'
  if (!pc) return 'Elegí de dónde viene la plata (la cuenta del plan).'
  if (!esCuentaDeIngreso(pc.codigo)) {
    return `Un ingreso es un aporte o un préstamo: elegí Capital y aportes o una cuenta de Deudas financieras, no ${pc.nombre}.`
  }
  if (d.saldo_inicial == null) return `Cargá el saldo inicial de ${d.nombre} en Parámetros › Cuentas.`
  if (d.tipo === 'tarjeta') return 'A una tarjeta no entra un ingreso: elegí un banco, una caja o Mercado Pago.'
  return null
}

/**
 * Las formas que se ofrecen en un gasto. Si el que se edita tiene una que se apagó,
 * también esa: la base la acepta mientras no se cambie (_forma_pago_exigir_activa).
 */
export function opcionesForma(activas: string[], actual?: string | null): { value: string; label: string }[] {
  const opciones = activas.map(f => ({ value: f, label: f }))
  if (actual && !activas.includes(actual)) opciones.push({ value: actual, label: `${actual} (la que tenía)` })
  return opciones
}
