import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import type { CatalogosCobro } from '../cobros/CobrosClient'
import ClientesClient, { type ClienteCC, type FichaCliente } from './ClientesClient'

export const metadata = {
  title: 'Clientes | YA! Chipacitos',
  description: 'Cuánto debe cada cliente y desde cuándo. Las facturas vienen de Posberry; los cobros se registran acá.',
}

export default async function ClientesPage({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>
}) {
  const supabase = await createClientTipado()
  const params = await searchParams
  const hoy = hoyISOArgentina()
  const clienteId = typeof params.cliente === 'string' && /^[0-9a-f-]{36}$/i.test(params.cliente) ? params.cliente : null

  const [clientes, sync, lista, unidades, cuentas, formas] = await Promise.all([
    supabase.from('v_clientes_cc')
      .select('id, nombre, cuit, codigo, credito, limite_credito, es_sucursal, activo, de_posberry, pendiente, a_cuenta, saldo, d0_15, d16_30, d31_60, d61, facturas_pendientes, mas_vieja, ultima_factura, ultimo_cobro, con_aviso')
      .order('nombre').limit(3000),
    supabase.from('posberry_sync').select('recurso, ok, error, creado_en').order('creado_en', { ascending: false }).limit(20),
    supabase.from('clientes').select('id, nombre, cuit').eq('activo', true).order('nombre'),
    supabase.from('locales_config').select('sucursal, orden, activo').order('orden'),
    supabase.from('cajas').select('id, nombre, tipo, unidad, activo').order('nombre'),
    supabase.from('formas_pago').select('nombre, tipo, activo').in('tipo', ['efectivo', 'transferencia', 'cheque_terceros', 'echeq_terceros']).order('nombre'),
  ])

  let ficha: FichaCliente | null = null
  if (clienteId) {
    const [pendientes, comprobantes, cobros, vinculo] = await Promise.all([
      supabase.from('v_facturas_venta').select('id, tipo, es_nc, punto_venta, numero, fecha, total, pendiente, dias, aviso')
        .eq('cliente_id', clienteId).neq('pendiente', 0).order('fecha').limit(500),
      supabase.from('v_facturas_venta').select('id, tipo, es_nc, punto_venta, numero, fecha, total, pendiente, contado, anulada, aviso, cobrado_posberry, aplicado')
        .eq('cliente_id', clienteId).order('fecha', { ascending: false }).limit(80),
      supabase.from('cobros')
        .select('id, fecha, forma_pago, importe, concepto, anulado_en, cobros_aplicaciones(id, monto, facturas_venta(tipo, punto_venta, numero))')
        .eq('cliente_id', clienteId).order('fecha', { ascending: false }).limit(60),
      supabase.from('clientes').select('local').eq('id', clienteId).maybeSingle(),
    ])
    ficha = {
      clienteId,
      local: vinculo.data?.local ?? null,
      pendientes: (pendientes.data ?? []).map(f => ({
        id: f.id!, tipo: f.tipo!, es_nc: !!f.es_nc, punto_venta: f.punto_venta, numero: f.numero, fecha: f.fecha!,
        total: Number(f.total), pendiente: Number(f.pendiente), dias: Number(f.dias), aviso: f.aviso,
      })),
      comprobantes: (comprobantes.data ?? []).map(f => ({
        id: f.id!, tipo: f.tipo!, punto_venta: f.punto_venta, numero: f.numero, fecha: f.fecha!, total: Number(f.total),
        pendiente: Number(f.pendiente), contado: !!f.contado, anulada: !!f.anulada, aviso: f.aviso,
        cobradoPosberry: Number(f.cobrado_posberry), aplicado: Number(f.aplicado),
      })),
      cobros: (cobros.data ?? []).map(c => ({
        id: c.id, fecha: c.fecha, forma: c.forma_pago, importe: Number(c.importe), concepto: c.concepto, anulado: !!c.anulado_en,
        aplicaciones: (c.cobros_aplicaciones ?? []).map(a => ({
          id: a.id, monto: Number(a.monto),
          comprobante: a.facturas_venta ? { tipo: a.facturas_venta.tipo, punto_venta: a.facturas_venta.punto_venta, numero: a.facturas_venta.numero } : null,
        })),
      })),
      error: pendientes.error || comprobantes.error || cobros.error ? 'No pudimos traer todo lo del cliente. Recargá la página.' : null,
    }
  }

  const catalogos: CatalogosCobro = {
    clientes: lista.data ?? [],
    unidades: (unidades.data ?? []).filter(u => u.activo !== false).map(u => u.sucursal),
    cuentas: (cuentas.data ?? []).filter(c => c.activo !== false && c.tipo !== 'tarjeta'),
    formas: (formas.data ?? []).filter(f => f.activo !== false).map(f => ({ nombre: f.nombre, tipo: f.tipo })),
  }
  const ultimaOk = (sync.data ?? []).find(s => s.ok)?.creado_en ?? null
  const ultimo = (sync.data ?? [])[0] ?? null

  return (
    <ClientesClient
      clientes={(clientes.data ?? []) as unknown as ClienteCC[]}
      errorCarga={clientes.error ? 'No pudimos traer los clientes. Recargá la página.' : null}
      posberry={{ ultimaOk, error: ultimo && !ultimo.ok ? ultimo.error : null }}
      ficha={ficha}
      catalogos={catalogos}
      hoy={hoy}
    />
  )
}
