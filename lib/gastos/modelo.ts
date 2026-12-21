// Modelo de la sección Gastos: armado de filas, filtros en la URL, validación de
// los formularios, pagos, pendientes y gastos que se repiten. Funciones puras,
// sin React ni Supabase: `npx tsx lib/gastos/_check_modelo.ts`.

import { codigoPedido } from '@/lib/compras/codigos'
import type { Database } from '@/lib/database.types'
import { usoGastosDe, type UsoGastos } from './plan'
import {
  DESGLOSE_VACIO, esTipoComprobante, faltaParaCreditoFiscal, periodoDe, validarReparto, validarVencimientos,
  type Desglose, type LineaReparto, type ModoReparto, type TipoComprobante, type Vencimiento,
} from './carga'

export type GastoFila = Database['public']['Views']['v_gastos']['Row']

/** Lo que el formulario necesita de un proveedor: la cuenta y el plazo proponen valores (G3). */
export interface ProveedorGasto {
  id: string
  nombre: string
  estado: string
  cuenta: string | null
  plazo_dias: number | null
  plazos_cuotas: number[] | null
}

// El estado lo calcula la base con la suma de pagos vigentes (gastos_pagos).
// 'Anulado': cancelado en Fudo, o el mes de un gasto que se repite que se
// eliminó; no suma en ningún total.
export type EstadoGasto = 'Pendiente de pago' | 'Parcial' | 'Pagado' | 'Anulado'

export function aEstadoGasto(v: string | null): EstadoGasto {
  return v === 'Pagado' || v === 'Parcial' || v === 'Anulado' ? v : 'Pendiente de pago'
}

/** Un gasto con los null de la vista ya resueltos. */
export interface GastoVista {
  id: string
  /** Lo principal (proveedor, o la descripción de Fudo) y lo secundario (la cuenta). */
  titulo: string
  subtitulo: string
  /** Los datos que manda Fudo, si vino de ahí. */
  fudo: { descripcion: string | null; categoria: string | null; proveedor: string | null; revisar: boolean } | null
  /** 22-12: la cuenta la eligió el local (Goya, Ituzaingó): Administración la confirma o la cambia. */
  revisarCuenta: boolean
  /** Generado por un gasto que se repite: su plantilla y si el monto está por confirmar. */
  recurrente: { id: string; periodo: string | null; aConfirmar: boolean } | null
  fecha: string
  local: string
  /** Cuenta del plan ('' = sin clasificar, solo los de Fudo). */
  cuenta: string
  cuentaNombre: string
  /** 'otro_pago': mueve plata pero no es gasto (retiros, bienes de uso…). */
  usoGastos: UsoGastos | null
  /** La puso una equivalencia de Fudo (no una persona). */
  cuentaAutomatica: boolean
  /** Del plan, según la cuenta. */
  rubro: string
  categoria: string
  proveedorId: string | null
  proveedor: string | null
  monto: number
  /** Suma de los pagos vigentes. */
  pagado: number
  /** Lo que falta pagar. */
  saldo: number
  formaPago: string
  estado: EstadoGasto
  observaciones: string
  fechaVencimiento: string | null
  vencido: boolean
  origen: OrigenGasto
  /** Cantidad de pagos vigentes y de archivos adjuntos. */
  pagos: number
  adjuntos: number
  /** Del último pago vigente. */
  ultimoPagoForma: string | null
  fechaPago: string | null
  caja: string | null
  comprobanteUrl: string | null
  pagadoPor: string | null
  creadoPor: string | null
  /** La factura de compras de la que salió (F5), si salió de una. */
  factura: { id: string; numero: string; codigoPedido: string | null; pedidoId: string | null } | null
  // G3
  /** null en los gastos cargados antes de G3, los de Fudo y los de facturas. */
  comprobante: { tipo: TipoComprobante; numero: string | null; motivo: string | null } | null
  desglose: Desglose | null
  sinProveedorMotivo: string | null
  /** Período de imputación (AAAA-MM). */
  periodo: string
  /** −1 en una nota de crédito. */
  signo: 1 | -1
  /** Lo que el gasto le cuesta a las unidades (sin IVA si son RI); negativo en una NC. */
  costo: number
  reparto: { unidad: string; porcentaje: number | null; importe: number | null }[]
  vencimientos: { nro: number; fecha: string | null; importe: number }[]
  anulado: { en: string; motivo: string | null; por: string | null } | null
  /**
   * G9. 'gasto': de Fudo, de un mes cerrado; no suma hasta que se elige el mes.
   * 'cambio': Fudo trajo un cambio para un gasto de un mes cerrado; se aplica al reabrirlo.
   * mesFudo: el mes de la fecha que manda Fudo; mesGasto: el período del gasto.
   */
  espera: { tipo: 'gasto' | 'cambio'; mesFudo: string; mesGasto: string } | null
}

/**
 * Qué se lee primero en una lista. Uno de Fudo: su descripción (o su
 * proveedor o categoría de Fudo) y, abajo, la cuenta de la app o "Sin clasificar".
 */
