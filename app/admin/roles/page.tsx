export const dynamic = 'force-dynamic'

import { IconShield } from '@tabler/icons-react'
import { cargarAcceso } from '@/lib/permisos/servidor'
import SinGestion from '@/components/permisos/SinGestion'
import { puede } from '@/lib/permisos/acceso'
import { ACCIONES, esArea, type Area } from '@/lib/permisos/catalogo'
import RolesClient, { type CambioDeRol, type RolEditable } from './RolesClient'

export const metadata = { title: 'Roles | YA! Chipacitos' }

export default async function RolesPage() {
  const { supabase, acceso } = await cargarAcceso()
  if (!puede(acceso, ACCIONES.gestionarUsuarios)) return <SinGestion icono={IconShield} titulo="Roles" />

  const [{ data: roles }, { data: todos }, { data: areas }, { data: permisos }, { data: cambios }] = await Promise.all([
    supabase.from('roles').select('*').order('created_at'),
    supabase.from('profiles').select('id, nombre, rol, estado').order('nombre'),
    supabase.from('rol_areas').select('rol_key, area'),
    supabase.from('rol_permisos').select('rol_key, permiso'),
    // Historial de cada rol: la fila del rol (sin persona) que escribe roles_guardar.
    supabase.from('permisos_historial').select('id, rol_key, cambio, hecho_por, created_at')
      .is('persona_id', null).not('rol_key', 'is', null).order('created_at', { ascending: false }).limit(300),
  ])
  const perfiles = (todos ?? []).filter(p => p.estado === 'activo')
  const nombres = new Map((todos ?? []).map(p => [p.id, p.nombre]))
  const historial: CambioDeRol[] = (cambios ?? []).map(h => ({
    id: h.id,
    rol_key: h.rol_key as string,
    cambio: (h.cambio ?? {}) as Record<string, unknown>,
    por: h.hecho_por ? nombres.get(h.hecho_por) ?? 'alguien que ya no está' : 'el sistema',
    created_at: h.created_at,
  }))

  const lista: RolEditable[] = (roles ?? []).map(r => ({
    key: r.key,
    nombre: r.nombre,
    color: r.color,
    es_sistema: r.es_sistema,
    areas: (areas ?? []).filter(a => a.rol_key === r.key).map(a => a.area).filter(esArea) as Area[],
    permisos: (permisos ?? []).filter(p => p.rol_key === r.key).map(p => p.permiso),
    personas: (perfiles ?? []).filter(p => p.rol === r.key).map(p => p.nombre),
  }))

  return <RolesClient rolesIniciales={lista} historialInicial={historial} puedeGestionar={puede(acceso, ACCIONES.gestionarUsuarios)} />
}
