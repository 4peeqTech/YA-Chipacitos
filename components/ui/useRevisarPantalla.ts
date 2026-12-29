'use client'

import { useCallback, useTransition } from 'react'
import { useRouter } from 'next/navigation'
import { useToast } from './ProveedorUI'

/**
 * Trae de nuevo los datos de la pantalla después de un guardado que quedó sin confirmar
 * (se cortó internet): si se guardó, tiene que verse. Sin conexión no lo intenta, porque
 * Next recargaría la página entera y quedaría la pantalla de error del navegador. Devuelve si lo intentó.
 *
 * `sinConexion`: qué decir si sigue sin internet. El de siempre pide recargar, y sirve cuando la ventana
 * ya se cerró; si sigue abierta hay que pasar otro, porque al recargar se pierde lo cargado.
 */
export function useRevisarPantalla(): [boolean, (sinConexion?: string) => boolean] {
  const router = useRouter()
  const toast = useToast()
  const [revisando, startTransition] = useTransition()
  const revisar = useCallback((sinConexion = 'Seguís sin conexión. Cuando vuelva, recargá la página para ver si quedó guardado.') => {
    if (!navigator.onLine) { toast.error(sinConexion); return false }
    startTransition(() => router.refresh())
    return true
  }, [router, toast])
  return [revisando, revisar]
}