function titulos(g: GastoFila, fudo: GastoVista['fudo']): { titulo: string; subtitulo: string } {
  if (fudo) {
    const titulo = g.proveedor_nombre ?? fudo.descripcion ?? fudo.proveedor ?? fudo.categoria ?? 'Gasto de Fudo'
    const deFudo = [fudo.proveedor, fudo.categoria].filter(v => v && v !== titulo).join(' · ')
    return { titulo, subtitulo: [g.cuenta_nombre ?? 'Sin clasificar', deFudo].filter(Boolean).join(' · ') }
  }
  // Uno que se repite: la primera línea de las observaciones es el nombre de la plantilla.
  const nombrePlantilla = g.origen === 'recurrente' ? (g.observaciones ?? '').split('\n')[0].trim() : ''
  if (nombrePlantilla) {
    return { titulo: nombrePlantilla, subtitulo: [g.proveedor_nombre, g.cuenta_nombre].filter(Boolean).join(' · ') }
  }
  // Cargado por el local (20-12): lo que escribió el local, y abajo la cuenta o «Sin clasificar».
  if (g.origen === 'local') {
    const detalle = (g.observaciones ?? '').split('\n')[0].trim()
    return {
      titulo: g.proveedor_nombre ?? (detalle || 'Gasto del local'),
      subtitulo: [g.cuenta_nombre ?? 'Sin clasificar', 'cargado por el local'].join(' · '),
    }
  }
  return {
    titulo: g.proveedor_nombre ?? g.cuenta_nombre ?? '—',
    subtitulo: (g.proveedor_nombre ? g.cuenta_nombre : g.rubro) ?? '',
  }
}

// ---------------------------------------------------------------------------
// Gastos que se repiten (plantillas).
// ---------------------------------------------------------------------------

export type RecurrenteFila = Database['public']['Views']['v_gastos_recurrentes']['Row']

export interface FormRecurrente {
  nombre: string
  local: string
  cuenta: string
  proveedorId: string
  monto: number | null
  montoVariable: boolean
  formaPago: string
  diaDelMes: number | null
  /** null = sin vencimiento. */
  diasParaVencer: number | null
  desde: string
  /** '' = sin fin. */
  hasta: string
  observaciones: string
}

export function formRecurrenteInicial(r: RecurrenteFila | null, hoy: string, formaPago = ''): FormRecurrente {
  if (r) {
    return {
      nombre: r.nombre ?? '', local: r.local ?? '', cuenta: r.cuenta ?? '',
      proveedorId: r.proveedor_id ?? '', monto: r.monto == null ? null : Number(r.monto), montoVariable: r.monto_variable ?? false,
      formaPago: r.forma_pago ?? '', diaDelMes: r.dia_del_mes, diasParaVencer: r.dias_para_vencer,
      desde: r.desde ?? hoy, hasta: r.hasta ?? '', observaciones: r.observaciones ?? '',
    }
  }
  return {
    nombre: '', local: '', cuenta: '', proveedorId: '', monto: null, montoVariable: false, formaPago,
    diaDelMes: Number(hoy.slice(8, 10)) || 1, diasParaVencer: null, desde: hoy, hasta: '', observaciones: '',
  }
}

export type CampoRecurrente = keyof FormRecurrente

export function validarRecurrente(f: FormRecurrente): { campo: CampoRecurrente; mensaje: string } | null {
  if (!f.nombre.trim()) return { campo: 'nombre', mensaje: 'Poné un nombre, por ejemplo "Alquiler San Lorenzo".' }
  if (!f.local) return { campo: 'local', mensaje: 'Elegí el local.' }
  if (!f.cuenta) return { campo: 'cuenta', mensaje: 'Elegí la cuenta.' }
  if (!f.proveedorId) return { campo: 'proveedorId', mensaje: 'Elegí el proveedor (si no está, dalo de alta).' }
  if (f.monto == null || f.monto <= 0) return { campo: 'monto', mensaje: 'Cargá el monto: tiene que ser mayor a $ 0.' }
  if (!f.formaPago) return { campo: 'formaPago', mensaje: 'Elegí la forma de pago.' }
  if (f.diaDelMes == null || f.diaDelMes < 1 || f.diaDelMes > 31 || !Number.isInteger(f.diaDelMes)) {
    return { campo: 'diaDelMes', mensaje: 'El día del mes va del 1 al 31.' }
  }
  if (f.diasParaVencer != null && (f.diasParaVencer < 0 || f.diasParaVencer > 120 || !Number.isInteger(f.diasParaVencer))) {
    return { campo: 'diasParaVencer', mensaje: 'Los días para vencer van de 0 a 120.' }
  }
  if (!f.desde) return { campo: 'desde', mensaje: 'Elegí desde cuándo se repite.' }
  if (f.hasta && f.hasta < f.desde) return { campo: 'hasta', mensaje: 'La fecha de fin no puede ser antes del inicio.' }
  return null
}

