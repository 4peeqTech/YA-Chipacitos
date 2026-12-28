'use client'

import AvisoMesCerrado from './AvisoMesCerrado'
import { useEffect, useRef, useState, useTransition } from 'react'
import { unstable_rethrow } from 'next/navigation'
import { IconAlertTriangle, IconCircleCheck, IconFileText, IconPaperclip, IconPlus, IconX } from '@tabler/icons-react'
import Modal from '@/components/ui/Modal'
import DatePicker from '@/components/ui/DatePicker'
import CampoImporte from '@/components/ui/CampoImporte'
import { ChipGroup } from '@/components/ui/Chip'
import { Puntos } from '@/components/ui/Cargando'
import { Field, controlClass } from '@/components/ui/Field'
import { useAcceso } from '@/components/ui/AccesoModulos'
import { useToast } from '@/components/ui/ProveedorUI'
import { puede } from '@/lib/permisos/acceso'
import { formatearFecha, formatearMonedaExacta } from '@/lib/formato'
import { mensajeError, sinConfirmar } from '@/lib/errores'
import { TIPOS_CUENTA, cuentaQuePide, cuentasParaForma, type TipoCuenta } from '@/lib/gastos/formas'
import { conCuotas, cuantasCuotas, cuotasAPagar, estaPartido, identificarGasto, queCancela, repartir, repartirPorVencimiento, totalAPagar, type CuentaPago, type CuotaPendiente, type FormaPago, type ItemPago } from '@/lib/gastos/pagos'
import { chequesPorCuota, resumenTerceros, tipoTexto, totalCheques, validarChequesPropios, type ChequeFila, type ChequeNuevo } from '@/lib/gastos/cheques'
import { cuotasDeCompra, nombreMesCorto } from '@/lib/gastos/tarjeta'
import ModalCuenta, { type UnidadCuenta } from '../cajas/ModalCuenta'
import { unidadesParaCuenta } from '../tesoreria/acciones'
import { chequesEnCartera, descripcionesGastos, registrarPago, saldoFavorProveedor } from './acciones'
import { ListaCancela, PagoRegistrado, type PagoHecho, type RenglonCancela } from './QueCancela'
import { MAX_MB_ARCHIVO, TIPOS_ARCHIVO, subirArchivoGasto } from './archivos'

const botonSecundario = 'presionable min-h-11 inline-flex items-center justify-center gap-1.5 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2 disabled:opacity-50'

export interface ItemAPagar extends ItemPago {
  /** La cuenta del gasto. */
  titulo: string
  /** Lo que escribió quien lo cargó. Sin definir, se busca al abrir. */
  descripcion?: string | null
  comprobante: string | null
  local: string
  deFudo?: boolean
  /** Compra de un local a la fábrica: se paga con la liquidación semanal; a mano, solo si hace falta (20-12). */
  compraInterna?: boolean
  /** R3: sus cuotas con saldo, de la más vieja a la más nueva. Con una o ninguna no hay nada para elegir. */
  cuotas?: CuotaPendiente[]
  /** Cuántas vienen marcadas, desde la más vieja (por defecto, la primera). */
  marcadas?: number
  /** Lo que falta en cuotas que no entran en este pago (al confirmar el débito de una sola). */
  otrasCuotas?: number
}

interface Props {
  open: boolean
  proveedor: string
  proveedorId: string | null
  items: ItemAPagar[]
  /** R6: «Pagar a un proveedor». Viene todo lo que se le debe y se elige cuánto pagar, no qué. */
  porProveedor?: boolean
  cuentas: CuentaPago[]
  formas: FormaPago[]
  formaInicial: string | null
  /** «Confirmar débito»: la cuenta del débito automático. */
  cuentaInicial?: string | null
  /** Todo lo que se le debe al proveedor, si se sabe: para decir cuánto le queda después del pago. */
  debe?: number
  hoy: string
  onCerrar: () => void
  onListo?: () => void
  /** Se cerró después de un corte: el pago pudo haber quedado registrado. Hay que traer los datos de nuevo. */
  onSinConfirmar: () => void
}

// Cuenta corriente no es un pago: el gasto queda pendiente. Los E-Cheq de terceros se pagan con «Cheque de terceros».
const FUERA = new Set(['cta_cte', 'echeq_terceros'])

/** Un cheque propio en el formulario (la clave es solo para React; `cuota`, la que paga, si salió de una). */
type ChequeEnForm = ChequeNuevo & { clave: number; cuota?: string }

