import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import CobrosClient, { type CobroFila, type CatalogosCobro } from './CobrosClient'

export const metadata = {
  title: 'Cobros | YA! Chipacitos',
  description: 'Lo que se cobra a mano (mayoristas, Supermax y otros), con los cheques que van a la cartera.',
}

function ultimoDiaDelMes(mes: string): string {
  const [a, m] = mes.split('-').map(Number)
  return `${mes}-${String(new Date(Date.UTC(a, m, 0)).getUTCDate()).padStart(2, '0')}`
}

export default async function CobrosPage({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>
}) {
  const supabase = await createClientTipado()
  const params = await searchParams
  const hoy = hoyISOArgentina()
  const mesHoy = hoy.slice(0, 7)
  const mesParam = typeof params.mes === 'string' && /^\d{4}-(0[1-9]|1[0-2])$/.test(params.mes) ? params.mes : mesHoy
  const mes = mesParam > mesHoy ? mesHoy : mesParam

  const [cobros, clientes, unidades, cuentas, formas] = await Promise.all([
    supabase.from('cobros')
      .select('id, fecha, cliente_id, unidad, forma_pago, cuenta_id, importe, concepto, created_at, anulado_en, anulado_motivo, clientes(nombre), cajas(nombre), cheques(id, numero, banco, estado, importe)')
      .gte('fecha', `${mes}-01`).lte('fecha', ultimoDiaDelMes(mes))
      .order('fecha', { ascending: false }).order('created_at', { ascending: false }).limit(1000),
    supabase.from('clientes').select('id, nombre, cuit').eq('activo', true).order('nombre'),
    supabase.from('locales_config').select('sucursal, orden, activo').order('orden'),
    supabase.from('cajas').select('id, nombre, tipo, unidad, activo').order('nombre'),
    supabase.from('formas_pago').select('nombre, tipo, activo').in('tipo', ['efectivo', 'transferencia', 'cheque_terceros', 'echeq_terceros']).order('nombre'),
  ])

  const catalogos: CatalogosCobro = {
    clientes: clientes.data ?? [],
    unidades: (unidades.data ?? []).filter(u => u.activo !== false).map(u => u.sucursal),
    cuentas: (cuentas.data ?? []).filter(c => c.activo !== false && c.tipo !== 'tarjeta'),
    formas: (formas.data ?? []).filter(f => f.activo !== false).map(f => ({ nombre: f.nombre, tipo: f.tipo })),
  }

  return (
    <CobrosClient
      cobros={(cobros.data ?? []) as unknown as CobroFila[]}
      errorCarga={cobros.error ? 'No pudimos traer los cobros. Recargá la página.' : null}
      catalogos={catalogos}
      mes={mes}
      mesHoy={mesHoy}
      hoy={hoy}
      abrirNuevo={params.nuevo === '1'}
    />
  )
}