/** "el 10 de cada mes", "el último día de cada mes" (el 31). */
export function textoDia(dia: number | null): string {
  if (!dia) return '—'
  if (dia >= 31) return 'el último día de cada mes'
  return dia > 28 ? `el ${dia} de cada mes (o el último, si el mes es más corto)` : `el ${dia} de cada mes`
}

/** `pedidoDeFactura` (factura → pedido) sirve para linkear el pedido; v_gastos solo trae su número. */
const num = (v: number | null | undefined) => (v == null ? null : Number(v))

export function armarGastos(filas: GastoFila[], pedidoDeFactura: Record<string, string> = {}): GastoVista[] {
  const res: GastoVista[] = []
  for (const g of filas) {
    if (!g.id) continue
    const monto = Number(g.monto ?? 0)
    const pagado = Number(g.pagado ?? 0)
    const fudo = g.origen === 'fudo'
      ? { descripcion: g.fudo_descripcion, categoria: g.fudo_categoria, proveedor: g.fudo_proveedor, revisar: g.fudo_revisar ?? false }
      : null
    res.push({
      id: g.id,
      ...titulos(g, fudo),
      fudo,
      revisarCuenta: g.revisar_cuenta === true,
      recurrente: g.recurrente_id ? { id: g.recurrente_id, periodo: g.periodo, aConfirmar: g.a_confirmar ?? false } : null,
      fecha: g.fecha ?? '',
      local: g.local ?? '—',
      cuenta: g.cuenta ?? '',
      cuentaNombre: g.cuenta_nombre ?? '',
      usoGastos: usoGastosDe(g.uso_gastos),
      cuentaAutomatica: g.cuenta_automatica ?? false,
      rubro: g.rubro ?? '',
      categoria: g.categoria ?? '',
      proveedorId: g.proveedor_id,
      proveedor: g.proveedor_nombre,
      monto,
      pagado,
      saldo: g.saldo == null ? redondear(Math.max(monto - pagado, 0)) : Number(g.saldo),
      formaPago: g.forma_pago ?? '',
      estado: aEstadoGasto(g.estado),
      observaciones: g.observaciones ?? '',
      fechaVencimiento: g.fecha_vencimiento,
      vencido: g.vencido ?? false,
      origen: aOrigen(g.origen),
      pagos: Number(g.pagos ?? 0),
      adjuntos: Number(g.adjuntos ?? 0),
      ultimoPagoForma: g.ultimo_pago_forma,
      fechaPago: g.fecha_pago,
      caja: g.caja,
      comprobanteUrl: g.comprobante_url,
      pagadoPor: g.pagado_por_nombre,
      creadoPor: g.creado_por_nombre,
      factura: g.factura_id
        ? {
          id: g.factura_id,
          numero: g.factura_numero ?? '—',
          codigoPedido: g.factura_pedido_numero == null ? null : codigoPedido(g.factura_pedido_numero),
          pedidoId: pedidoDeFactura[g.factura_id] ?? null,
        }
        : null,
      comprobante: esTipoComprobante(g.comprobante_tipo)
        ? { tipo: g.comprobante_tipo, numero: g.comprobante_numero, motivo: g.comprobante_motivo }
        : null,
      desglose: g.neto == null ? null : {
        neto: num(g.neto), iva21: num(g.iva_21), iva105: num(g.iva_10_5), iva27: num(g.iva_27),
        percepIva: num(g.percep_iva), percepIibb: num(g.percep_iibb), otros: num(g.otros_impuestos),
      },
      sinProveedorMotivo: g.sin_proveedor_motivo,
      periodo: g.periodo ?? periodoDe(g.fecha ?? ''),
      signo: g.signo === -1 ? -1 : 1,
      costo: Number(g.costo ?? 0),
      reparto: Array.isArray(g.reparto) ? (g.reparto as { unidad: string; porcentaje: number | null; importe: number | null }[]) : [],
      vencimientos: Array.isArray(g.vencimientos) ? (g.vencimientos as { nro: number; fecha: string | null; importe: number }[]) : [],
      anulado: g.anulado_en ? { en: g.anulado_en, motivo: g.anulado_motivo, por: g.anulado_por_nombre } : null,
      espera: g.en_espera && g.estado !== 'Anulado'
        ? { tipo: 'gasto', mesFudo: (g.fecha ?? '').slice(0, 7), mesGasto: (g.periodo || g.fecha || '').slice(0, 7) }
        : g.fudo_espera != null
          ? { tipo: 'cambio', mesFudo: fechaDeFudo(g.fudo_espera).slice(0, 7) || (g.fecha ?? '').slice(0, 7), mesGasto: (g.periodo || g.fecha || '').slice(0, 7) }
          : null,
    })
  }
  return res.sort((a, b) => b.fecha.localeCompare(a.fecha))
}

export const pendiente = (g: Pick<GastoVista, 'estado'>) => g.estado === 'Pendiente de pago' || g.estado === 'Parcial'