/** El cuerpo se monta al abrir (Modal no dibuja nada cerrado): arranca limpio cada vez. */
export default function RegistrarPago(props: Props) {
  const toast = useToast()
  // 28-12: guardado el pago, la ventana queda abierta con lo que canceló.
  const [hecho, setHecho] = useState<PagoHecho | null>(null)
  // Mientras se guarda no se cierra: el pago quedaría hecho sin que nadie lo vea, y se podría pagar dos veces.
  const guardando = useRef(false)
  const corte = useRef(false)
  function cerrar() {
    if (guardando.current) return
    // Si después del corte se registró bien, la pantalla ya se actualizó sola.
    if (corte.current && !hecho) props.onSinConfirmar()
    corte.current = false
    setHecho(null)
    props.onCerrar()
  }
  // 23-12 (Ceci): si el banco no está, se agrega acá mismo sin perder lo cargado en el pago.
  const [alta, setAlta] = useState<{ tipos: TipoCuenta[]; alGuardar: (id: string) => void } | null>(null)
  const [unidades, setUnidades] = useState<UnidadCuenta[] | null>(null)

  // La recién agregada se puede elegir ya; cuando la página se actualiza, viene en `cuentas`.
  const [nuevas, setNuevas] = useState<CuentaPago[]>([])
  const cuentas = [...props.cuentas, ...nuevas.filter(n => !props.cuentas.some(c => c.id === n.id))]

  function agregarCuenta(tipos: TipoCuenta[], alGuardar: (id: string) => void) {
    setAlta({ tipos, alGuardar })
    // Vacías: la vez anterior no se pudieron traer. Se intenta de nuevo.
    if (unidades?.length) return
    unidadesParaCuenta().then(r => {
      // Sin las unidades la cuenta se puede crear igual («Sin unidad»); se avisa.
      setUnidades(r.ok ? r.data : [])
      if (!r.ok) toast.error(r.error)
    }).catch((e: unknown) => {
      unstable_rethrow(e)
      setUnidades([])
      toast.error(mensajeError(e, 'No pudimos traer las unidades. Podés guardar la cuenta sin unidad.'))
    })
  }

  return (
    <>
      <Modal open={props.open} onClose={cerrar} title={hecho ? 'Pago registrado' : `Pagar a ${props.proveedor}`} size="lg" pantallaCompletaMobile>
        {hecho ? <PagoRegistrado pago={hecho} hoy={props.hoy} onListo={cerrar} />
          : <Cuerpo {...props} onCerrar={cerrar} cuentas={cuentas} onAgregarCuenta={agregarCuenta} onHecho={setHecho} onGuardando={v => { guardando.current = v }} onCorte={() => { corte.current = true }} />}
      </Modal>
      <ModalCuenta open={props.open && !!alta} onClose={() => setAlta(null)} cuenta={null} unidades={unidades} hoy={props.hoy}
        tipos={alta?.tipos} onGuardada={c => {
          // Una inactiva no se puede usar para pagar.
          if (!c.activa) return
          setNuevas(ns => [...ns, { id: c.id, nombre: c.nombre, tipo: c.tipo, unidad: c.unidad, ultimoAjuste: null, diaCierre: c.diaCierre }])
          alta?.alGuardar(c.id)
        }} />
    </>
  )
}

