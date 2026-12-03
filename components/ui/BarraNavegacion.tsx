'use client'

import { useEffect, useState } from 'react'
import { usePathname, useSearchParams } from 'next/navigation'
import { EVENTO_NAVEGACION, EVENTO_RECARGA } from '@/lib/carga'

// Barra amarilla arriba mientras se pasa de una sección a otra. Arranca al tocar un
// enlace interno que cambia de página (o con avisarNavegacion(), para un
// router.push) y se apaga cuando cambia la ruta. También mientras se recargan los
// datos de la misma pantalla (avisarRecarga(), al cambiar de sucursal). Mientras se
// ve, el contenido de <main> queda atenuado (html[data-cargando], en globals.css),
// así se nota que lo que hay en pantalla está por cambiar.
// Va dentro de <Suspense> en el layout raíz (usa useSearchParams).
export default function BarraNavegacion() {
  const pathname = usePathname()
  const params = useSearchParams()
  const rutaActual = `${pathname}?${params}`
  // Ruta en la que se tocó el enlace: mientras sigamos en ella, la barra se ve.
  // Cuando llega la página nueva la ruta cambia y se apaga sola.
  const [desde, setDesde] = useState<string | null>(null)
  const [recargando, setRecargando] = useState(false)
  // Al cambiar de ruta se olvida (así, volviendo atrás a la misma ruta, no reaparece).
  const [rutaPrevia, setRutaPrevia] = useState(rutaActual)
  if (rutaPrevia !== rutaActual) {
    setRutaPrevia(rutaActual)
    setDesde(null)
  }
  const activa = desde === rutaActual || recargando

  useEffect(() => {
    function alTocar(e: MouseEvent) {
      if (e.defaultPrevented || e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return
      const a = (e.target as Element | null)?.closest?.('a')
      if (!a || !a.href || a.target === '_blank' || a.hasAttribute('download')) return
      const destino = new URL(a.href, location.href)
      if (destino.origin !== location.origin) return
      if (destino.pathname === location.pathname && destino.search === location.search) return
      setDesde(rutaActual)
    }
    const alNavegar = () => setDesde(rutaActual)
    const alRecargar = (e: Event) => setRecargando(!!(e as CustomEvent<boolean>).detail)
    document.addEventListener('click', alTocar)
    window.addEventListener(EVENTO_NAVEGACION, alNavegar)
    window.addEventListener(EVENTO_RECARGA, alRecargar)
    return () => {
      document.removeEventListener('click', alTocar)
      window.removeEventListener(EVENTO_NAVEGACION, alNavegar)
      window.removeEventListener(EVENTO_RECARGA, alRecargar)
    }
  }, [rutaActual])

  // Red de seguridad: si la navegación no termina (error, se canceló), se apaga sola.
  useEffect(() => {
    if (!activa) return
    const raiz = document.documentElement
    raiz.dataset.cargando = ''
    const t = setTimeout(() => { setDesde(null); setRecargando(false) }, 10000)
    return () => { clearTimeout(t); delete raiz.dataset.cargando }
  }, [activa])

  if (!activa) return null
  return <div role="progressbar" aria-label="Cargando" className="barra-nav cargando-aparece" />
}
