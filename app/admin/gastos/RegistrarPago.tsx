'use client'

import { useEffect, useRef, useState, useTransition } from 'react'
import { IconAlertTriangle, IconCircleCheck, IconFileText, IconPaperclip, IconX } from '@tabler/icons-react'
import Modal from '@/components/ui/Modal'
import DatePicker from '@/components/ui/DatePicker'
import CampoImporte from '@/components/ui/CampoImporte'
import { ChipGroup } from '@/components/ui/Chip'
import { Puntos } from '@/components/ui/Cargando'
import { Field, controlClass } from '@/components/ui/Field'
import { useToast } from '@/components/ui/ProveedorUI'
import { formatearFecha, formatearMonedaExacta } from '@/lib/formato'
import { mensajeError } from '@/lib/errores'
import { TIPOS_CUENTA, cuentasParaForma, type TipoCuenta } from '@/lib/gastos/formas'
import { repartir, totalAPagar, type CuentaPago, type FormaPago, type ItemPago } from '@/lib/gastos/pagos'
import { registrarPago, saldoFavorProveedor } from './acciones'
import { MAX_MB_ARCHIVO, TIPOS_ARCHIVO, subirArchivoGasto } from './archivos'

const botonSecundario = 'presionable min-h-11 inline-flex items-center justify-center gap-1.5 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2 disabled:opacity-50'

export interface ItemAPagar extends ItemPago {
  titulo: string
  detalle: string | null
  local: string
  deFudo?: boolean
}

interface Props {
  open: boolean
  proveedor: string
  proveedorId: string | null
  items: ItemAPagar[]
  cuentas: CuentaPago[]
  formas: FormaPago[]
  formaInicial: string | null
  /** «Confirmar débito»: la cuenta del débito automático. */
  cuentaInicial?: string | null
  hoy: string
  onCerrar: () => void
  onListo?: () => void
}

// Las que todavía no se registran acá: cuenta corriente no es un pago; los cheques de terceros salen de Cheques (G6).
const FUERA = new Set(['cta_cte', 'cheque_terceros'])

/** El cuerpo se monta al abrir (Modal no dibuja nada cerrado): arranca limpio cada vez. */
export default function RegistrarPago(props: Props) {
  return (
    <Modal open={props.open} onClose={props.onCerrar} title={`Pagar a ${props.proveedor}`} size="lg" pantallaCompletaMobile>
      <Cuerpo {...props} />
    </Modal>
  )
}

