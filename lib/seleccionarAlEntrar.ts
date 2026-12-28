import { useLayoutEffect, useRef, type RefObject } from 'react'

/**
 * Al entrar a un campo, deja elegido todo lo que tiene: lo que se escribe lo reemplaza.
 * Al ganar foco el campo cambia de formato («30.000,00» → «30.000») y el navegador pone el
 * cursor donde se tocó: por eso se elige después de dibujar y otra vez al soltar. El segundo
 * toque ya mueve el cursor como siempre.
 */
export function useSeleccionarAlEntrar(activo: boolean, ref: RefObject<HTMLInputElement | null>) {
  const recienEntra = useRef(false)
  useLayoutEffect(() => { if (recienEntra.current) ref.current?.select() })
  return {
    entrar: () => { recienEntra.current = activo },
    /** Al escribir o salir: ya no hay que elegir nada. */
    listo: () => { recienEntra.current = false },
    soltar: () => { if (recienEntra.current) ref.current?.select(); recienEntra.current = false },
  }
}
