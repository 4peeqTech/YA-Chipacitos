// Avisos para la barra de carga (components/ui/BarraNavegacion.tsx) cuando la
// navegación no sale de tocar un enlace.

export const EVENTO_NAVEGACION = 'carga:navegacion'
export const EVENTO_RECARGA = 'carga:recarga'

/** Antes de un router.push: la barra se ve hasta que cambia la ruta. */
export function avisarNavegacion() {
  window.dispatchEvent(new CustomEvent(EVENTO_NAVEGACION))
}

/** Mientras se recargan los datos de la misma pantalla (router.refresh en una transición). */
export function avisarRecarga(activa: boolean) {
  window.dispatchEvent(new CustomEvent(EVENTO_RECARGA, { detail: activa }))
}
