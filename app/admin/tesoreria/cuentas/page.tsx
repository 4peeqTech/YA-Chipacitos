import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import CuentasClient from './CuentasClient'
import type { CuentaResumen, LineaCuenta, PagoSinCuenta } from './tipos'

export const metadata = {
  title: 'Cuentas | YA! Chipacitos',
  description: 'Cajas, bancos, Mercado Pago y tarjetas, con su saldo al día.',
}

function ultimoDiaDelMes(mes: string): string {
  const [a, m] = mes.split('-').map(Number)
  const d = new Date(Date.UTC(a, m, 0)).getUTCDate()
  return `${mes}-${String(d).padStart(2, '0')}`
}

export default async function CuentasPage({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>
}) {
  const supabase = await createClientTipado()
  const params = await searchParams
  const hoy = hoyISOArgentina()
  const mesHoy = hoy.slice(0, 7)
  const cuentaId = typeof params.cuenta === 'string' ? params.cuenta : null
  const mesParam = typeof params.mes === 'string' && /^\d{4}-(0[1-9]|1[0-2])$/.test(params.mes) ? params.mes : mesHoy
  const mes = mesParam > mesHoy ? mesHoy : mesParam

  const [resumen, { data: unidades }, sinCuenta] = await Promise.all([
    supabase.rpc('cuentas_resumen'),
    supabase.from('locales_config').select('sucursal, orden').order('orden'),
    supabase.rpc('cuentas_pagos_sin_cuenta'),
  ])

  let lineas: LineaCuenta[] | null = null
  let errorLineas: string | null = null
  if (cuentaId) {
    const { data, error } = await supabase.rpc('cuentas_movimientos', {
      p_cuenta: cuentaId, p_desde: `${mes}-01`, p_hasta: ultimoDiaDelMes(mes),
    })
    if (error) errorLineas = 'No pudimos traer los movimientos. Recargá la página.'
    else lineas = (data ?? []) as LineaCuenta[]
  }

  return (
    <CuentasClient
      cuentas={(resumen.data ?? []) as CuentaResumen[]}
      errorCarga={resumen.error ? 'No pudimos traer las cuentas. Recargá la página.' : null}
      ordenUnidades={(unidades ?? []).map(u => u.sucursal)}
      cuentaId={cuentaId}
      mes={mes}
      mesHoy={mesHoy}
      hoy={hoy}
      lineas={lineas}
      errorLineas={errorLineas}
      sinCuenta={(sinCuenta.data ?? []) as PagoSinCuenta[]}
    />
  )
}
