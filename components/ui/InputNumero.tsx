'use client'

import { useRef, useState, type KeyboardEvent } from 'react'
import { parseCantidad, parseDecimal } from '@/lib/numeros'
import { useSeleccionarAlEntrar } from '@/lib/seleccionarAlEntrar'
import { controlClass } from './Field'

export const inputNumeroClass = controlClass

interface Props {
  value: number | null
  onChange: (v: number | null) => void
  placeholder?: string
  className?: string
  disabled?: boolean
  min?: number
  /** Rechaza el separador decimal — para cantidades que solo admiten enteros. */
  enteros?: boolean
  /** Cantidad: la coma o el punto son siempre decimales, sin separador de miles ("1,500" = 1,5). */
  cantidad?: boolean
  autoFocus?: boolean
  /** Nombre accesible cuando no hay un <label> asociado (ej. celdas de una tabla editable). */
  ariaLabel?: string
  onKeyDown?: (e: KeyboardEvent<HTMLInputElement>) => void
  /** Al entrar, elige todo lo que tiene: lo que se escribe lo reemplaza. */
  seleccionarAlEntrar?: boolean
}

/**
 * Input numérico tolerante a coma decimal. Nunca usar type="number": el
 * browser descarta un valor con coma antes de que llegue al JS.
 */
export default function InputNumero({ value, onChange, placeholder, className, disabled, min, enteros, cantidad, autoFocus, ariaLabel, onKeyDown, seleccionarAlEntrar = false }: Props) {
  const [raw, setRaw] = useState(value == null ? '' : String(value).replace('.', ','))
  const [focused, setFocused] = useState(false)
  const ref = useRef<HTMLInputElement>(null)
  const seleccion = useSeleccionarAlEntrar(seleccionarAlEntrar, ref)
  const parsear = cantidad ? parseCantidad : parseDecimal

  // Sin foco se muestra lo tipeado si todavía representa el valor (conserva "1,50");
  // si el valor cambió desde afuera, se muestra el valor nuevo. Derivado en el render,
  // sin effect que sincronice estado.
  const formateado = value == null ? '' : String(value).replace('.', ',')
  const mostrado = focused || parsear(raw) === value ? raw : formateado

  return (
    <input
      ref={ref}
      type="text"
      inputMode={enteros ? 'numeric' : 'decimal'}
      value={mostrado}
      placeholder={placeholder}
      aria-label={ariaLabel}
      disabled={disabled}
      autoFocus={autoFocus}
      onKeyDown={onKeyDown}
      onFocus={() => { seleccion.entrar(); if (mostrado !== raw) setRaw(mostrado); setFocused(true) }}
      onBlur={() => { seleccion.listo(); setFocused(false) }}
      onClick={seleccion.soltar}
      className={className ?? inputNumeroClass}
      onChange={e => {
        seleccion.listo()
        let next = e.target.value
        if (enteros) next = next.replace(/[.,]/g, '')
        setRaw(next)
        const parsed = parsear(next)
        if (parsed !== null && min !== undefined && parsed < min) return
        onChange(parsed)
      }}
    />
  )
}
