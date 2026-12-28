'use client'

import { useLayoutEffect, useRef, useState, type ChangeEvent, type KeyboardEvent } from 'react'
import { formatearImporte, formatearTipeo, leerImporte, posicionDeSignificativos, significativosAntes } from '@/lib/importe'
import { useSeleccionarAlEntrar } from '@/lib/seleccionarAlEntrar'
import { controlClass } from './Field'

interface Props {
  value: number | null
  onChange: (v: number | null) => void
  placeholder?: string
  className?: string
  disabled?: boolean
  autoFocus?: boolean
  id?: string
  /** Nombre accesible cuando no hay un <label> asociado. */
  ariaLabel?: string
  /** Decimales que se muestran y se aceptan (por defecto 2). */
  decimales?: number
  onKeyDown?: (e: KeyboardEvent<HTMLInputElement>) => void
  /** Al entrar, elige todo lo que tiene: lo que se escribe lo reemplaza. */
  seleccionarAlEntrar?: boolean
}

/**
 * Campo de plata en es-AR: muestra «1.500.000,00» y, mientras se escribe,
 * pone los puntos de miles sin que el cursor salte. El que escribe tipea solo
 * dígitos y una coma (o un punto, que se toma como coma). Lo pegado de otro
 * lado («$ 1.500.000,50», «1500000.50») se entiende igual. Para cantidades,
 * InputNumero.
 */
export default function CampoImporte({ value, onChange, placeholder, className, disabled, autoFocus, id, ariaLabel, decimales = 2, onKeyDown, seleccionarAlEntrar = false }: Props) {
  const ref = useRef<HTMLInputElement>(null)
  const [raw, setRaw] = useState('')
  const [focused, setFocused] = useState(false)
  const cursor = useRef<number | null>(null)
  const seleccion = useSeleccionarAlEntrar(seleccionarAlEntrar, ref)

  const paraEditar = (v: number | null) => (v == null ? '' : formatearTipeo(String(v).replace('.', ','), decimales))
  // Con foco se muestra lo tipeado; sin foco, el valor con sus decimales.
  const mostrado = focused ? raw : value == null ? '' : formatearImporte(value, decimales)

  useLayoutEffect(() => {
    if (cursor.current == null || !ref.current) return
    ref.current.setSelectionRange(cursor.current, cursor.current)
    cursor.current = null
  })

  function cambiar(e: ChangeEvent<HTMLInputElement>) {
    seleccion.listo()
    let v = e.target.value
    let pos = e.target.selectionStart ?? v.length
    const tipo = (e.nativeEvent as InputEvent).inputType ?? ''

    if (tipo === 'insertFromPaste' || tipo === 'insertFromDrop') {
      const n = leerImporte(v)
      const nuevo = paraEditar(n)
      setRaw(nuevo)
      cursor.current = nuevo.length
      onChange(n)
      return
    }

    // Borrar un punto de miles no cambia nada: se borra el dígito de al lado.
    const sinPuntos = (s: string) => s.replace(/[^\d,]/g, '')
    if (sinPuntos(v) === sinPuntos(raw) && v.length < raw.length) {
      if (tipo === 'deleteContentBackward' && pos > 0) { v = v.slice(0, pos - 1) + v.slice(pos); pos -= 1 }
      else if (tipo === 'deleteContentForward') v = v.slice(0, pos) + v.slice(pos + 1)
    }

    // Un punto tipeado al final, sin coma todavía, es la coma decimal.
    if (!v.includes(',') && pos === v.length && v.endsWith('.') && decimales > 0) v = `${v.slice(0, -1)},`

    const antes = significativosAntes(v, pos)
    const nuevo = formatearTipeo(v, decimales)
    setRaw(nuevo)
    cursor.current = posicionDeSignificativos(nuevo, antes)
    onChange(leerImporte(nuevo))
  }

  return (
    <input
      ref={ref}
      id={id}
      type="text"
      inputMode="decimal"
      autoComplete="off"
      value={mostrado}
      placeholder={placeholder}
      aria-label={ariaLabel}
      disabled={disabled}
      autoFocus={autoFocus}
      onKeyDown={onKeyDown}
      onFocus={() => { seleccion.entrar(); setRaw(paraEditar(value)); setFocused(true) }}
      onBlur={() => { seleccion.listo(); setFocused(false) }}
      onClick={seleccion.soltar}
      onChange={cambiar}
      className={className ?? `${controlClass} tabular-nums`}
    />
  )
}
