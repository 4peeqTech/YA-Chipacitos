import { createClientTipado } from '@/lib/supabase/server'
import { redirect } from 'next/navigation'
import NomencladorClient from './NomencladorClient'
import type {
  ItemNom, ExternoNom, ComponenteNom, CategoriaNom, SaborNom, PresentacionNom,
  FudoFila, FudoLocalEstado, FudoSugerencia, InsumoCompras,
} from '@/lib/nomenclador/tipos'

export const metadata = { title: 'Nomenclador | YA! Chipacitos' }
// «Traer ahora» (catálogo de Fudo de todos los locales) puede tardar: las
// server actions de la página usan este tope.
export const maxDuration = 60

// Son unos cientos de filas: se trae todo y se filtra en el navegador (D8).
export default async function NomencladorPage() {
  const supabase = await createClientTipado()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) redirect('/login')

  const [
    { data: items }, { data: externos }, { data: componentes },
    { data: categorias }, { data: sabores }, { data: presentaciones },
    fudo, { data: fudoLocales }, { data: fudoSugerencias, error: errorSugerencias },
    { data: compras },
  ] = await Promise.all([
    supabase.from('nomenclador_items')
      .select('id, codigo, tipo, nombre, nombres_alternativos, categoria_id, sabor_id, presentacion_id, variante_de, unidad_base, rinde_cantidad, notas, a_revisar, estado')
      .order('codigo'),
    supabase.from('nomenclador_externos')
      .select('id, sistema, codigo, nombre, item_id, origen, activo, notas')
      .order('sistema').order('codigo'),
    supabase.from('nomenclador_componentes')
      .select('item_id, componente_id, cantidad, unidad, merma_pct, orden, notas')
      .order('orden'),
    supabase.from('nomenclador_categorias').select('id, nombre, tipo, orden, activo').order('orden'),
    supabase.from('nomenclador_sabores').select('id, nombre, nombres_alternativos, orden, activo').order('orden'),
    supabase.from('nomenclador_presentaciones').select('id, nombre, cantidad, unidad, orden, activo').order('orden'),
    leerCatalogoFudo(supabase),
    supabase.from('fudo_catalogo_locales').select('local, ultima_ok, ultimo_intento, ultimo_error, productos').order('local'),
    supabase.rpc('nomenclador_fudo_sugerencias'),
    // Insumos de Compras que apuntan a cada ítem (si quien mira tiene acceso a Compras).
    supabase.from('compras_items').select('id, nombre, estado, nomenclador_item_id').not('nomenclador_item_id', 'is', null).order('nombre'),
  ])

  if (errorSugerencias) console.error('[nomenclador] no se pudieron calcular las sugerencias de Fudo:', errorSugerencias.message)

  return (
    <NomencladorClient
      items={(items ?? []) as ItemNom[]}
      externos={(externos ?? []) as ExternoNom[]}
      componentes={(componentes ?? []) as ComponenteNom[]}
      categorias={(categorias ?? []) as CategoriaNom[]}
      sabores={(sabores ?? []) as SaborNom[]}
      presentaciones={(presentaciones ?? []) as PresentacionNom[]}
      fudo={fudo}
      fudoLocales={(fudoLocales ?? []) as FudoLocalEstado[]}
      fudoSugerencias={(fudoSugerencias ?? []) as FudoSugerencia[]}
      compras={(compras ?? []) as InsumoCompras[]}
    />
  )
}

// fudo_catalogo pasa las 1000 filas (8 locales × ~150 productos), que es lo
// máximo que devuelve una consulta: se trae por páginas.
async function leerCatalogoFudo(supabase: Awaited<ReturnType<typeof createClientTipado>>): Promise<FudoFila[]> {
  const filas: FudoFila[] = []
  const PAGINA = 1000
  for (let desde = 0; ; desde += PAGINA) {
    const { data, error } = await supabase.from('fudo_catalogo')
      .select('local, fudo_id, nombre, nombre_anterior, categoria_fudo, en_fudo, estado, item_id, decidido_en, decidido:profiles!fudo_catalogo_decidido_por_fkey(nombre)')
      .order('local').order('fudo_id')
      .range(desde, desde + PAGINA - 1)
    if (error) { console.error('[nomenclador] no se pudo leer fudo_catalogo:', error.message); break }
    for (const f of data ?? []) {
      const { decidido, ...resto } = f
      filas.push({ ...resto, estado: resto.estado as FudoFila['estado'], decidido_por_nombre: decidido?.nombre ?? null })
    }
    if ((data ?? []).length < PAGINA) break
  }
  return filas
}
