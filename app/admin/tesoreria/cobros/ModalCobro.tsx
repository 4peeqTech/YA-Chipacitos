'use client'

import AvisoMesCerrado from '../../gastos/AvisoMesCerrado'
import { useEffect, useRef, useState, useTransition } from 'react'
import { IconCircleCheck, IconPlus, IconUserPlus, IconX } from '@tabler/icons-react'
import Modal from '@/components/ui/Modal'
import DatePicker from '@/components/ui/DatePicker'
import CampoImporte from '@/components/ui/CampoImporte'
import SelectBuscador from '@/components/ui/SelectBuscador'
import { ChipGroup } from '@/components/ui/Chip'
import { Puntos } from '@/components/ui/Cargando'
import { Field, controlClass } from '@/components/ui/Field'
import { useToast } from '@/components/ui/ProveedorUI'
import { AvisoSinConfirmar, useSinConfirmar } from '@/components/ui/SinConfirmar'
import { cuitValido } from '@/lib/cuit'
import { formatearMonedaExacta } from '@/lib/formato'
import { TIPOS_CUENTA, cuentasParaForma, type TipoCuenta, type TipoForma } from '@/lib/gastos/formas'
import { totalCheques } from '@/lib/gastos/cheques'
import { UNIDAD_MAYORISTA, aplicacionesCobro, propuestaInicial, type FacturaPendiente } from '@/lib/gastos/cuentaCorriente'
import { altaRapidaCliente, pendientesDeCliente, registrarCobro } from '../acciones'
import SeleccionFacturas from '../clientes/SeleccionFacturas'
import type { CatalogosCobro } from './CobrosClient'

interface Props {
  open: boolean
  onClose: () => void
  catalogos: CatalogosCobro
  hoy: string
  /** Desde la ficha de un cliente (Tesorería › Clientes). */
  clienteInicial?: string
  unidadInicial?: string
}

interface ChequeForm {
  clave: number
  numero: string
  banco: string
  librador: string
  cuit: string
  fechaCobro: string
  importe: number | null
}

const botonTexto = 'presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl px-3 text-sm font-semibold text-text hover:bg-surface2 disabled:opacity-50'

// El cuerpo se monta al abrir (Modal no dibuja nada cerrado): arranca limpio cada vez.
export default function ModalCobro(props: Props) {
  return (
    <Modal open={props.open} onClose={props.onClose} title="Registrar cobro" size="lg" pantallaCompletaMobile>
      <Cuerpo {...props} />
    </Modal>
  )
}

