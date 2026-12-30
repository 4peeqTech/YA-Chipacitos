'use client'

import { useCallback, useEffect, useRef, useState } from 'react'
import { useRouter } from 'next/navigation'
import type { useToast } from '@/components/ui/ProveedorUI'
import { avisoDeFudo, type ResultadoFudo } from '@/lib/gastos/avisoFudo'

/**
 * Trae los gastos de Fudo (solo lectura de Fudo). Al montar, en segundo plano y
 * solo las sucursales sin sincronizar en 10 minutos; con "Actualizar", todas.
 * Si cambió algo, o quedó en espera por un mes cerrado algo que la página no muestra
 * (`enEspera`, lo que muestra), la página se vuelve a armar con lo nuevo. Si no cambió nada,
 * no: volver a armarla tarda lo mismo que abrirla y, mientras tanto, Next deja
 * esperando cualquier click a otra pantalla. La hora de «actualizado» se
 * corrige acá (`alDiaEn`), y el aviso de las que no se pudieron actualizar también:
 * `respondieron` son las que anduvieron desde que se abrió la página.
 */
export function useActualizarFudo(activo: boolean, toast: ReturnType<typeof useToast>, enEspera?: number) {
  const router = useRouter()
  const [actualizando, setActualizando] = useState(false)
  const [alDiaEn, setAlDiaEn] = useState<string | null>(null)
  const [respondieron, setRespondieron] = useState<string[]>([])
  const corriendo = useRef(false)
  // El toast cambia en cada render del proveedor: va por ref para no re-disparar el efecto.
  const toastRef = useRef(toast)
  const enEsperaRef = useRef(enEspera)
  useEffect(() => { toastRef.current = toast; enEsperaRef.current = enEspera })

  const actualizar = useCallback(async (alAbrir: boolean) => {
    if (!activo || corriendo.current) return
    corriendo.current = true
    setActualizando(true)
    try {
      const r = await fetch('/api/gastos/fudo/sincronizar', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ alAbrir }),
      })
      const data = await r.json().catch(() => null) as { locales?: ResultadoFudo[]; error?: string } | null
      if (!r.ok) {
        if (!alAbrir) toastRef.current.error(data?.error ?? 'No pudimos actualizar los gastos de Fudo.')
        return
      }
      const locales = data?.locales ?? []
      const corridos = locales.filter(l => !l.omitido)
      const { texto, rearmar } = avisoDeFudo(corridos, enEsperaRef.current)
      const fallas = corridos.filter(l => !l.ok)
      setRespondieron(antes => [...antes.filter(a => !corridos.some(l => l.local === a)), ...corridos.filter(l => l.ok).map(l => l.local)])
      if (!alAbrir) {
        if (corridos.some(l => l.ok)) toastRef.current.success(texto)
        if (fallas.length) toastRef.current.error(`No respondió Fudo de ${fallas.map(f => f.local).join(', ')}.`)
      }
      // Una sucursal que no respondió también rearma: el aviso «No respondió Fudo» sale de la página.
      if (rearmar || fallas.length > 0) router.refresh()
      else if (corridos.length && fallas.length === 0) setAlDiaEn(new Date().toISOString())
    } catch {
      if (!alAbrir) toastRef.current.error('No pudimos actualizar los gastos de Fudo. Probá de nuevo en un rato.')
    } finally {
      corriendo.current = false
      setActualizando(false)
    }
  }, [activo, router])

  // Después de pintar: la pantalla aparece primero y Fudo se trae en segundo plano.
  useEffect(() => {
    const t = setTimeout(() => { void actualizar(true) }, 0)
    return () => clearTimeout(t)
  }, [actualizar])

  return { actualizando, actualizar, alDiaEn, respondieron }
}
