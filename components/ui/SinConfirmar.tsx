'use client'

import { useEffect, useRef, useState } from 'react'
import { unstable_rethrow } from 'next/navigation'
import { sinConfirmar } from '@/lib/errores'
import { Puntos } from './Cargando'
import { useToast } from './ProveedorUI'
import { useRevisarPantalla } from './useRevisarPantalla'

export interface SinConfirmar {
  aviso: string | null
  revisando: boolean
  llamar: <T extends { ok: boolean }>(accion: Promise<T>) => Promise<T | null>
  revisarYCerrar: () => void
  /** Si actualizar tarda: cierra ya, sin esperar ni preguntar. La pantalla se sigue actualizando atrás. */
  cerrarYa: () => void
}

/**
 * Para los formularios donde repetir el guardado duplica plata, stock o pedidos. Si se corta
 * internet la ventana queda abierta con lo cargado y un aviso, en vez de la pantalla de error.
 * Va en el componente que se desmonta al cerrar la ventana.
 *
 * `que`: «el cobro quedó registrado». `alRevisar`: cierra sin preguntar por cambios sin guardar.
 * `guardando`: el pendiente de la transición; mientras se reintenta no se muestra el aviso anterior.
 */
export function useSinConfirmar(que: string, alRevisar: () => void, guardando: boolean): SinConfirmar {
  const toast = useToast()
  const [revisando, revisar] = useRevisarPantalla()
  const [aviso, setAviso] = useState<string | null>(null)
  const montado = useRef(false)
  // Hubo un corte y todavía no se trajeron los datos de nuevo.
  const corte = useRef(false)
  // El último intento se guardó bien: ya no hay nada que revisar.
  const guardado = useRef(false)
  const cerrando = useRef(false)

  // Lo último de cada render, para usarlo al desmontar y al terminar de actualizar.
  const ultimo = useRef({ alRevisar, revisar, toast })
  useEffect(() => { ultimo.current = { alRevisar, revisar, toast } })

  // Se cerró con la X, Escape o el fondo después de un corte: igual se actualiza la pantalla.
  useEffect(() => {
    montado.current = true
    return () => {
      montado.current = false
      if (!corte.current) return
      corte.current = false
      // Se reintentó y salió bien: se actualiza sin el aviso, porque el intento cortado también pudo guardarse y tiene que verse.
      if (guardado.current) { if (navigator.onLine) ultimo.current.revisar(); return }
      if (ultimo.current.revisar()) ultimo.current.toast.error('Actualizando la pantalla. Fijate si ya figura antes de repetirlo.')
    }
  }, [])

  // Primero se actualiza y después se cierra: nadie mira una lista vieja y lo carga otra vez.
  useEffect(() => {
    if (revisando || !cerrando.current) return
    cerrando.current = false
    ultimo.current.alRevisar()
  }, [revisando])

  async function llamar<T extends { ok: boolean }>(accion: Promise<T>): Promise<T | null> {
    setAviso(null)
    guardado.current = false
    try {
      const r = await accion
      guardado.current = r.ok
      return r
    } catch (e) {
      unstable_rethrow(e)
      const texto = sinConfirmar(e, que)
      if (montado.current) {
        corte.current = true
        setAviso(`${texto} Antes de repetirlo, tocá «Cerrar y revisar» y fijate si ya figura.`)
      } else {
        // Cerró la ventana mientras se guardaba: el aviso no tiene dónde quedar.
        toast.error(`${texto} Fijate si ya figura antes de repetirlo.`)
        revisar()
      }
      return null
    }
  }

  function revisarYCerrar() {
    // Sin conexión avisa y la ventana sigue abierta: no se pierde lo cargado.
    if (!revisar('Seguís sin conexión. Cuando vuelva, tocá «Cerrar y revisar» para ver si quedó guardado.')) return
    corte.current = false
    cerrando.current = true
  }

  function cerrarYa() {
    cerrando.current = false
    alRevisar()
  }

  return { aviso: guardando ? null : aviso, revisando, llamar, revisarYCerrar, cerrarYa }
}

// Se corre hasta los botones, que van justo abajo: el aviso pide tocar uno y tienen que verse los dos.
const mostrar = (e: HTMLElement | null) => (e?.nextElementSibling ?? e)?.scrollIntoView({ block: 'nearest' })

// Los botones quedan apagados mientras actualiza: si tarda, se ofrece salir acá mismo (en el celular la X queda fuera de la vista).
function Actualizando({ cerrar, className }: { cerrar: () => void; className: string }) {
  const [demora, setDemora] = useState(false)
  const caja = useRef<HTMLDivElement>(null)
  useEffect(() => {
    const t = setTimeout(() => setDemora(true), 20_000)
    return () => clearTimeout(t)
  }, [])
  useEffect(() => { if (demora) mostrar(caja.current) }, [demora])
  return (
    <div ref={caja} className={`space-y-3 text-sm ${className}`}>
      <div role="status" className="space-y-1">
        <p className="flex items-center gap-2 font-semibold text-text"><Puntos /> Actualizando para ver si ya figura</p>
        {demora && <p className="text-muted">Está tardando más de lo normal. Podés cerrar la ventana, pero no lo repitas sin fijarte antes si ya figura.</p>}
      </div>
      {demora && (
        <button type="button" onClick={cerrar} className="presionable min-h-11 w-full rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2 sm:w-auto">
          Cerrar
        </button>
      )}
    </div>
  )
}

/** El aviso, arriba de los botones. */
export function AvisoSinConfirmar({ estado, className = '' }: { estado: SinConfirmar; className?: string }) {
  if (estado.revisando) return <Actualizando cerrar={estado.cerrarYa} className={className} />
  if (!estado.aviso) return null
  return <p ref={mostrar} role="alert" className={`rounded-xl border border-warning bg-warning-bg px-4 py-3 text-sm font-medium text-warning ${className}`}>{estado.aviso}</p>
}
