'use client'

import { useLinkStatus } from 'next/link'

/**
 * Va adentro de un <Link>: mientras la pantalla nueva no responde, muestra la
 * barra de carga de arriba. Sin esto, si el link no estaba precargado, el
 * toque no hacía nada visible hasta casi un segundo después.
 */
export default function LinkPendiente() {
  const { pending } = useLinkStatus()
  return pending ? <span aria-hidden className="barra-nav" /> : null
}