// ---------------------------------------------------------------------------
// Lista de Gastos: filtros y totales.
// ---------------------------------------------------------------------------

// Los filtros viven en la URL y los aplica la base (gastos_listar): la lista
// llega filtrada y paginada.

export const POR_PAGINA = 50

/** 'espera' (G9): los de Fudo de un mes cerrado, de cualquier fecha. */
export type FiltroEstadoGasto = 'todos' | 'pendientes' | 'pagados' | 'anulados' | 'espera'
const ESTADOS_FILTRO: readonly FiltroEstadoGasto[] = ['todos', 'pendientes', 'pagados', 'anulados', 'espera']

/** 'local' (20-12): gastos en efectivo que carga el local sin Fudo (Goya, Ituzaingó). */
export type OrigenGasto = 'manual' | 'factura' | 'fudo' | 'recurrente' | 'local'
const ORIGENES: readonly OrigenGasto[] = ['manual', 'factura', 'fudo', 'recurrente', 'local']

function aOrigen(v: string | null): OrigenGasto {
  return ORIGENES.includes(v as OrigenGasto) ? (v as OrigenGasto) : 'manual'
}

export interface FiltrosLista {
  /** '' en los dos = todo el período. */
  desde: string
  hasta: string
  estado: FiltroEstadoGasto
  local: string
  q: string
  origen: OrigenGasto | ''
  /** '' todo · 'sin' sin clasificar · 'otros' lo que no es gasto · 'internas' compras a la fábrica · 'credito_fiscal' solo crédito fiscal · un código (y lo que cuelga de él). */
  cuenta: string
  /** Desde 1. */
  pagina: number
}

const FECHA = /^\d{4}-\d{2}-\d{2}$/
// 'internas' (18-12) y 'credito_fiscal' (20-12): sin ellos el filtro se descartaba y mostraba todo.
const FILTRO_CUENTA = /^(sin|otros|internas|credito_fiscal|\d+(\.\d+)*)$/
const dos = (n: number) => String(n).padStart(2, '0')

/** El mes calendario de `hoy` (YYYY-MM-DD). */
export function mesDe(hoy: string): { desde: string; hasta: string } {
  const [anio, mes] = hoy.split('-').map(Number)
  const ultimo = new Date(anio, mes, 0).getDate()
  return { desde: `${anio}-${dos(mes)}-01`, hasta: `${anio}-${dos(mes)}-${dos(ultimo)}` }
}

type Params = Record<string, string | string[] | undefined>
const uno = (v: string | string[] | undefined) => (Array.isArray(v) ? v[0] : v) ?? ''

/** Sin fechas en la URL = el mes de hoy. `periodo=todo` = sin límite de fechas. */
export function leerFiltros(p: Params, hoy: string): FiltrosLista {
  const mes = mesDe(hoy)
  const desde = FECHA.test(uno(p.desde)) ? uno(p.desde) : ''
  const hasta = FECHA.test(uno(p.hasta)) ? uno(p.hasta) : ''
  const todo = uno(p.periodo) === 'todo'
  const estado = uno(p.estado) as FiltroEstadoGasto
  const origen = uno(p.origen) as OrigenGasto
  const pagina = Number.parseInt(uno(p.pagina), 10)
  return {
    desde: desde || hasta || todo ? desde : mes.desde,
    hasta: desde || hasta || todo ? hasta : mes.hasta,
    estado: ESTADOS_FILTRO.includes(estado) ? estado : 'todos',
    local: uno(p.local).trim(),
    q: uno(p.q).trim().slice(0, 100),
    origen: ORIGENES.includes(origen) ? origen : '',
    cuenta: FILTRO_CUENTA.test(uno(p.cuenta)) ? uno(p.cuenta) : '',
    pagina: Number.isFinite(pagina) && pagina > 1 ? pagina : 1,
  }
}

/** La inversa de leerFiltros: lo que va en la URL (sin los valores por defecto). */
export function paramsDeFiltros(f: FiltrosLista, hoy: string): string {
  const s = new URLSearchParams()
  const mes = mesDe(hoy)
  if (!f.desde && !f.hasta) s.set('periodo', 'todo')
  else if (f.desde !== mes.desde || f.hasta !== mes.hasta) {
    if (f.desde) s.set('desde', f.desde)
    if (f.hasta) s.set('hasta', f.hasta)
  }
  if (f.estado !== 'todos') s.set('estado', f.estado)
  if (f.local) s.set('local', f.local)
  if (f.q.trim()) s.set('q', f.q.trim())
  if (f.origen) s.set('origen', f.origen)
  if (f.cuenta) s.set('cuenta', f.cuenta)
  if (f.pagina > 1) s.set('pagina', String(f.pagina))
  return s.toString()
}

/** Si algo difiere de lo que muestra la pantalla al entrar (el mes de hoy, todo). */
export function hayFiltros(f: FiltrosLista, hoy: string): boolean {
  return paramsDeFiltros({ ...f, pagina: 1 }, hoy) !== ''
}

