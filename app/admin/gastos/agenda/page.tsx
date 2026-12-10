import { createClientTipado } from '@/lib/supabase/server'
import { redirect } from 'next/navigation'
import { hoyISOArgentina } from '@/lib/fechas'
import type { AgendaFila } from '@/lib/gastos/pagos'
import AgendaClient from './AgendaClient'
import type { CuentaOrigen, ResumenTarjeta } from './ResumenesTarjeta'
import { consultarCatalogosPago, consultarEstadoFudo, generarRecurrentes } from '../datos'

export const metadata = {
  title: 'Agenda de pagos | YA! Chipacitos',
  description: 'Lo que hay que pagar, por vencimiento. Elegí uno o varios y pagalos juntos.',
}

type Cliente = Awaited<ReturnType<typeof createClientTipado>>

// PostgREST corta en 1000 filas: la agenda (con los gastos de Fudo en cuenta corriente) puede tener más.
async function traerAgenda(supabase: Cliente) {
  const TANDA = 1000
  const filas = []
  for (let desde = 0; desde < 20 * TANDA; desde += TANDA) {
    const { data, error } = await supabase.rpc('gastos_agenda').range(desde, desde + TANDA - 1)
    if (error) return { filas, error }
    filas.push(...(data ?? []))
    if (!data || data.length < TANDA) break
  }
  return { filas, error: null }
}

export default async function AgendaPage() {
  const supabase = await createClientTipado()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) redirect('/login')

  // Los que se repiten y ya tocan se crean antes de listar.
  await generarRecurrentes(supabase)

  const [agenda, catalogos, fudo, resumenes, origenes] = await Promise.all([
    traerAgenda(supabase),
    consultarCatalogosPago(supabase),
    consultarEstadoFudo(supabase),
    // G8: lo que se debe de cada tarjeta por mes, y desde dónde se puede pagar (cuentas con saldo inicial, no tarjetas).
    supabase.rpc('tarjeta_resumenes'),
    supabase.from('cajas').select('id, nombre, tipo, unidad, saldo_inicial_fecha, activo').not('saldo_inicial', 'is', null).neq('tipo', 'tarjeta').order('nombre'),
  ])
  const filas: AgendaFila[] = agenda.filas.map(r => ({
    gastoId: r.gasto_id,
    nro: r.nro,
    vence: r.vence,
    importe: Number(r.importe),
    saldoGasto: Number(r.saldo_gasto),
    esNc: r.es_nc,
    vencido: r.vencido,
    fecha: r.fecha,
    local: r.local,
    proveedorId: r.proveedor_id,
    proveedor: r.proveedor,
    titulo: r.titulo,
    comprobante: r.comprobante,
    formaPago: r.forma_pago,
    origen: r.origen,
    estado: r.estado,
    debitoCuentaId: r.debito_cuenta_id,
    debitoCuenta: r.debito_cuenta,
  }))

  return (
    <AgendaClient
      filas={filas}
      error={agenda.error ? 'No pudimos traer la agenda. Recargá la página.' : null}
      hoy={hoyISOArgentina()}
      cuentas={catalogos.cuentas}
      formas={catalogos.formas}
      fudo={fudo}
      resumenes={(resumenes.data ?? []).map(r => ({ cuentaId: r.cuenta_id, tarjeta: r.tarjeta, mes: r.mes, cuotas: r.cuotas, importe: Number(r.importe) })) as ResumenTarjeta[]}
      origenes={(origenes.data ?? []).filter(c => c.activo !== false && c.saldo_inicial_fecha)
        .map(c => ({ id: c.id, nombre: c.nombre, tipo: c.tipo, unidad: c.unidad, saldoInicialFecha: c.saldo_inicial_fecha! })) as CuentaOrigen[]}
    />
  )
}
