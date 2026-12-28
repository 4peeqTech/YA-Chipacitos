'use client'

import { useState, useTransition } from 'react'
import { IconBuildingStore, IconCircleCheck, IconKey, IconPlugConnected, IconPlus, IconTruckDelivery } from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import Modal from '@/components/ui/Modal'
import { Field, controlClass } from '@/components/ui/Field'
import { Puntos } from '@/components/ui/Cargando'
import { useConfirmar, useToast } from '@/components/ui/ProveedorUI'
import { formatearFechaHora } from '@/lib/formato'
import { desconectarPosberry, guardarConexionPosberry } from './acciones'

export interface ConexionPosberry {
  id: string
  uso: 'mayorista' | 'local'
  local: string | null
  api_key_fin: string
  probada_en: string | null
  probada_ok: boolean | null
  probada_error: string | null
  updated_at: string
  ultimo_ok: string | null
  ultimo_error: string | null
}

type Abierto = { uso: 'mayorista' } | { uso: 'local'; local: string | null } | null

const boton = 'presionable min-h-11 inline-flex items-center justify-center gap-1.5 rounded-xl px-4 text-sm font-semibold'

export default function ConexionPosberryClient({ conexiones, locales, respaldoEntorno, error }: {
  conexiones: ConexionPosberry[]
  locales: string[]
  respaldoEntorno: boolean
  error: boolean
}) {
  const toast = useToast()
  const confirmar = useConfirmar()
  const [abierto, setAbierto] = useState<Abierto>(null)
  const [, start] = useTransition()
  const mayorista = conexiones.find(c => c.uso === 'mayorista') ?? null
  const deLocales = conexiones.filter(c => c.uso === 'local')
  const libres = locales.filter(l => !deLocales.some(c => c.local === l))

  function desconectar(c: ConexionPosberry) {
    const quien = c.uso === 'mayorista' ? 'El mayorista' : c.local
    confirmar({
      titulo: 'Desconectar Posberry',
      mensaje: `${quien} deja de traer sus datos de Posberry y se borran sus claves. Lo que ya se trajo queda.`,
      textoConfirmar: 'Desconectar',
      peligroso: true,
      onConfirmar: () => start(async () => {
        const r = await desconectarPosberry(c.id)
        if (!r.ok) { toast.error(r.error); return }
        toast.success('Listo: se borraron las claves.')
      }),
    })
  }

  return (
    <div className="space-y-6">
      <PageHeader icono={IconPlugConnected} titulo="Conexión Posberry"
        descripcion="Las claves de la API de Posberry. Se sacan en Posberry › Apps Externas › «Ver» (API Key y API Secret)." />

      {error && <p role="alert" className="text-sm text-brand-red">No pudimos traer las conexiones. Recargá la página.</p>}

      <section className="space-y-3">
        <div>
          <h2 className="font-semibold text-text">Mayorista</h2>
          <p className="text-sm text-muted">De acá salen las facturas de venta y los clientes de Tesorería › Clientes (cuenta corriente).</p>
        </div>
        {mayorista ? (
          <Tarjeta c={mayorista} icono={<IconTruckDelivery size={18} aria-hidden />} titulo="Cuenta del mayorista"
            onCambiar={() => setAbierto({ uso: 'mayorista' })} onDesconectar={() => desconectar(mayorista)} />
        ) : (
          <div className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-dashed border-border p-4">
            <p className="text-sm text-muted">
              {respaldoEntorno
                ? 'Sin claves cargadas acá: se están usando las del servidor (variables de Vercel). Cargalas acá para poder cambiarlas sin un deploy.'
                : 'Sin claves: Tesorería › Clientes no puede traer las ventas.'}
            </p>
            <button type="button" onClick={() => setAbierto({ uso: 'mayorista' })} className={`${boton} bg-accent text-black hover:opacity-90`}>
              <IconKey size={16} aria-hidden /> Cargar claves
            </button>
          </div>
        )}
      </section>

      <section className="space-y-3">
        <div className="flex flex-wrap items-end justify-between gap-3">
          <div>
            <h2 className="font-semibold text-text">Locales con Posberry</h2>
            <p className="text-sm text-muted">Los locales que venden con Posberry en vez de Fudo (por ejemplo, Goya e Ituzaingó). Sus ventas se van a usar en la liquidación semanal.</p>
          </div>
          {libres.length > 0 && (
            <button type="button" onClick={() => setAbierto({ uso: 'local', local: null })} className={`${boton} border border-border text-text hover:bg-surface2`}>
              <IconPlus size={16} aria-hidden /> Conectar un local
            </button>
          )}
        </div>
        {deLocales.length === 0 ? (
          <p className="rounded-xl border border-dashed border-border p-4 text-sm text-muted">Todavía no hay locales conectados.</p>
        ) : (
          <div className="grid gap-3 lg:grid-cols-2">
            {deLocales.map(c => (
              <Tarjeta key={c.id} c={c} icono={<IconBuildingStore size={18} aria-hidden />} titulo={c.local ?? 'Local'}
                onCambiar={() => setAbierto({ uso: 'local', local: c.local })} onDesconectar={() => desconectar(c)} />
            ))}
          </div>
        )}
      </section>

      {abierto && (
        <ModalClaves abierto={abierto} locales={abierto.uso === 'local' && abierto.local ? [abierto.local] : libres} onClose={() => setAbierto(null)} />
      )}
    </div>
  )
}

