'use client'

import Link from 'next/link'
import Image from 'next/image'
import { usePathname, useRouter } from 'next/navigation'
import { createClient } from '@/lib/supabase/client'
import { useState, useEffect, useRef, type ReactNode } from 'react'
import { HelpCircle, LifeBuoy, ChevronDown, ChevronUp, Sun, Moon, LogOut } from 'lucide-react'
import { MODULOS } from '@/lib/modulos'
import { pantallaDeGastosOculta } from '@/lib/gastosOculto'
import { TicketWidget } from '@4peeqtech/ticket-widget'
import { TICKET_WIDGET_CONFIG } from '@/lib/ticketWidget'
import { BotonAnchoMenu, useMenuAngosto } from './MenuLateral'
import MenuAngosto from './MenuAngosto'
import LinkPendiente from './LinkPendiente'

interface SidebarProps {
  nombre: string
  rolLabel?: string
  /** Si se omite, el usuario ve todos los módulos (admin). Si se pasa, solo ve los incluidos. */
  modulosPermitidos?: string[]
  usuarioEmail?: string
  /** Selector de área (BarraContexto compacta), debajo del logo. */
  contexto?: ReactNode
}

export interface NavItem {
  href: string
  label: string
  icon: ReactNode
}

export interface NavSection {
  label: string
  items: NavItem[]
}

const bottomStandaloneItems: NavItem[] = [
  { href: '/ayuda', label: 'Ayuda', icon: <HelpCircle size={16} /> },
]