export interface ResumenGastos {
  /** Todo lo que se debe hoy, sin mirar el período: es la plata que falta pagar. */
  pendiente: number
  pendientesCount: number
  /** Lo que se pagó dentro del período (por fecha de pago). */
  pagadoPeriodo: number
  /** Lo que se gastó en el período (por fecha del gasto), sin lo que no es gasto. */
  totalPeriodo: number
  gastosPeriodo: number
  /** Lo que salió en el período sin ser gasto (retiros, bienes de uso, capital de préstamos…). */
  otrosPeriodo: number
  otrosCount: number
  /** Etapa 0: compras de los locales a la fábrica del período (van aparte: se pagan con la liquidación). */
  internasPeriodo: number
  internasCount: number
  /** Lo que falta liquidar de las compras internas, de cualquier fecha. No suma en «pendiente». */
  internasPendiente: number
  /** 20-12: comprobantes solo para el crédito fiscal del período (suman en la posición de IVA; no son gasto). */
  creditoFiscalPeriodo: number
  creditoFiscalCount: number
  /** Del período, los de Fudo que todavía no tienen cuenta. */
  sinClasificarCount: number
  /** G9: los de Fudo en espera por un mes cerrado (de cualquier fecha): no suman hasta elegir el mes. */
  esperaCount: number
  /** G9: cambios de Fudo a gastos de meses cerrados, sin aplicar (el gasto sí suma). */
  cambiosEsperaCount: number
  /** Suma de lo que muestra la lista con todos los filtros. */
  filtradoTotal: number
}

/** El jsonb de gastos_resumen. */
export function leerResumen(j: unknown): ResumenGastos {
  const o = (j && typeof j === 'object' ? j : {}) as Record<string, unknown>
  const n = (k: string) => {
    const v = Number(o[k] ?? 0)
    return Number.isFinite(v) ? redondear(v) : 0
  }
  return {
    pendiente: n('pendiente'),
    pendientesCount: n('pendientes_count'),
    pagadoPeriodo: n('pagado_periodo'),
    totalPeriodo: n('total_periodo'),
    gastosPeriodo: n('gastos_periodo'),
    otrosPeriodo: n('otros_periodo'),
    otrosCount: n('otros_count'),
    internasPeriodo: n('internas_periodo'),
    internasCount: n('internas_count'),
    internasPendiente: n('internas_pendiente'),
    creditoFiscalPeriodo: n('credito_fiscal_periodo'),
    creditoFiscalCount: n('credito_fiscal_count'),
    sinClasificarCount: n('sin_clasificar_count'),
    filtradoTotal: n('filtrado_total'),
    esperaCount: n('espera_count'),
    cambiosEsperaCount: n('cambios_espera_count'),
  }
}

/** La fecha del ítem de Fudo guardado en fudo_espera ('' si no tiene). */
function fechaDeFudo(j: unknown): string {
  const f = j && typeof j === 'object' && !Array.isArray(j) ? (j as Record<string, unknown>).fecha : null
  return typeof f === 'string' ? f : ''
}

function redondear(n: number): number {
  return Math.round(n * 100) / 100
}

// ---------------------------------------------------------------------------
// Formulario del gasto.
// ---------------------------------------------------------------------------

export interface FormGasto {
  fecha: string
  local: string
  /** Código de la cuenta del plan. */
  cuenta: string
  proveedorId: string
  monto: number | null
  formaPago: string
  observaciones: string
  /** '' = sin vencimiento. */
  fechaVencimiento: string
  /** Solo en el alta: cargarlo ya pagado. */
  yaPagado: boolean
  fechaPago: string
  caja: string
  // G3
  /** '' = sin dato (gastos viejos, de Fudo o de facturas): no se manda. */
  comprobanteTipo: TipoComprobante | ''
  comprobanteNumero: string
  comprobanteMotivo: string
  desglose: Desglose
  sinProveedor: boolean
  sinProveedorMotivo: string
  /** AAAA-MM; '' = el mes de la fecha. */
  periodo: string
  repartir: boolean
  repartoModo: ModoReparto
  reparto: LineaReparto[]
  vencimientos: Vencimiento[]
  /** Si el gasto ya tiene pagos, cambiarlo pide motivo. */
  motivoCambio: string
}