function Tarjeta({ c, icono, titulo, onCambiar, onDesconectar }: {
  c: ConexionPosberry
  icono: React.ReactNode
  titulo: string
  onCambiar: () => void
  onDesconectar: () => void
}) {
  return (
    <div className="space-y-3 rounded-xl border border-border bg-surface p-4">
      <div className="flex items-start gap-3">
        <span className="flex size-9 shrink-0 items-center justify-center rounded-lg bg-accent-bg text-accent">{icono}</span>
        <div className="min-w-0 flex-1">
          <p className="font-semibold text-text">{titulo}</p>
          <p className="text-sm text-muted">API Key terminada en <span className="font-mono text-text">…{c.api_key_fin}</span></p>
        </div>
      </div>
      <ul className="space-y-1 text-sm">
        <li className={c.probada_ok === false ? 'text-danger' : c.probada_ok ? 'text-success' : 'text-muted'}>
          {c.probada_ok ? <IconCircleCheck size={15} className="mr-1 inline" aria-hidden /> : null}
          {c.probada_ok === true ? 'Posberry aceptó las claves' : c.probada_ok === false ? `Posberry rechazó las claves: ${c.probada_error ?? ''}` : 'Sin probar (Posberry no respondió al guardar)'}
          {c.probada_en ? ` · ${formatearFechaHora(c.probada_en)}` : ''}
        </li>
        {c.uso === 'mayorista' && (
          <li className="text-muted">
            Última importación buena: {c.ultimo_ok ? formatearFechaHora(c.ultimo_ok) : 'todavía ninguna'}
            {c.ultimo_error && <span className="block text-danger">La última falló: {c.ultimo_error}</span>}
          </li>
        )}
      </ul>
      <div className="flex flex-wrap gap-2">
        <button type="button" onClick={onCambiar} className={`${boton} border border-border text-text hover:bg-surface2`}>Cambiar claves</button>
        <button type="button" onClick={onDesconectar} className={`${boton} text-muted hover:bg-surface2 hover:text-brand-red`}>Desconectar</button>
      </div>
    </div>
  )
}

function ModalClaves({ abierto, locales, onClose }: { abierto: NonNullable<Abierto>; locales: string[]; onClose: () => void }) {
  const toast = useToast()
  const [pendiente, start] = useTransition()
  const [local, setLocal] = useState(abierto.uso === 'local' ? abierto.local ?? '' : '')
  const [apiKey, setApiKey] = useState('')
  const [apiSecret, setApiSecret] = useState('')
  const [error, setError] = useState('')

  function guardar(e: React.FormEvent) {
    e.preventDefault()
    if (abierto.uso === 'local' && !local) { setError('Elegí el local.'); return }
    if (apiKey.trim().length < 8 || apiSecret.trim().length < 8) { setError('Pegá el API Key y el API Secret completos.'); return }
    setError('')
    start(async () => {
      const r = await guardarConexionPosberry({ uso: abierto.uso, local: abierto.uso === 'local' ? local : null, apiKey, apiSecret })
      if (!r.ok) { setError(r.error); return }
      toast.success(r.data.probada ? 'Listo: Posberry aceptó las claves y quedaron guardadas.' : 'Claves guardadas. Posberry no respondió: se prueban en la próxima importación.')
      onClose()
    })
  }

  return (
    <Modal open onClose={onClose} title={abierto.uso === 'mayorista' ? 'Claves del mayorista' : 'Claves de un local'} size="lg" pantallaCompletaMobile>
      <form onSubmit={guardar} className="space-y-4">
        <p className="text-sm text-muted">En Posberry, entrá a <strong className="text-text">Apps Externas</strong>, tocá <strong className="text-text">Ver</strong> en la integración y copiá las dos claves. Antes de guardarlas se prueban contra Posberry.</p>
        {abierto.uso === 'local' && (
          <Field label="Local" obligatorio>
            <select aria-label="Local" value={local} onChange={e => setLocal(e.target.value)} className={`${controlClass} min-h-11`} disabled={locales.length === 1 && !!abierto.local}>
              <option value="">Elegí el local…</option>
              {locales.map(l => <option key={l} value={l}>{l}</option>)}
            </select>
          </Field>
        )}
        <Field label="API Key" obligatorio>
          <input value={apiKey} onChange={e => setApiKey(e.target.value)} autoComplete="off" spellCheck={false} aria-label="API Key"
            className={`${controlClass} min-h-11 font-mono`} />
        </Field>
        <Field label="API Secret" obligatorio ayuda="No se vuelve a mostrar: si lo perdés, regeneralo en Posberry y cargalo de nuevo.">
          <input value={apiSecret} onChange={e => setApiSecret(e.target.value)} type="password" autoComplete="off" spellCheck={false} aria-label="API Secret"
            className={`${controlClass} min-h-11 font-mono`} />
        </Field>
        {error && <p role="alert" className="text-sm font-medium text-brand-red">{error}</p>}
        <div className="sticky -bottom-4 -mx-4 -mb-4 grid grid-cols-2 gap-2 border-t border-border bg-surface px-4 pt-3 pb-[max(0.75rem,env(safe-area-inset-bottom))] sm:static sm:mx-0 sm:mb-0 sm:flex sm:justify-end sm:bg-transparent sm:px-0 sm:pb-0">
          <button type="button" onClick={onClose} disabled={pendiente} className={`${boton} border border-border text-text hover:bg-surface2`}>Cancelar</button>
          <button type="submit" disabled={pendiente} className={`${boton} bg-accent text-black hover:opacity-90 disabled:opacity-50`}>
            {pendiente ? <Puntos /> : <IconKey size={16} aria-hidden />} Probar y guardar
          </button>
        </div>
      </form>
    </Modal>
  )
}
