'use client'

import Link from 'next/link'
import Image from 'next/image'
import { useCallback, useEffect, useRef, useState, type MouseEvent, type ReactNode } from 'react'
import { IconFolder, IconLifebuoy, IconSwitchHorizontal } from '@tabler/icons-react'
import { avisarNavegacion } from '@/lib/carga'
import { ICONO_SECCION } from '@/lib/modulos'
import { BotonAnchoMenu } from './MenuLateral'
import LinkPendiente from './LinkPendiente'
import type { NavItem, NavSection } from './Sidebar'

interface Props {
  standaloneItems: NavItem[]
  sections: NavSection[]
  bottomItems: NavItem[]
  isItemActive: (href: string) => boolean
  contexto?: ReactNode
  onReportar: () => void
}

const claseIcono = (activo: boolean) =>
  `flex size-10 items-center justify-center rounded-xl transition-colors [&_svg]:size-5 ${
    activo ? 'bg-accent text-black' : 'text-muted hover:text-text hover:bg-surface2'
  }`

/**
 * El panel se cierra al elegir y se lleva a LinkPendiente, así que la barra de carga
 * se pide aparte. No si ya se está en esa pantalla ni si se abre en otra pestaña.
 */
function avisarSiNavega(e: MouseEvent, href: string) {
  if (e.metaKey || e.ctrlKey || e.shiftKey || e.altKey || location.pathname === href) return
  avisarNavegacion()
}

const clasePanel = 'bg-surface2 border border-border rounded-xl shadow-[0_8px_24px_rgba(0,0,0,.4)]'

/**
 * El menú lateral achicado: un ícono por pantalla suelta y uno por sección. El de
 * una sección despliega sus pantallas al costado (al pasar el mouse, con un clic o
 * con el teclado), para moverse sin agrandar el menú.
 */
export default function MenuAngosto({ standaloneItems, sections, bottomItems, isItemActive, contexto, onReportar }: Props) {
  return (
    <>
      <div className="flex flex-col items-center gap-3 border-b border-border py-4">
        <Image src="/chipacitos-logo.png" alt="YA! Chipacitos" width={36} height={36} className="rounded-lg" />
        <BotonAnchoMenu />
      </div>
      {contexto && (
        <div className="flex justify-center border-b border-border py-2">
          <Desplegable etiqueta="Cambiar de área" icono={<IconSwitchHorizontal />} soloClic>
            {() => <div className="px-3 pb-3 pt-1">{contexto}</div>}
          </Desplegable>
        </div>
      )}

      <nav aria-label="Menú" className="flex flex-1 flex-col items-center gap-0.5 overflow-y-auto py-2 scrollbar-thin">
        {standaloneItems.map(item => <Enlace key={item.href} item={item} activo={isItemActive(item.href)} />)}
        {sections.map(seccion => seccion.items.length === 1 ? (
          // Con una sola pantalla no hay nada que desplegar.
          <Enlace key={seccion.label} item={seccion.items[0]} activo={isItemActive(seccion.items[0].href)} />
        ) : (
          <Desplegable key={seccion.label} etiqueta={seccion.label} icono={ICONO_SECCION[seccion.label] ?? <IconFolder />}
            activo={seccion.items.some(i => isItemActive(i.href))}>
            {cerrar => (
              <ul className="space-y-0.5 px-1.5 pb-1.5">
                {seccion.items.map(item => (
                  <li key={item.href}>
                    <Link href={item.href} onClick={e => { avisarSiNavega(e, item.href); cerrar() }} aria-current={isItemActive(item.href) ? 'page' : undefined}
                      className={`flex items-center gap-3 rounded-lg px-3 py-2.5 text-sm font-medium transition-colors ${
                        isItemActive(item.href) ? 'bg-accent text-black font-bold' : 'text-muted hover:text-text hover:bg-border'
                      }`}>
                      <span className="shrink-0">{item.icon}</span>
                      <LinkPendiente />
                      {item.label}
                    </Link>
                  </li>
                ))}
              </ul>
            )}
          </Desplegable>
        ))}
        {bottomItems.map(item => <Enlace key={item.href} item={item} activo={isItemActive(item.href)} />)}
        <ConNombre nombre="Reportar un problema">
          <button type="button" onClick={onReportar} aria-label="Reportar un problema" className={`${claseIcono(false)} cursor-pointer`}>
            <IconLifebuoy aria-hidden />
          </button>
        </ConNombre>
      </nav>
    </>
  )
}

