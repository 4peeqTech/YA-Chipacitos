'use client'

import { useCallback, useTransition } from 'react'
import { useRouter } from 'next/navigation'
import { useToast } from './ProveedorUI'

/**
 * Trae de nuevo los datos de la pantalla después de un guardado que quedó sin confirmar
 * (se cortó internet): si se guardó, tiene que verse. Sin conexión no lo intenta, porque
 * Next recargaría la página entera y quedaría la pantalla de error del navegador. Devuelve si lo intentó.
 */
export function useRevisarPantalla(): [boolean, () => boolean] {
  const router = useRouter()
  const toast = useToast()
  const [revisando, startTransition] = useTransition()
  const revisar = useCallback(() => {
    if (!navigator.onLine) { toast.error('Seguís sin conexión. Cuando vuelva, recargá la página para ver si quedó guardado.'); return false }
    startTransition(() => router.refresh())
    return true
  }, [router, toast])
  return [revisando, revisar]
}