function Cuerpo({ proveedor, proveedorId, items: gastos, porProveedor = false, cuentas, formas, formaInicial, cuentaInicial, debe, hoy, onCerrar, onListo, onAgregarCuenta, onHecho, onGuardando, onCorte }: Props & {
  onCorte: () => void
  onGuardando: (v: boolean) => void
  onHecho: (pago: PagoHecho) => void
  onAgregarCuenta: (tipos: TipoCuenta[], alGuardar: (id: string) => void) => void
}) {
  const toast = useToast()
  const acceso = useAcceso()
  const gestionaCuentas = !!acceso && (acceso.esAdmin || puede(acceso, 'tesoreria.gestionar'))
  const [pendiente, startTransition] = useTransition()
  // Cómo se describió cada gasto. Si no llega, se ve la cuenta y el comprobante. Va antes que las otras
  // consultas: las acciones salen de a una y esto es lo primero que se lee.
  const [descripciones, setDescripciones] = useState<Record<string, string>>({})
  const sinDescripcion = gastos.filter(i => !i.esNc && i.descripcion === undefined).map(i => i.gastoId).join()
  useEffect(() => {
    if (!sinDescripcion) return
    let vigente = true
    void descripcionesGastos(sinDescripcion.split(',')).then(r => { if (vigente && r.ok) setDescripciones(r.data) })
    return () => { vigente = false }
  }, [sinDescripcion])
  const [saldoFavor, setSaldoFavor] = useState(0)
  const [usarFavor, setUsarFavor] = useState(true)
  // R3: de cada gasto en cuotas se paga lo marcado; todo lo que sigue trabaja sobre ese saldo.
  const [marcadas, setMarcadas] = useState<Record<string, number>>(() =>
    Object.fromEntries(gastos.flatMap(i => (i.marcadas ? [[i.gastoId, i.marcadas]] : []))))
  const items = conCuotas(gastos, marcadas)
  const enCuotas = porProveedor ? [] : gastos.filter(i => !i.esNc && (i.cuotas?.length ?? 0) > 1)
  /** Lo que queda del gasto en las cuotas sin marcar. */
  const sinMarcar = (id: string) => {
    const g = gastos.find(i => i.gastoId === id)
    return (g?.cuotas ?? []).slice(g ? cuantasCuotas(g, marcadas) : 0).reduce((s, c) => s + c.saldo, g?.otrasCuotas ?? 0)
  }
  const identificar = (g: ItemAPagar) => identificarGasto({ esNc: g.esNc, cuenta: g.titulo, descripcion: g.descripcion ?? descripciones[g.gastoId] ?? null, comprobante: g.comprobante })
  const quedanCuotas = enCuotas.some(i => sinMarcar(i.gastoId) > 0)
  const total = totalAPagar(items)

  const opciones = formas.filter(f => !FUERA.has(f.tipo) && (f.tipo !== 'saldo_a_favor' || saldoFavor > 0))
  const inicial = opciones.find(f => f.nombre === formaInicial && f.tipo !== 'saldo_a_favor')
    ?? opciones.find(f => f.tipo === 'transferencia') ?? opciones[0]
  const [forma, setForma] = useState(inicial?.nombre ?? '')
  const tipoForma = formas.find(f => f.nombre === forma)?.tipo
  const esFavor = tipoForma === 'saldo_a_favor'
  // G6: con cheque propio o E-Cheq se cargan los cheques; con cheque de terceros se eligen de la cartera.
  const esPropio = tipoForma === 'cheque_propio' || tipoForma === 'echeq_propio'
  const esTerceros = tipoForma === 'cheque_terceros'
  const esTarjeta = tipoForma === 'tarjeta'
  const llevaCuenta = !esFavor && !esTerceros
  const tiposForma = tipoForma ? cuentaQuePide(tipoForma) : null
  const cuentasForma = tipoForma ? cuentasParaForma(tipoForma, cuentas) : []
  const [cuentaId, setCuentaId] = useState(cuentaInicial ?? '')
  const cuenta = cuentasForma.find(c => c.id === cuentaId) ?? (cuentasForma.length === 1 ? cuentasForma[0] : null)

  const [fecha, setFecha] = useState(hoy)
  // Pagando a un proveedor, el importe arranca vacío: es lo que hay que decidir. Sin tocar vale el total.
  const [importe, setImporte] = useState<number | null>(porProveedor ? null : total)
  const [importeTocado, setImporteTocado] = useState(porProveedor)
  const [manual, setManual] = useState<Record<string, number | null> | null>(null)
  const [nota, setNota] = useState('')
  const [archivo, setArchivo] = useState<File | null>(null)
  const [intento, setIntento] = useState(false)
  const [subiendo, setSubiendo] = useState(false)
  const [aviso, setAviso] = useState<string | null>(null)
  const input = useRef<HTMLInputElement>(null)
  const claves = useRef(1)
  // Mientras nadie toque fechas ni importes, los cheques salen de las cuotas; los números se guardan aparte, por cuota.
  const [numeros, setNumeros] = useState<Record<string, string>>({})
  const [chequesEditados, setChequesEditados] = useState<ChequeEnForm[] | null>(null)
  const [cartera, setCartera] = useState<ChequeFila[] | null>(null)
  const [elegidos, setElegidos] = useState<Set<string>>(new Set())
  const [cuotas, setCuotas] = useState(1)

  // Lo que el proveedor tiene a favor (pagos con sobrante).
  useEffect(() => {
    if (!proveedorId) return
    let vigente = true
    void saldoFavorProveedor(proveedorId).then(r => { if (vigente && r.ok) setSaldoFavor(r.data) })
    return () => { vigente = false }
  }, [proveedorId])

  // La cartera se trae la primera vez que se elige «Cheque de terceros».
  useEffect(() => {
    if (!esTerceros || cartera) return
    let vigente = true
    void chequesEnCartera().then(r => {
      if (!vigente) return
      if (r.ok) setCartera(r.data)
      else { toast.error(r.error); setCartera([]) }
    })
    return () => { vigente = false }
  }, [esTerceros, cartera, toast])

  const usar = esFavor ? Math.min(saldoFavor, total) : usarFavor ? Math.min(saldoFavor, total) : 0
  const aPagar = Math.max(Math.round((total - usar) * 100) / 100, 0)
  // Un gasto sin partir va como siempre: un cheque por el total y la fecha se elige. Pagándole a un proveedor, también.
  const porCuota = !porProveedor && gastos.some(i => !i.esNc && estaPartido(i))
  /** Lo que se quiere pagar: el importe escrito al pagar a un proveedor; si no, todo lo elegido. */
  const meta = porProveedor && importeTocado ? (importe ?? 0) : aPagar
  const notasCredito = items.filter(i => i.esNc).reduce((s, i) => s + i.saldo, 0)
  const chequesPropuestos = porCuota ? chequesPorCuota(cuotasAPagar(gastos, marcadas), aPagar, fecha)
    : meta > 0 ? [{ cuota: 'total', fechaCobro: '', importe: meta }] : []
  const chequesNuevos: ChequeEnForm[] = chequesEditados
    ?? chequesPropuestos.map((c, i) => ({ ...c, clave: -1 - i, numero: numeros[c.cuota] ?? '' }))
  const elegidosCartera = (cartera ?? []).filter(c => c.id && elegidos.has(c.id))
  const terceros = resumenTerceros(elegidosCartera.map(c => Number(c.importe ?? 0)), aPagar)
  // Sin tocar, el importe es lo que falta después del saldo a favor. Con cheques, la suma de los cheques.
  const importeEfectivo = esFavor ? 0
    : esPropio ? totalCheques(chequesNuevos)
    : esTerceros ? terceros.elegido
    : importeTocado ? (importe ?? 0) : aPagar

  const auto = (porProveedor ? repartirPorVencimiento : repartir)(items, importeEfectivo, usar)
  const aplicaciones = manual
    ? items.map(i => ({ gastoId: i.gastoId, monto: i.esNc ? -i.saldo : (manual[i.gastoId] ?? 0), queda: i.esNc ? 0 : i.saldo - (manual[i.gastoId] ?? 0) }))
    : auto.aplicaciones
  const sumaAplicada = Math.round(aplicaciones.reduce((s, a) => s + a.monto, 0) * 100) / 100
  const disponible = Math.round((importeEfectivo + usar) * 100) / 100
  /** Lo que no se aplica de los cheques de terceros queda a favor del proveedor, también si se repartió a mano. */
  const sobraDeCheques = esTerceros ? Math.max(Math.round((disponible - sumaAplicada) * 100) / 100, 0) : 0

  /** Con lo que tiene a favor alcanza: no sale plata, así que solo se registra con «Saldo a favor». */
  const favorCubreTodo = !esFavor && !esTerceros && usar > 0 && aPagar === 0
  const errorCheques = esPropio ? (porProveedor && !(meta > 0) ? 'Poné cuánto le pagás.' : validarChequesPropios(chequesNuevos, fecha))
    : esTerceros && elegidosCartera.length === 0 ? 'Elegí los cheques de la cartera con los que pagás.'
    : null

  function editarCheques(fn: (cs: ChequeEnForm[]) => ChequeEnForm[]) {
    const nuevos = fn(chequesNuevos)
    setChequesEditados(nuevos)
    setManual(null)
    // Lo que se paga es la suma de los cheques: el importe de arriba la sigue.
    if (porProveedor) { setImporte(totalCheques(nuevos)); setImporteTocado(true) }
  }
  function cambiarImporte(v: number | null) {
    setImporte(v)
    setImporteTocado(true)
    rearmarCheques()
  }
  function pagarTodo() {
    setImporteTocado(false)
    rearmarCheques()
  }
  function ponerNumero(clave: number, numero: string) {
    if (chequesEditados) { setChequesEditados(chequesEditados.map(c => (c.clave === clave ? { ...c, numero } : c))); return }
    const cuota = chequesNuevos.find(c => c.clave === clave)?.cuota
    if (cuota) setNumeros(n => ({ ...n, [cuota]: numero }))
  }
  /** Vuelve a armar los cheques desde las cuotas, sin perder los números ya escritos. */
  function rearmarCheques() {
    if (chequesEditados) setNumeros(n => ({ ...n, ...Object.fromEntries(chequesEditados.flatMap(c => (c.cuota ? [[c.cuota, c.numero]] : []))) }))
    setChequesEditados(null)
    setManual(null)
  }
  function marcarCuotas(gastoId: string, n: number) {
    setMarcadas(m => ({ ...m, [gastoId]: n }))
    setImporteTocado(false)
    rearmarCheques()
  }

  const topeTexto = quedanCuotas
    ? `lo marcado (${formatearMonedaExacta(aPagar)}). Marcá otra cuota o bajá el importe.`
    : `lo que falta pagar (${formatearMonedaExacta(aPagar)}).`
  const error =
    !forma ? 'Elegí la forma de pago.'
    : favorCubreTodo ? 'Lo que tiene a favor alcanza para pagar todo: elegí la forma «Saldo a favor», o destildá «Usar…» para pagar con plata.'
    : llevaCuenta && !cuenta ? (esPropio ? 'Elegí de qué banco son los cheques.' : 'Elegí de qué cuenta sale la plata.')
    : !fecha ? 'Elegí la fecha del pago.'
    : errorCheques
    ?? (!esFavor && !(importeEfectivo > 0) ? (porProveedor ? 'Poné cuánto le pagás.' : 'El importe tiene que ser mayor que cero.')
    : !manual && !esTerceros && auto.sobra > 0.004
      ? (esPropio ? `Los cheques suman más que ${topeTexto}` : `El importe supera ${topeTexto}`)
    : manual && aplicaciones.some(a => !items.find(i => i.gastoId === a.gastoId)?.esNc && (a.monto < 0 || a.queda < -0.004))
      ? 'A cada gasto se le aplica de cero hasta lo que le falta.'
    : manual && esTerceros && sumaAplicada > disponible + 0.004
      ? `Lo que aplicás (${formatearMonedaExacta(sumaAplicada)}) supera los cheques${usar ? ' más el saldo a favor' : ''} (${formatearMonedaExacta(disponible)}).`
    : manual && !esTerceros && Math.abs(sumaAplicada - disponible) > 0.004
      ? `Lo que aplicás (${formatearMonedaExacta(sumaAplicada)}) no coincide con lo que pagás${usar ? ' más el saldo a favor' : ''} (${formatearMonedaExacta(disponible)}).`
    : !aplicaciones.some(a => a.monto > 0) ? 'Elegí al menos un gasto para pagar.'
    : null)

  // Qué se cancela, gasto por gasto; las notas de crédito, al final.
  const renglones: RenglonCancela[] = aplicaciones.map(a => {
    const g = gastos.find(i => i.gastoId === a.gastoId)!
    return { ...queCancela(g, a.monto), ...identificar(g), fecha: g.fecha, local: g.local, vence: items.find(i => i.gastoId === a.gastoId)!.vence }
  }).sort((a, b) => Number(a.estado === 'nc') - Number(b.estado === 'nc'))
  const leQueda = debe == null ? null : Math.max(Math.round((debe - sumaAplicada) * 100) / 100, 0)
  // Pagando a un proveedor se ve lo que se cancela; lo demás se resume (puede tener decenas de facturas).
  const sinImporte = !esFavor && !(importeEfectivo > 0) && !manual && (porProveedor || !usar)
  const aLaVista = porProveedor && !manual ? renglones.filter(x => x.monto !== 0) : renglones
  const intactos = porProveedor && !manual ? renglones.filter(x => x.monto === 0) : []

  // El cheque propio mueve la cuenta recién al debitarse: el aviso de ajuste no aplica.
  const ajusteDespues = llevaCuenta && !esPropio && cuenta?.ultimoAjuste && fecha && fecha <= cuenta.ultimoAjuste ? cuenta.ultimoAjuste : null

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
    setAviso(null)
    onGuardando(true)
    let comprobanteUrl: string | null = null
    if (archivo) {
      setSubiendo(true)
      try {
        comprobanteUrl = (await subirArchivoGasto((aplicaciones.find(a => a.monto > 0) ?? items[0]).gastoId, archivo, 'pago')).ruta
      } catch (e) {
        toast.error(mensajeError(e, 'No se pudo subir el comprobante. Probá de nuevo o registrá el pago sin él.'))
        setSubiendo(false)
        onGuardando(false)
        return
      }
      setSubiendo(false)
    }
    startTransition(async () => {
      const r = await registrarPago({
        fecha,
        forma,
        cuentaId: llevaCuenta ? cuenta!.id : null,
        importe: esFavor ? usar : importeEfectivo,
        usarAFavor: esFavor ? 0 : usar,
        comprobanteUrl,
        nota: nota.trim() || null,
        // Lo que se ve es lo que se guarda: los montos van explícitos (la base valida igual).
        aplicaciones: aplicaciones.filter(a => a.monto !== 0).map(a => ({ gastoId: a.gastoId, monto: a.monto })),
        ...(esPropio ? { cheques: chequesNuevos.map(c => ({ numero: c.numero.trim(), fechaCobro: c.fechaCobro, importe: c.importe ?? 0 })) } : {}),
        ...(esTerceros ? { chequeIds: elegidosCartera.map(c => c.id!) } : {}),
        ...(esTarjeta ? { cuotas } : {}),
      }).catch((e: unknown) => {
        unstable_rethrow(e)
        onCorte()
        setAviso(`${sinConfirmar(e, 'el pago quedó registrado')} Antes de repetirlo, cerrá esta ventana y fijate si ya figura.`)
        return null
      }).finally(() => onGuardando(false))
      if (!r) return
      if (!r.ok) { toast.error(r.error); return }
      onListo?.()
      onHecho({
        importe: esFavor ? usar : importeEfectivo,
        como: [esTarjeta ? `${forma} en ${cuotas === 1 ? '1 pago' : `${cuotas} cuotas`}` : forma, formatearFecha(fecha), llevaCuenta && cuenta ? `desde ${cuenta.nombre}` : null].filter(Boolean).join(' · '),
        favorUsado: esFavor ? 0 : usar,
        quedaAFavor: sobraDeCheques,
        renglones: renglones.filter(x => x.monto !== 0),
        proveedor,
        debe: leQueda,
      })
    })
  }

  const ocupado = pendiente || subiendo
  // Va pegado a donde se decide cuánto se paga: arriba, o debajo de los cheques si se pagan con la cartera.
  const queCancelas = (
    <section aria-label="Qué cancelás con este pago" className="space-y-2">
      <p className="text-xs font-semibold uppercase tracking-wider text-accent-fg">Qué cancelás con este pago</p>
      {sinImporte ? (
        <p className="rounded-xl border border-border px-4 py-3 text-sm text-muted">
          {esTerceros ? 'Elegí los cheques' : porProveedor ? 'Poné cuánto le pagás' : 'Poné el importe'} y acá ves qué se cancela.
        </p>
      ) : (
        <>
          <ListaCancela renglones={aLaVista} hoy={hoy} entera={!!manual} campo={manual ? x => (
            <div className="w-36">
              <CampoImporte value={manual[x.gastoId] ?? null} onChange={v => setManual(m => ({ ...(m ?? {}), [x.gastoId]: v }))}
                ariaLabel={`Cuánto se aplica a ${x.nombre}`} className={`${controlClass} min-h-11 text-right tabular-nums`} />
            </div>
          ) : undefined} />
          {intactos.length > 0 && (
            <p className="text-xs text-muted">
              {intactos.length === 1 ? 'Queda 1 gasto más sin tocar' : `Quedan ${intactos.length} gastos más sin tocar`}, por {formatearMonedaExacta(intactos.reduce((s, x) => s + x.falta, 0))}.
            </p>
          )}
          {manual && sobraDeCheques > 0 && (
            <p className="text-xs font-medium text-success">De los cheques sobran {formatearMonedaExacta(sobraDeCheques)}: quedan a favor del proveedor.</p>
          )}
          {leQueda != null && (
            <p className="text-xs text-muted">
              {leQueda > 0.004 ? `Después de este pago le quedás debiendo ${formatearMonedaExacta(leQueda)}.` : 'Con este pago no le quedás debiendo nada.'}
            </p>
          )}
          {items.filter(i => !i.esNc).length > 1 && (
            <div className="flex flex-wrap items-center justify-between gap-x-3">
              <button type="button" className="presionable min-h-11 text-xs font-semibold underline underline-offset-4"
                onClick={() => setManual(manual ? null : Object.fromEntries(auto.aplicaciones.map(a => [a.gastoId, a.monto])))}>
                {manual ? 'Repartir solo' : 'Elegir cuánto a cada uno'}
              </button>
              {!manual && <p className="text-xs text-muted">Se reparte de lo que vence antes a lo que vence después.</p>}
            </div>
          )}
        </>
      )}
    </section>
  )

  return (
    <div className="space-y-5">
      {items.some(i => i.compraInterna) && (
        <p role="note" className="flex gap-2 rounded-xl border border-warning bg-warning-bg px-4 py-3 text-sm font-medium text-warning">
          <IconAlertTriangle size={16} className="mt-0.5 shrink-0" aria-hidden />
          <span>
            Es una compra a la fábrica: se paga con la liquidación semanal (Tesorería › Liquidación semanal). Pagala acá solo si no va a
            entrar en una liquidación. Si la semana del local ya se liquidó o se va a liquidar, esta plata se cuenta dos veces.
          </span>
        </p>
      )}
      {enCuotas.length > 0 && (
        <section aria-label="Qué cuotas pagás" className="space-y-2">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <p className="text-xs font-semibold uppercase tracking-wider text-accent-fg">Qué cuotas pagás</p>
            <button type="button" className="presionable min-h-11 text-xs font-semibold underline underline-offset-4"
              onClick={() => { for (const g of enCuotas) marcarCuotas(g.gastoId, quedanCuotas ? g.cuotas!.length : 1) }}>
              {quedanCuotas ? 'Todas' : enCuotas.length > 1 ? 'Solo la primera de cada una' : 'Solo la primera'}
            </button>
          </div>
          {enCuotas.map(g => {
            const n = cuantasCuotas(g, marcadas)
            return (
              <div key={g.gastoId} className="space-y-1">
                {gastos.length > 1 && <p className="text-sm font-medium text-text">{Object.values(identificar(g)).join(' · ')}</p>}
                <ul className="divide-y divide-border overflow-hidden rounded-xl border border-border bg-surface">
                  {g.cuotas!.map((c, i) => (
                    <li key={c.nro}>
                      <label className={`flex min-h-11 items-center gap-3 px-3 py-2 ${i === 0 ? '' : 'cursor-pointer hover:bg-surface2'}`}>
                        <input type="checkbox" className="size-5 shrink-0 accent-accent" checked={i < n} disabled={i === 0}
                          onChange={e => marcarCuotas(g.gastoId, e.target.checked ? i + 1 : i)} />
                        <span className="min-w-0 flex-1 text-sm text-text">
                          Cuota {c.nro} <span className="text-muted">· {c.vence < hoy ? 'venció' : 'vence'} el {formatearFecha(c.vence)}</span>
                        </span>
                        <span className="shrink-0 text-sm font-semibold tabular-nums text-text">{formatearMonedaExacta(c.saldo)}</span>
                      </label>
                    </li>
                  ))}
                </ul>
              </div>
            )
          })}
          <p className="text-xs text-muted">Se pagan de la más vieja a la más nueva: al marcar una, se marcan las anteriores.</p>
        </section>
      )}
      {porProveedor && (
        <section aria-label="Cuánto le pagás" className="space-y-3 rounded-xl bg-surface2 px-4 py-3">
          <p className="text-sm text-muted">
            Le debés <span className="font-semibold tabular-nums text-text">{formatearMonedaExacta(total)}</span> en {gastos.filter(i => !i.esNc).length === 1 ? '1 gasto' : `${gastos.filter(i => !i.esNc).length} gastos`}
            {notasCredito > 0 && <>, ya descontados {formatearMonedaExacta(notasCredito)} de notas de crédito</>}.
          </p>
          {!esFavor && !esTerceros && (
            <div className="flex flex-wrap items-end gap-2">
              <div className="min-w-0 flex-1 basis-44">
              <Field label="Cuánto le pagás" obligatorio>
                <CampoImporte
                  value={importeTocado ? importe : aPagar}
                  onChange={cambiarImporte}
                  ariaLabel="Cuánto le pagás"
                  className={`${controlClass} min-h-11 text-right text-base font-semibold tabular-nums ${intento && !(meta > 0) ? 'border-brand-red' : ''}`}
                />
              </Field>
              </div>
              <button type="button" onClick={pagarTodo} disabled={!importeTocado} className={botonSecundario}>Todo</button>
            </div>
          )}
          {esTerceros && <p className="text-sm text-muted">Lo que pagás es la suma de los cheques que elijas de la cartera.</p>}
        </section>
      )}

      {!esTerceros && queCancelas}

      <Field label="Forma de pago" obligatorio>
        <ChipGroup
          opciones={opciones.map(f => ({ value: f.nombre, label: f.nombre }))}
          value={forma}
          onChange={f => {
            setForma(f); setCuentaId(''); setManual(null)
          }}
        />
      </Field>

      <div className="grid gap-4 sm:grid-cols-2">
        {llevaCuenta && (
          <Field label={esPropio ? 'Banco de los cheques' : 'Desde la cuenta'} obligatorio>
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
            {gestionaCuentas && tiposForma && (
              <button type="button" onClick={() => onAgregarCuenta(tiposForma, setCuentaId)}
                className="presionable inline-flex min-h-11 items-center gap-1.5 rounded-lg px-1 text-sm font-semibold text-text underline decoration-accent decoration-2 underline-offset-4">
                <IconPlus size={15} aria-hidden /> Agregar cuenta
              </button>
            )}
          </Field>
        )}
        <Field label="Fecha del pago" obligatorio>
          <DatePicker ariaLabel="Fecha del pago" value={fecha} max={hoy} onChange={setFecha} className={`${controlClass} min-h-11`} />
        </Field>
        <AvisoMesCerrado fecha={fecha} className="sm:col-span-2" />
        {llevaCuenta && !esPropio && !porProveedor && (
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
          <input type="checkbox" checked={usarFavor} onChange={e => { setUsarFavor(e.target.checked); setManual(null) }} className="h-5 w-5 accent-accent" />
          Usar {formatearMonedaExacta(Math.min(saldoFavor, total))} que el proveedor tiene a favor
        </label>
      )}
      {favorCubreTodo && (
        <p className="text-sm text-muted">
          Alcanza para pagar todo, sin sacar plata de ninguna cuenta. Elegí la forma <span className="font-semibold text-text">Saldo a favor</span>, o destildalo para pagar con plata.
        </p>
      )}
      {esFavor && (
        <p className="rounded-xl border border-success bg-green-bg px-4 py-3 text-sm font-medium text-success">
          Se paga con {formatearMonedaExacta(usar)} que el proveedor tiene a favor. No sale plata de ninguna cuenta.
        </p>
      )}

      {esTarjeta && (
        <section aria-label="Cuotas de la tarjeta" className="space-y-2">
          <div className="grid gap-4 sm:grid-cols-2">
            <Field label="Cuotas" obligatorio>
              <select aria-label="Cuotas" value={cuotas} onChange={e => setCuotas(Number(e.target.value))} className={`${controlClass} min-h-11`}>
                {Array.from({ length: 24 }, (_, i) => i + 1).map(n => <option key={n} value={n}>{n === 1 ? '1 pago' : `${n} cuotas`}</option>)}
              </select>
            </Field>
          </div>
          {(() => {
            const cs = cuotasDeCompra(importeEfectivo, cuotas, fecha, cuenta?.diaCierre ?? null)
            if (cs.length === 0) return null
            const iguales = cs.every(c => c.importe === cs[0].importe)
            return (
              <p className="text-sm text-muted">
                {cs.length === 1 ? `Un pago de ${formatearMonedaExacta(cs[0].importe)} en el resumen de ${nombreMesCorto(cs[0].mes)}.`
                  : `${cs.length} cuotas ${iguales ? `de ${formatearMonedaExacta(cs[0].importe)}` : `de ${formatearMonedaExacta(cs[0].importe)} (la última de ${formatearMonedaExacta(cs[cs.length - 1].importe)})`}, de ${nombreMesCorto(cs[0].mes)} a ${nombreMesCorto(cs[cs.length - 1].mes)}.`}
                {' '}El gasto queda pagado y entero en su mes; la tarjeta debe la compra y la va pagando con cada resumen.
              </p>
            )
          })()}
        </section>
      )}

      {esPropio && (
        <section aria-label="Cheques que entregás" className="space-y-2">
          <p className="text-xs font-semibold uppercase tracking-wider text-accent-fg">Cheques que entregás</p>
          {porCuota && !chequesEditados && chequesNuevos.length > 0 && (
            <p className="text-sm text-muted">
              {chequesNuevos.length === 1 ? 'Un cheque con la fecha y el importe de la cuota: falta el número.'
                : `Un cheque por cuota, con su fecha y su importe: falta el número de cada uno.`}
            </p>
          )}
          <ul className="space-y-2">
            {chequesNuevos.map((c, i) => (
              <li key={c.clave} className="relative grid gap-3 rounded-xl border border-border p-3 sm:grid-cols-[1fr_1fr_1fr_auto] sm:items-end">
                <Field label={`N° del ${tipoTexto(tipoForma === 'echeq_propio' ? 'echeq_propio' : 'propio')}`} obligatorio>
                  <input value={c.numero} maxLength={40} inputMode="numeric" aria-label={`Número del cheque ${i + 1}`}
                    onChange={e => ponerNumero(c.clave, e.target.value)}
                    className={`${controlClass} min-h-11 ${intento && !c.numero.trim() ? 'border-brand-red' : ''}`} />
                </Field>
                <Field label="Se cobra el" obligatorio>
                  <DatePicker value={c.fechaCobro} min={fecha || undefined} ariaLabel={`Fecha de cobro del cheque ${i + 1}`}
                    onChange={v => editarCheques(cs => cs.map(x => x.clave === c.clave ? { ...x, fechaCobro: v } : x))}
                    className={`${controlClass} min-h-11 ${intento && !c.fechaCobro ? 'border-brand-red' : ''}`} />
                </Field>
                <Field label="Importe" obligatorio>
                  <CampoImporte value={c.importe} ariaLabel={`Importe del cheque ${i + 1}`}
                    onChange={v => editarCheques(cs => cs.map(x => x.clave === c.clave ? { ...x, importe: v } : x))}
                    className={`${controlClass} min-h-11 text-right font-semibold tabular-nums`} />
                </Field>
                {chequesNuevos.length > 1 && (
                  <button type="button" onClick={() => editarCheques(cs => cs.filter(x => x.clave !== c.clave))}
                    aria-label={`Quitar el cheque ${i + 1}`}
                    className="presionable absolute right-1 top-1 flex size-11 items-center justify-center rounded-xl text-muted hover:bg-surface2 hover:text-brand-red sm:static">
                    <IconX size={16} aria-hidden />
                  </button>
                )}
              </li>
            ))}
          </ul>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <button type="button"
              onClick={() => editarCheques(cs => [...cs, { clave: claves.current++, numero: '', fechaCobro: '', importe: porProveedor ? null : Math.max(Math.round((aPagar - totalCheques(cs)) * 100) / 100, 0) || null }])}
              className="presionable min-h-11 inline-flex items-center gap-1.5 text-sm font-semibold underline underline-offset-4">
              <IconPlus size={15} aria-hidden /> Agregar otro cheque
            </button>
            {chequesEditados && porCuota && (
              <button type="button" onClick={rearmarCheques} className="presionable min-h-11 text-sm font-semibold underline underline-offset-4">
                Volver a un cheque por cuota
              </button>
            )}
            <p className="text-sm text-muted">
              En cheques: <span className="font-semibold tabular-nums text-text">{formatearMonedaExacta(importeEfectivo)}</span>
              {!porProveedor && importeEfectivo < aPagar - 0.004 && <span className="text-warning"> · faltan {formatearMonedaExacta(aPagar - importeEfectivo)}: quedan pendientes</span>}
            </p>
          </div>
          <p className="text-xs text-muted">
            El gasto queda pagado al entregar los cheques. {cuenta?.nombre ?? 'El banco'} los descuenta recién cuando los marques «Se debitó» en Tesorería › Cheques.
          </p>
        </section>
      )}

      {esTerceros && (
        <section aria-label="Cheques de la cartera" className="space-y-2">
          <p className="text-xs font-semibold uppercase tracking-wider text-accent-fg">Cheques de la cartera</p>
          {cartera == null ? (
            <p className="flex min-h-11 items-center text-sm text-muted"><Puntos /></p>
          ) : cartera.length === 0 ? (
            <p className="rounded-xl border border-border px-4 py-3 text-sm text-muted">
              No hay cheques en la cartera. Se cargan en Tesorería › Cheques.
            </p>
          ) : (
            <ul className="divide-y divide-border overflow-hidden rounded-xl border border-border bg-surface">
              {cartera.map(c => (
                <li key={c.id}>
                  <label className="flex min-h-11 cursor-pointer items-center gap-3 px-3 py-2 hover:bg-surface2">
                    <input type="checkbox" className="size-5 shrink-0 accent-accent" checked={elegidos.has(c.id!)}
                      onChange={e => {
                        setManual(null)
                        setElegidos(s => { const n = new Set(s); if (e.target.checked) n.add(c.id!); else n.delete(c.id!); return n })
                      }} />
                    <span className="min-w-0 flex-1">
                      <span className="block text-sm font-medium text-text">{tipoTexto(c.tipo)} N° {c.numero}{c.banco ? ` · ${c.banco}` : ''}</span>
                      <span className="block text-xs text-muted">
                        {c.librador ? `De ${c.librador} · ` : ''}se cobra el {c.fecha_cobro ? formatearFecha(c.fecha_cobro) : '—'}
                      </span>
                    </span>
                    <span className="shrink-0 text-sm font-semibold tabular-nums text-text">{formatearMonedaExacta(Number(c.importe ?? 0))}</span>
                  </label>
                </li>
              ))}
            </ul>
          )}
          <div className="grid grid-cols-2 gap-2 rounded-xl bg-surface2 px-4 py-3 text-sm sm:grid-cols-3">
            <p><span className="block text-xs text-muted">Elegidos</span><span className="font-semibold tabular-nums text-text">{formatearMonedaExacta(terceros.elegido)}</span></p>
            <p><span className="block text-xs text-muted">{manual ? 'Repartís' : 'A pagar'}</span><span className="font-semibold tabular-nums text-text">{formatearMonedaExacta(manual ? sumaAplicada : aPagar)}</span></p>
            <p className="col-span-2 sm:col-span-1">
              {/* Repartido a mano, cuenta lo que se eligió y no lo que faltaría pagar en total. */}
              {manual
                ? sobraDeCheques > 0
                  ? <><span className="block text-xs text-muted">Queda a favor del proveedor</span><span className="font-semibold tabular-nums text-success">{formatearMonedaExacta(sobraDeCheques)}</span></>
                  : sumaAplicada > disponible + 0.004
                    ? <><span className="block text-xs text-muted">Repartís de más</span><span className="font-semibold tabular-nums text-warning">{formatearMonedaExacta(sumaAplicada - disponible)}</span></>
                    : <><span className="block text-xs text-muted">Diferencia</span><span className="font-semibold text-success">Justo</span></>
              : terceros.aFavor > 0
                ? <><span className="block text-xs text-muted">Queda a favor del proveedor</span><span className="font-semibold tabular-nums text-success">{formatearMonedaExacta(terceros.aFavor)}</span></>
                : terceros.falta > 0
                  ? <><span className="block text-xs text-muted">{terceros.elegido > 0 ? 'Falta (queda pendiente)' : 'Falta elegir'}</span><span className="font-semibold tabular-nums text-warning">{formatearMonedaExacta(terceros.falta)}</span></>
                  : <><span className="block text-xs text-muted">Diferencia</span><span className="font-semibold text-success">Justo</span></>}
            </p>
          </div>
          {terceros.aFavor > 0 && quedanCuotas && (
            <p className="text-sm text-warning">Quedan cuotas sin marcar: marcá la siguiente y lo que sobra se usa ahí en vez de quedar a favor.</p>
          )}
        </section>
      )}

      {esTerceros && queCancelas}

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

      <div className="sticky -bottom-4 -mx-4 -mb-4 grid grid-cols-2 gap-2 border-t border-border bg-surface px-4 pt-3 pb-[max(0.75rem,env(safe-area-inset-bottom))] sm:static sm:flex-wrap sm:mx-0 sm:mb-0 sm:flex sm:justify-end sm:bg-transparent sm:px-0 sm:pb-0">
        {/* Va pegado a los botones: en el celular el pie queda fijo y el aviso se ve sin bajar. */}
        {aviso && <p role="alert" className="col-span-2 rounded-xl border border-warning bg-warning-bg px-4 py-3 text-sm font-medium text-warning sm:basis-full">{aviso}</p>}
        <button type="button" onClick={onCerrar} disabled={ocupado} className={botonSecundario}>{aviso ? 'Cerrar y revisar' : 'Cancelar'}</button>
        <button type="button" onClick={confirmar} disabled={ocupado}
          className="presionable min-h-11 inline-flex items-center justify-center gap-2 rounded-xl bg-accent px-5 text-sm font-semibold text-black hover:opacity-90 disabled:opacity-50">
          {ocupado ? <Puntos /> : <IconCircleCheck size={16} aria-hidden />}
          {subiendo ? 'Subiendo el comprobante…' : 'Registrar pago'}
        </button>
      </div>
    </div>
  )
}