function Enlace({ item, activo }: { item: NavItem; activo: boolean }) {
  return (
    <ConNombre nombre={item.label}>
      <Link href={item.href} aria-label={item.label} aria-current={activo ? 'page' : undefined} className={claseIcono(activo)}>
        {item.icon}
        <LinkPendiente />
      </Link>
    </ConNombre>
  )
}

/**
 * Ubica el panel al lado de su ícono. Va con `fixed` porque la lista de íconos
 * tiene scroll propio y lo recortaría; si no entra hacia abajo, sube.
 */
function ubicar(panel: HTMLElement | null) {
  const ancla = panel?.parentElement
  if (!panel || !ancla) return
  const a = ancla.getBoundingClientRect()
  const alto = panel.offsetHeight
  const top = alto < a.height ? a.top + (a.height - alto) / 2 : a.top
  panel.style.left = `${a.right}px`
  panel.style.top = `${Math.max(8, Math.min(top, window.innerHeight - alto - 8))}px`
}

/** El nombre del ícono, al pasar el mouse o al llegar con el teclado. */
function ConNombre({ nombre, children }: { nombre: string; children: ReactNode }) {
  const [visible, setVisible] = useState(false)
  return (
    <div className="shrink-0"
      onPointerEnter={e => { if (e.pointerType === 'mouse') setVisible(true) }}
      onPointerLeave={() => setVisible(false)}
      onFocus={e => { if (e.target.matches(':focus-visible')) setVisible(true) }}
      onBlur={() => setVisible(false)}
      onClick={() => setVisible(false)}>
      {children}
      {visible && (
        <div ref={ubicar} aria-hidden className="pointer-events-none fixed z-50 pl-3">
          <div className={`${clasePanel} whitespace-nowrap px-3 py-1.5 text-xs font-medium text-text`}>{nombre}</div>
        </div>
      )}
    </div>
  )
}

function Desplegable({ etiqueta, icono, activo = false, soloClic = false, children }: {
  etiqueta: string
  icono: ReactNode
  activo?: boolean
  /** Para paneles con un <select>: al abrir su lista el mouse «sale» del panel y lo cerraría. */
  soloClic?: boolean
  children: (cerrar: () => void) => ReactNode
}) {
  const [abierto, setAbierto] = useState<'mouse' | 'clic' | null>(null)
  const raiz = useRef<HTMLDivElement>(null)
  const boton = useRef<HTMLButtonElement>(null)
  const espera = useRef<ReturnType<typeof setTimeout>>(undefined)
  const cerrar = useCallback(() => setAbierto(null), [])

  useEffect(() => () => clearTimeout(espera.current), [])

  useEffect(() => {
    if (!abierto) return
    function alTocar(e: PointerEvent) {
      if (!raiz.current?.contains(e.target as Node)) cerrar()
    }
    function alTeclear(e: KeyboardEvent) {
      if (e.key !== 'Escape') return
      if (raiz.current?.contains(document.activeElement)) boton.current?.focus()
      cerrar()
    }
    document.addEventListener('pointerdown', alTocar)
    document.addEventListener('keydown', alTeclear)
    return () => {
      document.removeEventListener('pointerdown', alTocar)
      document.removeEventListener('keydown', alTeclear)
    }
  }, [abierto, cerrar])

  return (
    <div ref={raiz} className="shrink-0"
      onPointerEnter={e => {
        if (soloClic || e.pointerType !== 'mouse') return
        clearTimeout(espera.current)
        setAbierto(a => a ?? 'mouse')
      }}
      onPointerLeave={e => {
        if (soloClic || e.pointerType !== 'mouse') return
        // Un respiro para llegar al panel en diagonal sin que se cierre.
        espera.current = setTimeout(cerrar, 120)
      }}
      onBlur={e => { if (e.relatedTarget && !raiz.current?.contains(e.relatedTarget)) cerrar() }}>
      <button ref={boton} type="button" aria-label={etiqueta} aria-expanded={abierto !== null} title={soloClic ? etiqueta : undefined}
        onClick={() => setAbierto(a => (a === 'clic' ? null : 'clic'))}
        className={`${claseIcono(activo)} cursor-pointer ${abierto && !activo ? 'bg-surface2 text-text' : ''}`}>
        {icono}
      </button>
      {abierto && (
        <div ref={ubicar} className="fixed z-50 pl-3">
          <div className={`${clasePanel} max-h-[calc(100dvh-1rem)] min-w-52 overflow-y-auto scrollbar-thin`}>
            <p className="px-4 pb-1.5 pt-3 text-sm font-semibold text-text">{etiqueta}</p>
            {children(cerrar)}
          </div>
        </div>
      )}
    </div>
  )
}