function Cuerpo({ proveedorId, items, cuentas, formas, formaInicial, cuentaInicial, hoy, onCerrar, onListo }: Props) {
  const toast = useToast()
  const [pendiente, startTransition] = useTransition()
  const [saldoFavor, setSaldoFavor] = useState(0)
  const [usarFavor, setUsarFavor] = useState(true)
  const total = totalAPagar(items)

  const opciones = formas.filter(f => !FUERA.has(f.tipo) && (f.tipo !== 'saldo_a_favor' || saldoFavor > 0))
  const inicial = opciones.find(f => f.nombre === formaInicial && f.tipo !== 'saldo_a_favor')
    ?? opciones.find(f => f.tipo === 'transferencia') ?? opciones[0]
  const [forma, setForma] = useState(inicial?.nombre ?? '')
  const tipoForma = formas.find(f => f.nombre === forma)?.tipo
  const esFavor = tipoForma === 'saldo_a_favor'
  const cuentasForma = tipoForma ? cuentasParaForma(tipoForma, cuentas) : []
  const [cuentaId, setCuentaId] = useState(cuentaInicial ?? '')
  const cuenta = cuentasForma.find(c => c.id === cuentaId) ?? (cuentasForma.length === 1 ? cuentasForma[0] : null)

  const [fecha, setFecha] = useState(hoy)
  const [importe, setImporte] = useState<number | null>(total)
  const [importeTocado, setImporteTocado] = useState(false)
  const [manual, setManual] = useState<Record<string, number | null> | null>(null)
  const [nota, setNota] = useState('')
  const [archivo, setArchivo] = useState<File | null>(null)
  const [intento, setIntento] = useState(false)
  const [subiendo, setSubiendo] = useState(false)
  const input = useRef<HTMLInputElement>(null)

  // Lo que el proveedor tiene a favor (pagos con sobrante).
  useEffect(() => {
    if (!proveedorId) return
    let vigente = true
    void saldoFavorProveedor(proveedorId).then(r => { if (vigente && r.ok) setSaldoFavor(r.data) })
    return () => { vigente = false }
  }, [proveedorId])

  const usar = esFavor ? Math.min(saldoFavor, total) : usarFavor ? Math.min(saldoFavor, total) : 0
  // Sin tocar, el importe es lo que falta después del saldo a favor.
  const importeEfectivo = esFavor ? 0 : importeTocado ? (importe ?? 0) : Math.max(Math.round((total - usar) * 100) / 100, 0)

  const auto = repartir(items, importeEfectivo, usar)
  const aplicaciones = manual
    ? items.map(i => ({ gastoId: i.gastoId, monto: i.esNc ? -i.saldo : (manual[i.gastoId] ?? 0), queda: i.esNc ? 0 : i.saldo - (manual[i.gastoId] ?? 0) }))
    : auto.aplicaciones
  const sumaAplicada = Math.round(aplicaciones.reduce((s, a) => s + a.monto, 0) * 100) / 100
  const disponible = Math.round((importeEfectivo + usar) * 100) / 100

  const error =
    !forma ? 'Elegí la forma de pago.'
    : !esFavor && !cuenta ? 'Elegí de qué cuenta sale la plata.'
    : !fecha ? 'Elegí la fecha del pago.'
    : !esFavor && !(importeEfectivo > 0) ? 'El importe tiene que ser mayor que cero.'
    : !manual && auto.sobra > 0.004 ? `El importe supera lo que falta pagar (${formatearMonedaExacta(total - usar)}).`
    : manual && aplicaciones.some(a => !items.find(i => i.gastoId === a.gastoId)?.esNc && (a.monto < 0 || a.queda < -0.004))
      ? 'A cada gasto se le aplica de cero hasta lo que le falta.'
    : manual && Math.abs(sumaAplicada - disponible) > 0.004
      ? `Lo que aplicás (${formatearMonedaExacta(sumaAplicada)}) no coincide con lo que pagás${usar ? ' más el saldo a favor' : ''} (${formatearMonedaExacta(disponible)}).`
    : !aplicaciones.some(a => a.monto > 0) ? 'Elegí al menos un gasto para pagar.'
    : null

  const ajusteDespues = !esFavor && cuenta?.ultimoAjuste && fecha && fecha <= cuenta.ultimoAjuste ? cuenta.ultimoAjuste : null

  function elegirArchivo(f: File | null) {
    if (f && f.size > MAX_MB_ARCHIVO * 1024 * 1024) {
      toast.error(`El comprobante pesa más de ${MAX_MB_ARCHIVO} MB. Sacale una foto más liviana o subí un PDF.`)
      if (input.current) input.current.value = ''
      return
    }
    setArchivo(f)
  }

  async function confirmar() {
    setIntento(true)
    if (error) return
    let comprobanteUrl: string | null = null
    if (archivo) {
      setSubiendo(true)
      try {
        comprobanteUrl = (await subirArchivoGasto(items[0].gastoId, archivo, 'pago')).ruta
      } catch (e) {
        toast.error(mensajeError(e, 'No se pudo subir el comprobante. Probá de nuevo o registrá el pago sin él.'))
        setSubiendo(false)
        return
      }
      setSubiendo(false)
    }
    startTransition(async () => {
      const r = await registrarPago({
        fecha,
        forma,
        cuentaId: esFavor ? null : cuenta!.id,
        importe: esFavor ? usar : importeEfectivo,
        usarAFavor: esFavor ? 0 : usar,
        comprobanteUrl,
        nota: nota.trim() || null,
        // Lo que se ve es lo que se guarda: los montos van explícitos (la base valida igual).
        aplicaciones: aplicaciones.filter(a => a.monto !== 0).map(a => ({ gastoId: a.gastoId, monto: a.monto })),
      })
      if (!r.ok) { toast.error(r.error); return }
      toast.success(`Pago registrado · ${formatearMonedaExacta(esFavor ? usar : importeEfectivo)}${usar && !esFavor ? ` más ${formatearMonedaExacta(usar)} a favor` : ''}`)
      onListo?.()
      onCerrar()
    })
  }

  const ocupado = pendiente || subiendo
  const nombreDe = (id: string) => items.find(i => i.gastoId === id)

  return (
    <div className="space-y-5">
      <Field label="Forma de pago" obligatorio>
        <ChipGroup
          opciones={opciones.map(f => ({ value: f.nombre, label: f.nombre }))}
          value={forma}
          onChange={f => { setForma(f); setCuentaId('') }}
        />
      </Field>

      <div className="grid gap-4 sm:grid-cols-2">
        {!esFavor && (
          <Field label="Desde la cuenta" obligatorio>
            <select
              aria-label="Desde la cuenta"
              value={cuenta?.id ?? ''}
              onChange={e => setCuentaId(e.target.value)}
              className={`${controlClass} min-h-11 ${intento && !cuenta ? 'border-brand-red' : ''}`}
            >
              <option value="">{cuentasForma.length ? 'Elegí la cuenta…' : 'No hay cuentas de ese tipo'}</option>
              {cuentasForma.map(c => (
                <option key={c.id} value={c.id}>{c.nombre} · {TIPOS_CUENTA[c.tipo as TipoCuenta] ?? c.tipo}{c.unidad ? ` · ${c.unidad}` : ''}</option>
              ))}
            </select>
          </Field>
        )}
        <Field label="Fecha del pago" obligatorio>
          <DatePicker ariaLabel="Fecha del pago" value={fecha} max={hoy} onChange={setFecha} className={`${controlClass} min-h-11`} />
        </Field>
        {!esFavor && (
          <Field label="Importe" obligatorio ayuda={total !== importeEfectivo + usar ? 'Si pagás una parte, lo que falta queda pendiente.' : undefined}>
            <CampoImporte
              value={importeTocado ? importe : importeEfectivo}
              onChange={v => { setImporte(v); setImporteTocado(true); setManual(null) }}
              ariaLabel="Importe del pago"
              className={`${controlClass} min-h-11 text-right text-base font-semibold tabular-nums`}
            />
          </Field>
        )}
      </div>

      {saldoFavor > 0 && !esFavor && (
        <label className="flex min-h-11 items-center gap-3 rounded-xl border border-success bg-green-bg px-4 py-2 text-sm font-medium text-success">
          <input type="checkbox" checked={usarFavor} onChange={e => { setUsarFavor(e.target.checked); setManual(null) }} className="h-5 w-5" />
          Usar {formatearMonedaExacta(Math.min(saldoFavor, total))} que el proveedor tiene a favor
        </label>
      )}
      {esFavor && (
        <p className="rounded-xl border border-success bg-green-bg px-4 py-3 text-sm font-medium text-success">
          Se paga con {formatearMonedaExacta(usar)} que el proveedor tiene a favor. No sale plata de ninguna cuenta.
        </p>
      )}

      <section aria-label="Cómo se aplica" className="space-y-2">
        <div className="flex flex-wrap items-baseline justify-between gap-2">
          <p className="text-xs font-semibold uppercase tracking-wider text-accent-fg">Cómo se aplica</p>
          {items.filter(i => !i.esNc).length > 1 && (
            manual
              ? <button type="button" onClick={() => setManual(null)} className="presionable min-h-11 text-xs font-semibold underline underline-offset-4">Repartir solo</button>
              : <button type="button" onClick={() => setManual(Object.fromEntries(auto.aplicaciones.map(a => [a.gastoId, a.monto])))}
                  className="presionable min-h-11 text-xs font-semibold underline underline-offset-4">Elegir cuánto a cada uno</button>
          )}
        </div>
        {!manual && <p className="text-xs text-muted">De lo que vence antes a lo que vence después. La nota de crédito descuenta primero.</p>}
        <ul className="divide-y divide-border overflow-hidden rounded-xl border border-border bg-surface">
          {aplicaciones.map(a => {
            const it = nombreDe(a.gastoId)!
            return (
              <li key={a.gastoId} className="flex flex-wrap items-center gap-x-3 gap-y-1 px-3 py-2">
                <div className="min-w-0 flex-1 basis-48">
                  <p className="text-sm font-medium text-text">{it.titulo}</p>
                  <p className="text-xs text-muted">
                    {it.local}{it.detalle ? ` · ${it.detalle}` : ''}
                    {it.esNc ? ' · nota de crédito: se usa entera'
                      : ` · vence ${formatearFecha(it.vence)} · `}
                    {!it.esNc && (a.queda <= 0.004
                      ? <span className="text-success">queda pagado</span>
                      : a.monto > 0 ? <span className="text-warning">queda en parte: faltan {formatearMonedaExacta(a.queda)}</span>
                      : <span>no le llega</span>)}
                  </p>
                </div>
                {manual && !it.esNc ? (
                  <div className="w-36">
                    <CampoImporte value={manual[a.gastoId] ?? null} onChange={v => setManual(m => ({ ...(m ?? {}), [a.gastoId]: v }))}
                      ariaLabel={`Cuánto se aplica a ${it.titulo}`} className={`${controlClass} min-h-11 text-right tabular-nums`} />
                  </div>
                ) : (
                  <p className={`text-sm font-semibold tabular-nums ${a.monto < 0 ? 'text-success' : 'text-text'}`}>
                    {a.monto < 0 ? '−' : ''}{formatearMonedaExacta(Math.abs(a.monto))}
                  </p>
                )}
              </li>
            )
          })}
        </ul>
      </section>

      {ajusteDespues && (
        <p className="flex gap-2 rounded-xl border border-warning bg-warning-bg px-4 py-3 text-sm font-medium text-warning">
          <IconAlertTriangle size={16} className="mt-0.5 shrink-0" aria-hidden />
          <span>Hay un ajuste de saldo del {formatearFecha(ajusteDespues)} en {cuenta?.nombre}: este pago cambia su saldo desde esa fecha y ya no va a coincidir con el conteo.</span>
        </p>
      )}

      <div className="grid gap-4 sm:grid-cols-2">
        <Field label="Comprobante" ayuda={`Opcional. Foto o PDF de hasta ${MAX_MB_ARCHIVO} MB.`}>
          {archivo ? (
            <div className="flex min-h-11 items-center gap-3 rounded-xl border border-border bg-surface2 px-3 py-2">
              <IconFileText size={18} className="shrink-0 text-accent-fg" aria-hidden />
              <span className="min-w-0 flex-1 truncate text-sm text-text">{archivo.name}</span>
              <button type="button" onClick={() => { setArchivo(null); if (input.current) input.current.value = '' }} disabled={ocupado}
                aria-label="Quitar el comprobante" className="presionable flex size-11 shrink-0 items-center justify-center rounded-xl text-muted hover:bg-surface hover:text-brand-red">
                <IconX size={16} aria-hidden />
              </button>
            </div>
          ) : (
            <label className="presionable flex min-h-11 cursor-pointer items-center gap-3 rounded-xl border border-dashed border-border px-4 py-3 text-sm text-muted hover:border-accent hover:text-text focus-within:border-accent">
              <IconPaperclip size={17} className="shrink-0" aria-hidden />
              Adjuntar el comprobante
              <input ref={input} type="file" accept={TIPOS_ARCHIVO} className="sr-only" onChange={e => elegirArchivo(e.target.files?.[0] ?? null)} />
            </label>
          )}
        </Field>
        <Field label="Nota" ayuda="Opcional. Por ejemplo, el número de la transferencia.">
          <input className={`${controlClass} min-h-11`} value={nota} onChange={e => setNota(e.target.value)} maxLength={300} aria-label="Nota del pago" />
        </Field>
      </div>

      {items.some(i => i.deFudo) && (
        <p className="text-xs text-muted">El pago queda anotado acá. En Fudo el gasto sigue figurando como impago: la app no cambia nada en Fudo.</p>
      )}
      {intento && error && <p role="alert" className="text-sm font-medium text-brand-red">{error}</p>}

      <div className="sticky bottom-0 -mx-4 grid grid-cols-2 gap-2 border-t border-border bg-surface px-4 py-3 sm:static sm:mx-0 sm:flex sm:justify-end sm:bg-transparent sm:px-0 sm:pb-0">
        <button type="button" onClick={onCerrar} disabled={ocupado} className={botonSecundario}>Cancelar</button>
        <button type="button" onClick={confirmar} disabled={ocupado}
          className="presionable min-h-11 inline-flex items-center justify-center gap-2 rounded-xl bg-accent px-5 text-sm font-semibold text-black hover:opacity-90 disabled:opacity-50">
          {ocupado ? <Puntos /> : <IconCircleCheck size={16} aria-hidden />}
          {subiendo ? 'Subiendo el comprobante…' : 'Registrar pago'}
        </button>
      </div>
    </div>
  )
}