export function formInicial(g: GastoVista | null, hoy: string, defaults: { local?: string; formaPago?: string } = {}): FormGasto {
  if (g) {
    const modo: ModoReparto = g.reparto.some(r => r.importe != null) ? 'importe' : 'porcentaje'
    return {
      fecha: g.fecha, local: g.local, cuenta: g.cuenta, proveedorId: g.proveedorId ?? '',
      monto: g.monto, formaPago: g.formaPago, observaciones: g.observaciones,
      fechaVencimiento: g.fechaVencimiento ?? '', yaPagado: false, fechaPago: hoy, caja: '',
      comprobanteTipo: g.comprobante?.tipo ?? '',
      comprobanteNumero: g.comprobante?.numero ?? '',
      comprobanteMotivo: g.comprobante?.motivo ?? '',
      desglose: g.desglose ?? DESGLOSE_VACIO,
      sinProveedor: !g.proveedorId && !!g.sinProveedorMotivo,
      sinProveedorMotivo: g.sinProveedorMotivo ?? '',
      periodo: g.periodo === periodoDe(g.fecha) ? '' : g.periodo,
      repartir: g.reparto.length > 0,
      repartoModo: modo,
      reparto: g.reparto.map(r => ({ unidad: r.unidad, valor: modo === 'importe' ? r.importe : r.porcentaje })),
      vencimientos: g.vencimientos.length
        ? g.vencimientos.map(v => ({ fecha: v.fecha ?? '', importe: Number(v.importe) }))
        : [{ fecha: g.fechaVencimiento ?? '', importe: g.monto }],
      motivoCambio: '',
    }
  }
  return {
    fecha: hoy, local: defaults.local ?? '', cuenta: '', proveedorId: '', monto: null,
    formaPago: defaults.formaPago ?? '', observaciones: '', fechaVencimiento: '', yaPagado: false, fechaPago: hoy, caja: '',
    comprobanteTipo: 'A', comprobanteNumero: '', comprobanteMotivo: '', desglose: DESGLOSE_VACIO,
    sinProveedor: false, sinProveedorMotivo: '', periodo: '', repartir: false, repartoModo: 'porcentaje', reparto: [],
    vencimientos: [{ fecha: '', importe: null }], motivoCambio: '',
  }
}

export type CampoGasto = 'fecha' | 'local' | 'cuenta' | 'monto' | 'formaPago' | 'fechaVencimiento' | 'fechaPago' | 'caja'
  | 'proveedor' | 'comprobante' | 'desglose' | 'periodo' | 'reparto' | 'vencimientos' | 'motivoCambio'

/** `deFudo`: se puede guardar sin cuenta (entra así de Fudo). */
export function validarGasto(
  f: FormGasto, esNuevo: boolean, deFudo = false,
  // G3: candado = de una factura o de Fudo (el proveedor no se toca); conPagos = cambiarlo pide motivo.
  // soloIva (21-12): la cuenta es de crédito fiscal y se ve el bloque del comprobante: Factura A con neto e IVA.
  opciones: { candado?: boolean; conPagos?: boolean; pideComprobante?: boolean; soloIva?: boolean } = {},
): { campo: CampoGasto; mensaje: string } | null {
  if (!f.fecha) return { campo: 'fecha', mensaje: 'Elegí la fecha del gasto.' }
  if (!f.local) return { campo: 'local', mensaje: 'Elegí el local al que corresponde el gasto.' }
  // El proveedor antes que la cuenta: elegirlo la completa sola.
  if (!opciones.candado) {
    if (!f.proveedorId && (esNuevo || f.comprobanteTipo) && !(f.sinProveedor && f.sinProveedorMotivo.trim())) {
      return { campo: 'proveedor', mensaje: f.sinProveedor ? 'Contá por qué no hay proveedor.' : 'Elegí el proveedor, o marcá «Sin proveedor» y contá por qué.' }
    }
  }
  if (!f.cuenta && !deFudo) return { campo: 'cuenta', mensaje: 'Elegí la cuenta.' }
  if (f.monto == null || f.monto <= 0) return { campo: 'monto', mensaje: 'Cargá el monto: tiene que ser mayor a $ 0.' }
  if (!f.formaPago) return { campo: 'formaPago', mensaje: 'Elegí la forma de pago.' }
  if (opciones.pideComprobante || f.comprobanteTipo) {
    if (!f.comprobanteTipo) return { campo: 'comprobante', mensaje: 'Elegí el tipo de comprobante.' }
    if (['A', 'B', 'C', 'NC'].includes(f.comprobanteTipo) && !f.comprobanteNumero.trim()) {
      return { campo: 'comprobante', mensaje: 'Falta el número del comprobante.' }
    }
    // 22-12 (Nico): el motivo de «sin factura» es opcional.
  }
  if (opciones.soloIva) {
    const falta = faltaParaCreditoFiscal(f.comprobanteTipo, f.desglose)
    if (falta) return falta
  }
  if (f.periodo && !/^\d{4}-(0[1-9]|1[0-2])$/.test(f.periodo)) return { campo: 'periodo', mensaje: 'El período va como AAAA-MM.' }
  if (f.repartir) {
    const e = validarReparto(f.reparto, f.repartoModo, f.monto)
    if (e) return { campo: 'reparto', mensaje: e }
  }
  // Una NC no muestra vencimientos: se guarda con uno solo, su fecha y el monto.
  if (f.comprobanteTipo !== 'NC') {
    const ev = validarVencimientos(f.vencimientos, f.monto)
    if (ev) return { campo: 'vencimientos', mensaje: ev }
    if (f.vencimientos.some(v => v.fecha && v.fecha < f.fecha)) {
      return { campo: 'vencimientos', mensaje: 'Un vencimiento no puede ser antes de la fecha del gasto.' }
    }
  }
  if (!esNuevo && opciones.conPagos && !f.motivoCambio.trim()) {
    return { campo: 'motivoCambio', mensaje: 'Este gasto ya tiene pagos: contá por qué lo cambiás.' }
  }
  if (esNuevo && f.yaPagado) {
    if (!f.fechaPago) return { campo: 'fechaPago', mensaje: 'Elegí la fecha en que se pagó.' }
    if (!f.caja) return { campo: 'caja', mensaje: 'Elegí de qué caja salió la plata.' }
  }
  return null
}

