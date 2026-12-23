'use client'

import { createContext, useCallback, useContext, useEffect, useRef, useState, type ReactNode } from 'react'
import { IconLayoutSidebarLeftCollapse, IconLayoutSidebarLeftExpand } from '@tabler/icons-react'
import { COOKIE_MENU } from '@/lib/menuLateral'

const Contexto = createContext<{ angosto: boolean; cambiar: () => void } | null>(null)

/**
 * Achicar o agrandar el menú lateral (solo escritorio). Achicado queda una barra
 * angosta de íconos (MenuAngosto). El contenido lee `data-menu` con
 * `group-data-[menu=angosto]/menu:`, así que no hace falta que el layout sea de cliente.
 */
export function ProveedorMenu({ angostoInicial, className = '', children }: { angostoInicial: boolean; className?: string; children: ReactNode }) {
  const [angosto, setAngosto] = useState(angostoInicial)
  const cambiado = useRef(false)
  const cambiar = useCallback(() => {
    cambiado.current = true
    setAngosto(a => !a)
  }, [])

  // El botón apretado desaparece con el menú anterior: el foco pasa al que lo reemplaza.
  useEffect(() => {
    if (!cambiado.current) return
    // 'oculto' es el valor que ya tienen guardado los navegadores de cuando el menú se escondía entero.
    document.cookie = `${COOKIE_MENU}=${angosto ? 'oculto' : 'visible'}; path=/; max-age=31536000; samesite=lax`
    document.querySelector<HTMLElement>('[data-boton-menu]')?.focus()
  }, [angosto])

  return (
    <Contexto.Provider value={{ angosto, cambiar }}>
      <div data-menu={angosto ? 'angosto' : 'completo'} className={`group/menu ${className}`}>{children}</div>
    </Contexto.Provider>
  )
}

export function useMenuAngosto() {
  return useContext(Contexto)?.angosto ?? false
}

/** Al lado del logo en el menú completo; debajo del logo en el angosto. */
export function BotonAnchoMenu() {
  const menu = useContext(Contexto)
  if (!menu) return null
  const texto = menu.angosto ? 'Agrandar el menú' : 'Achicar el menú'
  const Icono = menu.angosto ? IconLayoutSidebarLeftExpand : IconLayoutSidebarLeftCollapse
  return (
    <button type="button" data-boton-menu onClick={menu.cambiar} aria-label={texto} title={texto}
      className="presionable flex size-9 shrink-0 items-center justify-center rounded-lg border border-border text-muted hover:bg-surface2 hover:text-text">
      <Icono size={18} aria-hidden />
    </button>
  )
}
