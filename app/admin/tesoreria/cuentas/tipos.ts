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
  tipo: 'saldo_inicial' | 'movimiento' | 'pago' | 'ajuste' | 'cheque'
  documento: 'cajas' | 'movimientos_cuentas' | 'pagos' | 'ajustes_saldo' | 'cheques'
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
}

/** Lo que se puede usar para mover plata o ajustar: con saldo inicial, activa y que no sea tarjeta. */
export function cuentaOperable(c: CuentaResumen): boolean {
  return c.activo && c.saldo_inicial != null && c.tipo !== 'tarjeta'
}