function Cuerpo({ onClose, catalogos, hoy, clienteInicial, unidadInicial }: Props) {
  const toast = useToast()
  const [pendiente, startTransition] = useTransition()
  const claves = useRef(1)
  const [clientes, setClientes] = useState(catalogos.clientes)
  const [clienteId, setClienteId] = useState(clienteInicial ?? '')
  const [alta, setAlta] = useState(false)
  const [nombreNuevo, setNombreNuevo] = useState('')
  const [cuitNuevo, setCuitNuevo] = useState('')
  const [errorAlta, setErrorAlta] = useState('')
  const [unidad, setUnidad] = useState(unidadInicial ?? '')
  const [fecha, setFecha] = useState(hoy)
  const [forma, setForma] = useState(catalogos.formas.find(f => f.tipo === 'transferencia')?.nombre ?? catalogos.formas[0]?.nombre ?? '')
  const [cuentaId, setCuentaId] = useState('')
  const [importe, setImporte] = useState<number | null>(null)
  const [concepto, setConcepto] = useState('')
  const [cheques, setCheques] = useState<ChequeForm[]>([])
  const [intento, setIntento] = useState(false)
  // Cuenta corriente: lo que debe el cliente elegido y qué facturas cancela este cobro.
  const [facturas, setFacturas] = useState<{ cliente: string; lista: FacturaPendiente[] } | null>(null)
  const [elegidas, setElegidas] = useState<Set<string>>(new Set())

  useEffect(() => {
    if (!clienteId) return
    let vigente = true
    pendientesDeCliente(clienteId).then(r => {
      if (!vigente) return
      const lista = r.ok ? r.data : []
      setFacturas({ cliente: clienteId, lista })
      setElegidas(propuestaInicial(lista))
      // Un cliente del mayorista (con facturas de Posberry) se cobra desde Fábrica.
      if (lista.length > 0 && catalogos.unidades.includes(UNIDAD_MAYORISTA)) setUnidad(u => u || UNIDAD_MAYORISTA)
    })
    return () => { vigente = false }
  }, [clienteId, catalogos.unidades])
  const facturasCliente = facturas && facturas.cliente === clienteId ? facturas.lista : null

  const tipo = catalogos.formas.find(f => f.nombre === forma)?.tipo as TipoForma | undefined
  const conCheques = tipo === 'cheque_terceros' || tipo === 'echeq_terceros'
  // Primero las cuentas de la unidad que cobró.
  const cuentas = (tipo && !conCheques ? cuentasParaForma(tipo, catalogos.cuentas) : [])
    .sort((a, b) => Number(b.unidad === unidad) - Number(a.unidad === unidad) || a.nombre.localeCompare(b.nombre))
  const cuenta = cuentas.find(c => c.id === cuentaId) ?? null
  const cliente = clientes.find(c => c.id === clienteId) ?? null
  const total = conCheques ? totalCheques(cheques) : importe ?? 0

  function cambiarForma(f: string) {
    setForma(f)
    setCuentaId('')
    const t = catalogos.formas.find(x => x.nombre === f)?.tipo
    if ((t === 'cheque_terceros' || t === 'echeq_terceros') && cheques.length === 0) agregarCheque()
  }
  function agregarCheque() {
    setCheques(cs => [...cs, { clave: claves.current++, numero: '', banco: '', librador: '', cuit: '', fechaCobro: '', importe: null }])
  }
  const cambiarCheque = (clave: number, cambios: Partial<ChequeForm>) => setCheques(cs => cs.map(c => (c.clave === clave ? { ...c, ...cambios } : c)))

  function darDeAlta() {
    if (!nombreNuevo.trim()) { setErrorAlta('Falta el nombre.'); return }
    if (cuitNuevo.trim() && !cuitValido(cuitNuevo)) { setErrorAlta('El CUIT no es válido: son 11 números (o dejalo vacío).'); return }
    setErrorAlta('')
    startTransition(async () => {
      const r = await altaRapidaCliente({ nombre: nombreNuevo, cuit: cuitNuevo.trim() || null })
      if (!r.ok) { setErrorAlta(r.error); return }
      setClientes(cs => [...cs.filter(c => c.id !== r.data.id), r.data].sort((a, b) => a.nombre.localeCompare(b.nombre)))
      setClienteId(r.data.id)
      setAlta(false); setNombreNuevo(''); setCuitNuevo('')
    })
  }

  const errorCheque = conCheques ? (() => {
    if (cheques.length === 0) return 'Cargá los cheques que te dieron.'
    const vistos = new Set<string>()
    for (const c of cheques) {
      const n = c.numero.trim()
      if (!n) return 'Poné el número de cada cheque.'
      if (!c.banco.trim()) return `Poné el banco del cheque N° ${n}.`
      if (!(c.importe != null && c.importe > 0)) return `El importe del cheque N° ${n} tiene que ser mayor que cero.`
      if (!c.fechaCobro) return `Poné la fecha de cobro del cheque N° ${n}.`
      const clave = `${n}|${c.banco.trim().toLowerCase()}`
      if (vistos.has(clave)) return `El cheque N° ${n} está dos veces.`
      vistos.add(clave)
    }
    return null
  })() : null

  const error =
    !cliente ? 'Elegí el cliente.'
    : !unidad ? 'Elegí la unidad que cobró.'
    : !fecha ? 'Elegí la fecha del cobro.'
    : !tipo ? 'Elegí cómo se cobró.'
    : conCheques ? errorCheque
    : !cuenta ? 'Elegí a qué cuenta entra la plata.'
    : !(importe != null && importe > 0) ? 'Poné el importe.'
    : null

  const corte = useSinConfirmar('el cobro quedó registrado', onClose, pendiente)

  function guardar() {
    setIntento(true)
    if (error || !cliente) return
    startTransition(async () => {
      const r = await corte.llamar(registrarCobro({
        fecha, clienteId: cliente.id, unidad, forma, cuentaId: conCheques ? null : cuenta!.id, importe: conCheques ? 0 : importe ?? 0,
        concepto: concepto.trim() || null,
        cheques: conCheques ? cheques.map(c => ({
          numero: c.numero.trim(), banco: c.banco.trim(), librador: c.librador.trim() || null, cuitLibrador: c.cuit.trim() || null,
          importe: c.importe ?? 0, fechaEmision: null, fechaCobro: c.fechaCobro,
        })) : [],
        aplicaciones: facturasCliente ? aplicacionesCobro(facturasCliente, elegidas, total).aplicaciones : [],
      }))
      if (!r) return
      if (!r.ok) { toast.error(r.error); return }
      toast.success(conCheques
        ? `Cobro registrado · ${cheques.length === 1 ? '1 cheque' : `${cheques.length} cheques`} a la cartera por ${formatearMonedaExacta(total)}`
        : `Cobro registrado · ${formatearMonedaExacta(total)} a ${cuenta!.nombre}`)
      onClose()
    })
  }

  const marca = (falta: boolean) => (intento && falta ? 'border-brand-red' : '')

  return (
    <div className="space-y-5">
      <Field label="Cliente" obligatorio>
        <div className="flex items-start gap-2">
          <div className="min-w-0 flex-1">
            <SelectBuscador value={clienteId} onChange={setClienteId} ariaLabel="Cliente" placeholderVacio="Elegí el cliente…"
              opciones={clientes.map(c => ({ value: c.id, label: c.nombre, detalle: c.cuit ?? undefined }))} invalido={intento && !cliente} />
          </div>
          <button type="button" onClick={() => setAlta(v => !v)} className={botonTexto} aria-expanded={alta}>
            <IconUserPlus size={16} aria-hidden /> <span className="hidden sm:inline">Dar de alta</span><span className="sr-only sm:hidden">Dar de alta un cliente</span>
          </button>
        </div>
      </Field>
      {alta && (
        <div className="space-y-3 rounded-xl border border-border bg-surface2 p-3">
          <p className="text-sm font-semibold text-text">Cliente nuevo</p>
          <div className="grid gap-3 sm:grid-cols-2">
            <Field label="Nombre" obligatorio>
              <input value={nombreNuevo} onChange={e => setNombreNuevo(e.target.value)} maxLength={120} aria-label="Nombre del cliente nuevo" className={`${controlClass} min-h-11`} />
            </Field>
            <Field label="CUIT" ayuda="Opcional.">
              <input value={cuitNuevo} onChange={e => setCuitNuevo(e.target.value)} inputMode="numeric" placeholder="30-12345678-9" aria-label="CUIT del cliente nuevo" className={`${controlClass} min-h-11`} />
            </Field>
          </div>
          {errorAlta && <p role="alert" className="text-sm text-brand-red">{errorAlta}</p>}
          <div className="flex flex-wrap gap-2">
            <button type="button" onClick={darDeAlta} disabled={pendiente}
              className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl bg-accent px-4 text-sm font-semibold text-black disabled:opacity-50">
              {pendiente ? <Puntos /> : <IconPlus size={16} aria-hidden />} Dar de alta y elegir
            </button>
            <button type="button" onClick={() => setAlta(false)} disabled={pendiente} className={botonTexto}>Cancelar</button>
          </div>
        </div>
      )}

      <div className="grid gap-4 sm:grid-cols-2">
        <Field label="Unidad que cobró" obligatorio>
          <select aria-label="Unidad que cobró" value={unidad} onChange={e => setUnidad(e.target.value)} className={`${controlClass} min-h-11 ${marca(!unidad)}`}>
            <option value="">Elegí la unidad…</option>
            {catalogos.unidades.map(u => <option key={u} value={u}>{u}</option>)}
          </select>
        </Field>
        <Field label="Fecha del cobro" obligatorio>
          <DatePicker value={fecha} onChange={setFecha} max={hoy} ariaLabel="Fecha del cobro" className={`${controlClass} min-h-11`} />
        </Field>
        <AvisoMesCerrado fecha={fecha} className="sm:col-span-2" />
      </div>

      <Field label="Cómo se cobró" obligatorio>
        <ChipGroup opciones={catalogos.formas.map(f => ({ value: f.nombre, label: f.nombre }))} value={forma} onChange={cambiarForma} />
      </Field>

      {!conCheques && tipo && (
        <div className="grid gap-4 sm:grid-cols-2">
          <Field label="A la cuenta" obligatorio>
            <select aria-label="Cuenta a la que entra" value={cuenta?.id ?? ''} onChange={e => setCuentaId(e.target.value)} className={`${controlClass} min-h-11 ${marca(!cuenta)}`}>
              <option value="">{cuentas.length ? 'Elegí la cuenta…' : 'No hay cuentas de ese tipo'}</option>
              {cuentas.map(c => <option key={c.id} value={c.id}>{c.nombre} · {TIPOS_CUENTA[c.tipo as TipoCuenta] ?? c.tipo}{c.unidad ? ` · ${c.unidad}` : ''}</option>)}
            </select>
          </Field>
          <Field label="Importe" obligatorio>
            <CampoImporte value={importe} onChange={setImporte} ariaLabel="Importe del cobro" placeholder="0,00"
              className={`${controlClass} min-h-11 text-right text-base font-semibold tabular-nums ${marca(!(importe != null && importe > 0))}`} />
          </Field>
        </div>
      )}

      {conCheques && (
        <section aria-label="Cheques que te dieron" className="space-y-2">
          <p className="text-xs font-semibold uppercase tracking-wider text-accent-fg">Cheques que te dieron</p>
          <ul className="space-y-2">
            {cheques.map((c, i) => (
              <li key={c.clave} className="relative grid gap-3 rounded-xl border border-border p-3 sm:grid-cols-2">
                <Field label="N° del cheque" obligatorio>
                  <input value={c.numero} onChange={e => cambiarCheque(c.clave, { numero: e.target.value })} maxLength={40} inputMode="numeric"
                    aria-label={`Número del cheque ${i + 1}`} className={`${controlClass} min-h-11 ${marca(!c.numero.trim())}`} />
                </Field>
                <Field label="Banco" obligatorio>
                  <input value={c.banco} onChange={e => cambiarCheque(c.clave, { banco: e.target.value })} maxLength={80}
                    aria-label={`Banco del cheque ${i + 1}`} className={`${controlClass} min-h-11 ${marca(!c.banco.trim())}`} />
                </Field>
                <Field label="Se cobra el" obligatorio>
                  <DatePicker value={c.fechaCobro} onChange={v => cambiarCheque(c.clave, { fechaCobro: v })} ariaLabel={`Fecha de cobro del cheque ${i + 1}`}
                    className={`${controlClass} min-h-11 ${marca(!c.fechaCobro)}`} />
                </Field>
                <Field label="Importe" obligatorio>
                  <CampoImporte value={c.importe} onChange={v => cambiarCheque(c.clave, { importe: v })} ariaLabel={`Importe del cheque ${i + 1}`}
                    className={`${controlClass} min-h-11 text-right font-semibold tabular-nums`} />
                </Field>
                <Field label="Librador" ayuda={cliente ? `Si lo dejás vacío, ${cliente.nombre}.` : 'Si lo dejás vacío, el cliente.'}>
                  <input value={c.librador} onChange={e => cambiarCheque(c.clave, { librador: e.target.value })} maxLength={120}
                    aria-label={`Librador del cheque ${i + 1}`} className={`${controlClass} min-h-11`} />
                </Field>
                <Field label="CUIT del librador" ayuda="Opcional.">
                  <input value={c.cuit} onChange={e => cambiarCheque(c.clave, { cuit: e.target.value })} maxLength={20} inputMode="numeric"
                    aria-label={`CUIT del librador del cheque ${i + 1}`} className={`${controlClass} min-h-11`} />
                </Field>
                {cheques.length > 1 && (
                  <button type="button" onClick={() => setCheques(cs => cs.filter(x => x.clave !== c.clave))} aria-label={`Quitar el cheque ${i + 1}`}
                    className="presionable absolute right-1 top-1 flex size-11 items-center justify-center rounded-xl text-muted hover:bg-surface2 hover:text-brand-red">
                    <IconX size={16} aria-hidden />
                  </button>
                )}
              </li>
            ))}
          </ul>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <button type="button" onClick={agregarCheque} className="presionable min-h-11 inline-flex items-center gap-1.5 text-sm font-semibold underline underline-offset-4">
              <IconPlus size={15} aria-hidden /> Agregar otro cheque
            </button>
            <p className="text-sm text-muted">En cheques: <span className="font-semibold tabular-nums text-text">{formatearMonedaExacta(total)}</span></p>
          </div>
          <p className="text-xs text-muted">Los cheques quedan en la cartera (Tesorería › Cheques): no suman a ninguna cuenta hasta que se depositan.</p>
        </section>
      )}

      {cliente && (
        <SeleccionFacturas facturas={facturasCliente ?? []} cargando={!facturasCliente} elegidas={elegidas} onCambiar={setElegidas} importe={total} />
      )}

      <Field label="Concepto" ayuda="Opcional. Por ejemplo, el número de factura o de pedido.">
        <input value={concepto} onChange={e => setConcepto(e.target.value)} maxLength={300} aria-label="Concepto del cobro" className={`${controlClass} min-h-11`} />
      </Field>

      {intento && error && <p role="alert" className="text-sm font-medium text-brand-red">{error}</p>}

      <div className="sticky -bottom-4 -mx-4 -mb-4 grid grid-cols-2 gap-2 border-t border-border bg-surface px-4 pt-3 pb-[max(0.75rem,env(safe-area-inset-bottom))] sm:static sm:mx-0 sm:mb-0 sm:flex sm:flex-wrap sm:justify-end sm:bg-transparent sm:px-0 sm:pb-0">
        <AvisoSinConfirmar estado={corte} className="col-span-2 sm:basis-full" />
        <button type="button" onClick={corte.aviso ? corte.revisarYCerrar : onClose} disabled={pendiente || corte.revisando}
          className="presionable min-h-11 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2 disabled:opacity-50">{corte.aviso ? 'Cerrar y revisar' : 'Cancelar'}</button>
        <button type="button" onClick={guardar} disabled={pendiente || corte.revisando}
          className="presionable min-h-11 inline-flex items-center justify-center gap-2 rounded-xl bg-accent px-5 text-sm font-semibold text-black hover:opacity-90 disabled:opacity-50">
          {pendiente ? <Puntos /> : <IconCircleCheck size={16} aria-hidden />} Registrar cobro
        </button>
      </div>
    </div>
  )
}
