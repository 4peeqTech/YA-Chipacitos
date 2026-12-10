'use client'

import { useEffect, useState } from 'react'
import { IconLock } from '@tabler/icons-react'
import { createClientTipado } from '@/lib/supabase/client'
import { avisoMesCerrado } from '@/lib/gastos/periodos'

// G9: los formularios avisan antes de guardar si la fecha cae en un mes
// cerrado. La base lo valida igual; esto es solo para no llegar al error.

let cache: Promise<string[]> | null = null

function leerCerrados(): Promise<string[]> {
  cache ??= Promise.resolve(
    createClientTipado().from('periodos').select('periodo').eq('estado', 'cerrado'),
  ).then(({ data }) => (data ?? []).map(p => p.periodo)).catch(() => [])
  return cache
}

/** Los meses cerrados (AAAA-MM). Se leen una vez por carga de la página. */
export function useMesesCerrados(): string[] {
  const [cerrados, setCerrados] = useState<string[]>([])
  useEffect(() => {
    let vivo = true
    leerCerrados().then(c => { if (vivo) setCerrados(c) })
    return () => { vivo = false }
  }, [])
  return cerrados
}

/** Olvida los meses leídos (después de cerrar o reabrir uno). */
export function olvidarMesesCerrados() {
  cache = null
}

/** Una línea de aviso si la fecha (o el período) está en un mes cerrado. */
export default function AvisoMesCerrado({ fecha, className = '' }: { fecha: string | null | undefined; className?: string }) {
  const cerrados = useMesesCerrados()
  const aviso = avisoMesCerrado(fecha, cerrados)
  if (!aviso) return null
  return (
    <p role="status" className={`flex items-start gap-2 rounded-xl border border-warning bg-warning-bg px-3 py-2 text-sm font-medium text-warning ${className}`}>
      <IconLock size={16} className="mt-0.5 shrink-0" aria-hidden />
      <span>{aviso}</span>
    </p>
  )
}
