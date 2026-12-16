'use client'

import { createContext, useCallback, useContext, useState, type ReactNode } from 'react'
import Image from 'next/image'
import { PanelLeftClose, PanelLeftOpen } from 'lucide-react'
import { COOKIE_MENU } from '@/lib/menuLateral'

const Contexto = createContext<{ oculto: boolean; cambiar: () => void } | null>(null)

/**
 * Ocultar o mostrar el menú lateral (solo escritorio). Envuelve el layout: el
 * menú y el contenido leen `data-menu` con `group-data-[menu=oculto]/menu:`,
 * así que no hace falta que el layout sea de cliente.
 */
export function ProveedorMenu({ ocultoInicial, className = '', children }: { ocultoInicial: boolean; className?: string; children: ReactNode }) {
  const [oculto, setOculto] = useState(ocultoInicial)
  const cambiar = useCallback(() => {
    setOculto(o => {
      const nuevo = !o
      document.cookie = `${COOKIE_MENU}=${nuevo ? 'oculto' : 'visible'}; path=/; max-age=31536000; samesite=lax`
      return nuevo
    })
  }, [])
  return (
    <Contexto.Provider value={{ oculto, cambiar }}>
      <div data-menu={oculto ? 'oculto' : 'visible'} className={`group/menu ${className}`}>{children}</div>
    </Contexto.Provider>
  )
}

const claseBoton = 'presionable flex size-9 shrink-0 items-center justify-center rounded-lg border border-border text-muted hover:bg-surface2 hover:text-text'

/** Al lado del logo del menú. */
export function BotonOcultarMenu() {
  const menu = useContext(Contexto)
  if (!menu) return null
  return (
    <button type="button" onClick={menu.cambiar} aria-label="Ocultar el menú" title="Ocultar el menú" className={claseBoton}>
      <PanelLeftClose size={18} aria-hidden />
    </button>
  )
}

/** En el encabezado de escritorio, solo con el menú oculto: lo vuelve a mostrar. */
export function BotonMostrarMenu() {
  const menu = useContext(Contexto)
  if (!menu?.oculto) return null
  return (
    <div className="flex items-center gap-3">
      <button type="button" onClick={menu.cambiar} aria-label="Mostrar el menú" title="Mostrar el menú" className={claseBoton}>
        <PanelLeftOpen size={18} aria-hidden />
      </button>
      <Image src="/chipacitos-logo.png" alt="" width={32} height={32} className="rounded-lg" />
      <span className="font-['Syne'] text-sm font-bold text-accent">YA! Chipacitos</span>
    </div>
  )
}