/** Si el formulario difiere de lo guardado (para pedir confirmación al cerrar). */
export function hayCambios(f: FormGasto, inicial: FormGasto): boolean {
  return (Object.keys(f) as (keyof FormGasto)[])
    .filter(k => k !== 'motivoCambio')
    .some(k => (typeof f[k] === 'object' ? JSON.stringify(f[k]) !== JSON.stringify(inicial[k]) : f[k] !== inicial[k]))
}

/** Lo que no se puede tocar de un gasto que salió de una factura. */
export function bloqueoFactura(g: GastoVista | null): string | null {
  if (!g?.factura) return null
  return `Salió de la factura ${g.factura.numero}${g.factura.codigoPedido ? ` (${g.factura.codigoPedido})` : ''}: el monto y el proveedor se corrigen en la factura.`
}

/** G3 (D4): por qué no se puede anular (null = se puede). */
export function motivoNoAnular(g: GastoVista): string | null {
  if (g.estado === 'Anulado') return 'Este gasto ya está anulado.'
  if (g.factura) {
    return `Este gasto salió de la factura ${g.factura.numero}: no se anula desde acá. Si la factura está mal, anulala desde Compras › Facturas.`
  }
  if (g.origen === 'fudo') return 'Este gasto viene de Fudo: no se anula desde acá. Si está mal, se anula en Fudo.'
  if (g.pagos > 0) return 'Este gasto tiene pagos registrados: anulalos antes de anular el gasto.'
  return null
}

// ---------------------------------------------------------------------------
// Pagos y adjuntos de un gasto.
// ---------------------------------------------------------------------------

export type PagoFila = Database['public']['Views']['v_gastos_pagos']['Row']
export type AdjuntoFila = Database['public']['Tables']['gastos_adjuntos']['Row']

export interface PagoVista {
  /** Clave de la fila (la aplicación): un pago puede tener además la reversión de un cheque rechazado. */
  clave: string
  id: string
  fecha: string
  monto: number
  formaPago: string
  caja: string | null
  comprobanteUrl: string | null
  origen: 'app' | 'fudo'
  registradoPor: string | null
  anulado: { en: string; por: string | null; motivo: string | null } | null
  /** G5: un pago puede cubrir varios gastos; anularlo los afecta a todos. */
  gastosDelPago: number
  importePago: number
  nota: string | null
  /** G6: los cheques del pago («Cheque N° 1001, E-Cheq N° 7»). */
  cheques: string | null
  /** G6: la fila es la reversión de un cheque rechazado (monto negativo). */
  rechazo: { numero: string; motivo: string | null } | null
  /** G8: las cuotas de un pago con tarjeta, con su estado. */
  cuotas: { nro: number; mes: string; importe: number; pagada: boolean; pagadaEl: string | null }[] | null
}

/** Los vigentes primero (el más reciente arriba) y después los anulados. */
export function armarPagos(filas: PagoFila[]): PagoVista[] {
  return filas
    .filter((p): p is PagoFila & { id: string } => !!p.id)
    .map(p => ({
      clave: p.aplicacion_id ?? p.id,
      id: p.id,
      // La reversión de un cheque se ve en la fecha del rechazo.
      fecha: (p.cheque_id ? p.cheque_rechazo_fecha : null) ?? p.fecha ?? '',
      monto: Number(p.monto ?? 0),
      formaPago: p.forma_pago ?? '',
      caja: p.caja,
      comprobanteUrl: p.comprobante_url,
      origen: p.origen === 'fudo' ? 'fudo' as const : 'app' as const,
      registradoPor: p.registrado_por_nombre,
      anulado: p.anulado_en ? { en: p.anulado_en, por: p.anulado_por_nombre, motivo: p.anulado_motivo } : null,
      gastosDelPago: Number(p.pago_gastos ?? 1),
      importePago: Number(p.pago_importe ?? p.monto ?? 0),
      nota: p.nota ?? null,
      cheques: p.pago_cheques ?? null,
      rechazo: p.cheque_id ? { numero: p.cheque_numero ?? '', motivo: p.cheque_rechazo_motivo ?? null } : null,
      cuotas: Array.isArray(p.pago_cuotas)
        ? (p.pago_cuotas as { nro: number; mes: string; importe: number; pagada: boolean; pagada_el: string | null }[])
            .map(c => ({ nro: c.nro, mes: c.mes, importe: Number(c.importe), pagada: c.pagada, pagadaEl: c.pagada_el }))
        : null,
    }))
    .sort((a, b) => Number(!!a.anulado) - Number(!!b.anulado) || b.fecha.localeCompare(a.fecha))
}

