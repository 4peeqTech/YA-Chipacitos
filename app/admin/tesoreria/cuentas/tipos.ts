// Filas que devuelven cuentas_resumen y cuentas_movimientos (G4).

export interface CuentaResumen {
  id: string
  nombre: string
  tipo: string
  unidad: string | null
  razon_social_id: string | null
  banco: string | null
  alias_cbu: string | null
  saldo_inicial: number | null
  saldo_inicial_fecha: string | null
  activo: boolean
  /** Saldo de hoy. Null sin saldo inicial. */
  saldo: number | null
  ultimo_ajuste: string | null
}

export interface LineaCuenta {
  orden: number
  fecha: string
  tipo: 'saldo_inicial' | 'movimiento' | 'pago' | 'ajuste' | 'cheque' | 'cobro' | 'cobro_fudo'
  documento: 'cajas' | 'movimientos_cuentas' | 'pagos' | 'ajustes_saldo' | 'cheques' | 'cobros' | 'fudo_cobros_dia'
  documento_id: string
  descripcion: string
  importe: number
  /** Lo que queda en la cuenta después de esta línea. Null si está anulada. */
  acumulado: number | null
  anulado: boolean
  anulado_motivo: string | null
}

/** Pago que no mueve ninguna cuenta porque la forma no coincide con el tipo de la cuenta (cuentas_pagos_sin_cuenta). */
export interface PagoSinCuenta {
  pago_id: string
  gasto_id: string
  fecha: string
  monto: number
  forma_pago: string | null
  cuenta: string
  cuenta_id: string
  local: string
  proveedor: string
  motivo: string
}

export const TIPOS_LINEA: Record<LineaCuenta['tipo'], string> = {
  saldo_inicial: 'Saldo inicial',
  movimiento: 'Movimiento',
  pago: 'Pago',
  ajuste: 'Ajuste',
  cheque: 'Cheque',
  cobro: 'Cobro',
  cobro_fudo: 'Cobro Fudo',
}

/** G7: cómo están los cobros de Fudo (medios sin cuenta y la última importación). */
export interface CobrosFudoEstado {
  sinMapear: { local: string; medio: string; importe: number }[]
  /** La última importación buena de cualquier local. */
  ultimaOk: string | null
  /** Locales cuyo último intento falló. */
  conError: string[]
  /** G9: importaciones que cambiaron cobros de un mes cerrado y nadie marcó como vistas. */
  mesCerrado: { ids: string[]; locales: string[]; meses: string[] } | null
}

/** Lo que se puede usar para transferir entre cuentas o ajustar: con saldo inicial, activa y que no sea tarjeta. */
export function cuentaOperable(c: CuentaResumen): boolean {
  return c.activo && c.saldo_inicial != null && c.tipo !== 'tarjeta'
}

/** Se podría usar igual que las de arriba, pero todavía no le cargaron el saldo inicial. */
export function faltaSaldoInicial(c: CuentaResumen): boolean {
  return c.activo && c.saldo_inicial == null && c.tipo !== 'tarjeta'
}

/** T6: cuenta del plan a la que puede ir un ingreso (Pasivo o Patrimonio neto, imputable). */
export interface CuentaPlanIngreso {
  codigo: string
  nombre: string
  tipo: string | null
}
