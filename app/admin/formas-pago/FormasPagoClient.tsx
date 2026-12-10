'use client'

import TablaMaestra from '@/components/ui/TablaMaestra'
import { TIPOS_CUENTA, TIPOS_FORMA, cuentaQuePide, type TipoForma } from '@/lib/gastos/formas'

const OPCIONES = Object.entries(TIPOS_FORMA).map(([valor, t]) => ({ valor, label: t.etiqueta }))

function queCuenta(tipo: TipoForma): string {
  const pide = cuentaQuePide(tipo)
  if (!pide) return 'sin cuenta'
  const nombres = pide.map(t => (t === 'mercado_pago' ? TIPOS_CUENTA[t] : TIPOS_CUENTA[t].toLowerCase()))
  if (nombres.length === 1) return `cuenta de ${nombres[0]}`
  const ultimo = nombres.pop()!
  return `cuenta de ${nombres.join(', ')} ${/^[oO]/.test(ultimo) ? 'u' : 'o'} ${ultimo}`
}

export default function FormasPagoClient() {
  return (
    <TablaMaestra
      titulo="Formas de pago"
      singular="forma de pago"
      descripcion="Medios de pago para registrar gastos. El tipo dice qué cuenta lleva y si mueve su saldo."
      apiPath="/api/formas-pago"
      camposExtra={[{ key: 'tipo', label: 'Tipo', tipo: 'select', opciones: OPCIONES }]}
      resumenFila={f => {
        const tipo = f.tipo as TipoForma | undefined
        if (!tipo || !(tipo in TIPOS_FORMA)) return null
        return <span className="text-muted"> · {TIPOS_FORMA[tipo].etiqueta} · {queCuenta(tipo)}</span>
      }}
    />
  )
}