// ---------------------------------------------------------------------------
// Pendientes de pago (cualquier origen: todo es un gasto de la base).
// ---------------------------------------------------------------------------

export interface PendienteVista {
  clave: string
  id: string
  local: string
  fecha: string
  /** Lo principal: proveedor o descripción. */
  titulo: string
  /** Lo secundario: la cuenta, o la descripción cuando el título es el proveedor. */
  detalle: string | null
  monto: number
  formaPago: string | null
  /** Si tiene vencimiento: lo atrasado se mide por él y no por la fecha del gasto. */
  vencimiento: string | null
  vencido: boolean
  gasto: GastoVista
}

/** Una nota de crédito vigente: plata a favor con el proveedor, no se paga. Se muestra «A favor» en vez del estado. */
export function esAFavor(g: Pick<GastoVista, 'signo' | 'estado'>): boolean {
  return g.signo < 0 && (g.estado === 'Pendiente de pago' || g.estado === 'Parcial')
}

/** G5: una nota de crédito que ya se usó entera en un pago. */
export function esNcAplicada(g: Pick<GastoVista, 'signo' | 'estado'>): boolean {
  return g.signo < 0 && g.estado === 'Pagado'
}

/** Un gasto con pagos vigentes no se pasa a nota de crédito (la base también lo rechaza). */
export function tienePagos(g: Pick<GastoVista, 'pagado'> | null | undefined): boolean {
  return !!g && g.pagado > 0
}

export function pendienteDeGasto(g: GastoVista): PendienteVista {
  return {
    clave: g.id,
    id: g.id,
    local: g.local,
    fecha: g.fecha,
    titulo: g.titulo,
    detalle: g.fudo ? g.subtitulo : g.proveedor ? g.cuentaNombre : (g.observaciones || null),
    // Lo que falta: un gasto pagado en parte se paga por el saldo. Una NC va en negativo: es a favor.
    monto: g.signo * g.saldo,
    formaPago: g.formaPago || null,
    vencimiento: g.fechaVencimiento,
    vencido: g.vencido,
    gasto: g,
  }
}

/** Atrasado: si tiene vencimiento, cuando venció; si no, a los DIAS_ATRASADO de la fecha. */
export function atraso(p: Pick<PendienteVista, 'fecha' | 'vencimiento' | 'vencido' | 'monto'>, hoy: string): string | null {
  // Una NC (monto negativo) es plata a favor: no se atrasa.
  if (p.monto < 0) return null
  if (p.vencimiento) return p.vencido ? `venció el ${p.vencimiento.split('-').reverse().slice(0, 2).join('/')}` : null
  const dias = diasDesde(p.fecha, hoy)
  return dias >= DIAS_ATRASADO ? `hace ${dias} días` : null
}

export interface FiltrosPendientes { desde: string; hasta: string; local: string; q: string; orden: OrdenPendientes }

export function leerFiltrosPendientes(p: Record<string, string | string[] | undefined>): FiltrosPendientes {
  const uno1 = (v: string | string[] | undefined) => (Array.isArray(v) ? v[0] : v) ?? ''
  const fecha = (v: string) => (/^\d{4}-\d{2}-\d{2}$/.test(v) ? v : '')
  return {
    desde: fecha(uno1(p.desde)),
    hasta: fecha(uno1(p.hasta)),
    local: uno1(p.local).trim(),
    q: uno1(p.q).trim().slice(0, 100),
    orden: uno1(p.orden) === 'nuevos' ? 'nuevos' : 'viejos',
  }
}

export function paramsDePendientes(f: FiltrosPendientes): string {
  const s = new URLSearchParams()
  if (f.desde) s.set('desde', f.desde)
  if (f.hasta) s.set('hasta', f.hasta)
  if (f.local) s.set('local', f.local)
  if (f.q.trim()) s.set('q', f.q.trim())
  if (f.orden !== 'viejos') s.set('orden', f.orden)
  return s.toString()
}

/** Más viejo primero (lo que más urge) o más nuevo primero. */
export type OrdenPendientes = 'viejos' | 'nuevos'

/** Días desde la fecha del gasto: lo viejo se marca. */
export function diasDesde(fecha: string, hoy: string): number {
  if (!fecha || !hoy) return 0
  const d = (Date.parse(`${hoy}T12:00:00`) - Date.parse(`${fecha}T12:00:00`)) / 86_400_000
  return Number.isFinite(d) ? Math.max(0, Math.round(d)) : 0
}

// TODO(config): a compras_config si Marcos quiere otro umbral.
export const DIAS_ATRASADO = 30