export default function Sidebar({ nombre, rolLabel = 'Admin', modulosPermitidos, usuarioEmail, contexto }: SidebarProps) {
  const pathname = usePathname()
  const router = useRouter()
  const supabase = createClient()
  const [expandedSections, setExpandedSections] = useState<Set<string>>(new Set())
  const [ticketAbierto, setTicketAbierto] = useState(false)
  const [perfilAbierto, setPerfilAbierto] = useState(false)
  const [light, setLight] = useState(false)
  const angosto = useMenuAngosto()
  const perfilRef = useRef<HTMLDivElement>(null)

  useEffect(() => {
    setLight(document.documentElement.classList.contains('light'))
  }, [])

  useEffect(() => {
    if (!perfilAbierto) return
    function onClickFuera(e: MouseEvent) {
      if (perfilRef.current && !perfilRef.current.contains(e.target as Node)) setPerfilAbierto(false)
    }
    document.addEventListener('mousedown', onClickFuera)
    return () => document.removeEventListener('mousedown', onClickFuera)
  }, [perfilAbierto])

  function toggleTheme() {
    const next = !light
    setLight(next)
    if (next) {
      document.documentElement.classList.add('light')
      document.cookie = 'theme=light; path=/; max-age=31536000'
    } else {
      document.documentElement.classList.remove('light')
      document.cookie = 'theme=dark; path=/; max-age=31536000'
    }
  }

  // Los módulos `oculto` no son ítems del menú: se llega a ellos por una
  // pestaña o un link. Siguen en MODULOS por el guard de permisos.
  // Con GASTOS_OCULTO, las pantallas de Gastos no aparecen para nadie, Admin incluido.
  const modulosDelMenu = MODULOS.filter(m => !m.oculto && !pantallaDeGastosOculta(m.key))
  const modulosVisibles = modulosPermitidos
    ? modulosDelMenu.filter(m => modulosPermitidos.includes(m.key))
    : modulosDelMenu

  const standaloneItems: NavItem[] = modulosVisibles
    .filter(m => !m.section)
    .map(m => ({ href: m.href, label: m.label, icon: m.icon }))

  const sections: NavSection[] = Object.values(
    modulosVisibles.reduce((acc, m) => {
      if (!m.section) return acc
      if (!acc[m.section]) acc[m.section] = { label: m.section, items: [] }
      acc[m.section].items.push({ href: m.href, label: m.label, icon: m.icon })
      return acc
    }, {} as Record<string, NavSection>)
  )

  // Abre automáticamente la sección activa
  useEffect(() => {
    const activeSection = sections.find(s => s.items.some(i => pathname.startsWith(i.href)))
    if (activeSection) {
      setExpandedSections(new Set([activeSection.label]))
    }
  }, [pathname])

  const toggleSection = (sectionLabel: string) => {
    const newExpanded = new Set(expandedSections)
    if (newExpanded.has(sectionLabel)) {
      newExpanded.delete(sectionLabel)
    } else {
      newExpanded.add(sectionLabel)
    }
    setExpandedSections(newExpanded)
  }

  async function handleLogout() {
    await supabase.auth.signOut()
    router.push('/login')
    router.refresh()
  }

  const allNavItems = [...standaloneItems, ...sections.flatMap(s => s.items), ...bottomStandaloneItems]
  const isItemActive = (href: string) => {
    const best = allNavItems
      .filter(item => pathname === item.href || pathname.startsWith(item.href + '/'))
      .sort((a, b) => b.href.length - a.href.length)[0]
    return best?.href === href
  }

  return (
    <aside className={`hidden lg:flex flex-col ${angosto ? 'w-16' : 'w-60'} bg-surface border-r border-border h-[calc(100dvh-var(--alto-banner,0px))] fixed left-0 top-[var(--alto-banner,0px)] z-40`}>
      {angosto ? (
        <MenuAngosto
          standaloneItems={standaloneItems}
          sections={sections}
          bottomItems={bottomStandaloneItems}
          isItemActive={isItemActive}
          contexto={contexto}
          onReportar={() => setTicketAbierto(true)}
        />
      ) : (<>
      {/* Logo */}
      <div className="pl-5 pr-3 py-4 border-b border-border flex items-center gap-2.5">
        <Image src="/chipacitos-logo.png" alt="YA! Chipacitos" width={48} height={48} className="rounded-lg shrink-0" />
        <div className="flex-1 min-w-0">
          <p className="font-['Syne'] font-bold text-accent text-sm leading-tight">YA! Chipacitos</p>
          <p className="text-muted text-3xs mt-0.5">Sistema de gestión</p>
        </div>
        <BotonAnchoMenu />
      </div>
      {contexto && <div className="px-4 py-3 border-b border-border">{contexto}</div>}

      {/* Nav links */}
      <nav className="flex-1 px-3 py-4 space-y-3 overflow-y-auto scrollbar-thin">
        {/* Standalone items */}
        {standaloneItems.map(item => (
          <Link
            key={item.href}
            href={item.href}
            className={`flex items-center gap-3 px-3 py-2.5 rounded-xl text-sm font-medium transition-all ${
              isItemActive(item.href)
                ? 'bg-accent text-black font-bold'
                : 'text-muted hover:text-text hover:bg-surface2'
            }`}
          >
            <span className="text-base">{item.icon}</span>
            <LinkPendiente />
            {item.label}
          </Link>
        ))}

        {/* Sections */}
        {sections.map(section => (
          <div key={section.label}>
            <button
              onClick={() => toggleSection(section.label)}
              className="w-full flex items-center justify-between px-3 py-2.5 text-xs font-semibold text-muted hover:text-text transition-colors uppercase tracking-wider"
            >
              {section.label}
              <ChevronDown
                size={14}
                className={`text-faint transition-transform ${expandedSections.has(section.label) ? '' : '-rotate-90'}`}
              />
            </button>

            {expandedSections.has(section.label) && (
              <div className="space-y-1 pl-2">
                {section.items.map(item => (
                  <Link
                    key={item.href}
                    href={item.href}
                    className={`flex items-center gap-3 px-3 py-2.5 rounded-xl text-sm font-medium transition-all ${
                      isItemActive(item.href)
                        ? 'bg-accent text-black font-bold'
                        : 'text-muted hover:text-text hover:bg-surface2'
                    }`}
                  >
                    <span className="text-base">{item.icon}</span>
            <LinkPendiente />
                    {item.label}
                  </Link>
                ))}
              </div>
            )}
          </div>
        ))}

        {/* Ayuda al final */}
        {bottomStandaloneItems.map(item => (
          <Link
            key={item.href}
            href={item.href}
            className={`flex items-center gap-3 px-3 py-2.5 rounded-xl text-sm font-medium transition-all ${
              isItemActive(item.href)
                ? 'bg-accent text-black font-bold'
                : 'text-muted hover:text-text hover:bg-surface2'
            }`}
          >
            <span className="text-base">{item.icon}</span>
            <LinkPendiente />
            {item.label}
          </Link>
        ))}

        <button
          onClick={() => setTicketAbierto(true)}
          className="w-full flex items-center gap-3 px-3 py-2.5 rounded-xl text-sm font-medium text-muted hover:text-text hover:bg-surface2 transition-all cursor-pointer"
        >
          <LifeBuoy size={16} />
          Reportar un problema
        </button>
      </nav>
      </>)}

      <TicketWidget
        isOpen={ticketAbierto}
        onClose={() => setTicketAbierto(false)}
        endpoint={TICKET_WIDGET_CONFIG.endpoint}
        appOrigen={TICKET_WIDGET_CONFIG.appOrigen}
        empresaNombre={TICKET_WIDGET_CONFIG.empresaNombre}
        usuarioEmail={usuarioEmail}
        usuarioNombre={nombre}
        logoUrl={TICKET_WIDGET_CONFIG.logoUrl}
      />

      {/* User footer — un solo botón de perfil que despliega tema/logout hacia arriba */}
      <div ref={perfilRef} className="relative px-3 py-3 border-t border-border">
        {perfilAbierto && (
          <div className={`absolute bottom-full left-3 ${angosto ? 'w-48' : 'right-3'} mb-2 bg-surface2 border border-border rounded-xl overflow-hidden shadow-[0_8px_24px_rgba(0,0,0,.4)]`}>
            <button
              onClick={() => { toggleTheme(); setPerfilAbierto(false) }}
              className="w-full flex items-center gap-3 px-3 py-2.5 text-xs font-medium text-muted hover:text-text hover:bg-border transition-colors"
            >
              {light ? <Moon size={15} /> : <Sun size={15} />}
              {light ? 'Tema oscuro' : 'Tema claro'}
            </button>
            <button
              onClick={handleLogout}
              className="w-full flex items-center gap-3 px-3 py-2.5 text-xs font-medium text-muted hover:text-text hover:bg-border transition-colors border-t border-border"
            >
              <LogOut size={15} />
              Cerrar sesión
            </button>
          </div>
        )}
        <button
          onClick={() => setPerfilAbierto(o => !o)}
          aria-expanded={perfilAbierto}
          aria-label={angosto ? `Tu cuenta: ${nombre}` : undefined}
          title={angosto ? nombre : undefined}
          className={`w-full flex items-center gap-3 py-1 rounded-lg hover:bg-surface2 transition-colors ${angosto ? 'justify-center' : 'px-1'}`}
        >
          <div className="w-8 h-8 bg-accent rounded-full flex items-center justify-center shrink-0">
            <span className="text-black text-xs font-bold">{nombre.charAt(0)}</span>
          </div>
          {!angosto && (<>
          <div className="flex-1 min-w-0 text-left">
            <p className="text-text text-xs font-medium truncate">{nombre}</p>
            <p className="text-muted text-3xs">{rolLabel}</p>
          </div>
          <ChevronUp size={14} className={`text-faint shrink-0 transition-transform ${perfilAbierto ? '' : 'rotate-180'}`} />
          </>)}
        </button>
      </div>
    </aside>
  )
}
