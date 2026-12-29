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
  llamar: <T>(accion: Promise<T>) => Promise<T | null>
  revisarYCerrar: () => void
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
      if (ultimo.current.revisar()) ultimo.current.toast.error('Actualizando la pantalla. Fijate si ya figura antes de repetirlo.')
    }
  }, [])

  // Primero se actualiza y después se cierra: nadie mira una lista vieja y lo carga otra vez.
  useEffect(() => {
    if (revisando || !cerrando.current) return
    cerrando.current = false
    ultimo.current.alRevisar()
  }, [revisando])

  async function llamar<T>(accion: Promise<T>): Promise<T | null> {
    setAviso(null)
    try {
      return await accion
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
    if (!revisar()) return
    corte.current = false
    cerrando.current = true
  }

  return { aviso: guardando ? null : aviso, revisando, llamar, revisarYCerrar }
}

// Se corre hasta los botones, que van justo abajo: el aviso pide tocar uno y tienen que verse los dos.
const mostrar = (e: HTMLElement | null) => (e?.nextElementSibling ?? e)?.scrollIntoView({ block: 'nearest' })

// Los botones quedan apagados mientras actualiza: si tarda, se dice cómo salir.
function Actualizando({ className }: { className: string }) {
  const [demora, setDemora] = useState(false)
  useEffect(() => {
    const t = setTimeout(() => setDemora(true), 20_000)
    return () => clearTimeout(t)
  }, [])
  return (
    <div role="status" className={`space-y-1 text-sm ${className}`}>
      <p className="flex items-center gap-2 font-semibold text-text"><Puntos /> Actualizando para ver si ya figura</p>
      {demora && <p className="text-muted">Está tardando más de lo normal. Podés cerrar con la X, pero no lo repitas sin fijarte antes si ya figura.</p>}
    </div>
  )
}

/** El aviso, arriba de los botones. */
export function AvisoSinConfirmar({ estado, className = '' }: { estado: SinConfirmar; className?: string }) {
  if (estado.revisando) return <Actualizando className={className} />
  if (!estado.aviso) return null
  return <p ref={mostrar} role="alert" className={`rounded-xl border border-warning bg-warning-bg px-4 py-3 text-sm font-medium text-warning ${className}`}>{estado.aviso}</p>
}
