import { createClientTipado } from '@/lib/supabase/server'
import { redirect } from 'next/navigation'
import { hoyISOArgentina } from '@/lib/fechas'
import type { AgendaFila } from '@/lib/gastos/pagos'
import AgendaClient from './AgendaClient'
import { consultarCatalogosPago, consultarEstadoFudo, generarRecurrentes } from '../datos'

export const metadata = {
  title: 'Agenda de pagos | YA! Chipacitos',
  description: 'Lo que hay que pagar, por vencimiento. Elegí uno o varios y pagalos juntos.',
}

export default async function AgendaPage() {
  const supabase = await createClientTipado()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) redirect('/login')

  // Los que se repiten y ya tocan se crean antes de listar.
  await generarRecurrentes(supabase)

  const [agenda, catalogos, fudo] = await Promise.all([
    supabase.rpc('gastos_agenda'),
    consultarCatalogosPago(supabase),
    consultarEstadoFudo(supabase),
  ])
  const filas: AgendaFila[] = (agenda.data ?? []).map(r => ({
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
    />
  )
}
