'use client'

import { startTransition, useEffect, useMemo, useState, useTransition } from 'react'
import { IconArrowsMove, IconPower, IconTrash } from '@tabler/icons-react'
import Modal from '@/components/ui/Modal'
import { Field } from '@/components/ui/Field'
import { Puntos } from '@/components/ui/Cargando'
import { useConfirmar, useToast } from '@/components/ui/ProveedorUI'
import CampoCuenta from '../gastos/CampoCuenta'
import { conAyudas, rutaDe, type CuentaPlan } from '@/lib/gastos/plan'
import { textoCargado, textoSigue, vistoDe, type CambioPlan, type LineaResumen, type UsoCuenta } from '@/lib/gastos/planEditar'
import type { Resultado } from '@/lib/acciones'
import { apagarCuenta, borrarCuenta, detalleCuenta, encenderCuenta, guardarCuenta, moverCuenta, type DatosCuenta } from './acciones'
import { Aviso, CampoGrupo, CamposLinea, CamposTexto, botonPrimario, botonSecundario } from './campos'
import HistorialPlan from './HistorialPlan'

const QUE: Record<number, string> = { 2: 'rubro', 3: 'categoría', 4: 'cuenta' }

/** Cambiar una cuenta, una categoría o un rubro. Apagar y mover se resuelven acá mismo, en un segundo paso. */
export default function EditarCuenta({ cuenta, plan, lineas, nombreDe, onCerrar }: {
  cuenta: CuentaPlan
  plan: CuentaPlan[]
  lineas: LineaResumen[]
  nombreDe: (codigo: string) => string
  onCerrar: () => void
}) {
  const toast = useToast()
  const confirmar = useConfirmar()
  const [pendiente, iniciar] = useTransition()
  const [paso, setPaso] = useState<'editar' | 'apagar' | 'mover'>('editar')
  const [detalle, setDetalle] = useState<{ uso: UsoCuenta; cambios: CambioPlan[] } | null>(null)
  const [errorDetalle, setErrorDetalle] = useState('')
  const [nombre, setNombre] = useState(cuenta.nombre)
  const [incluye, setIncluye] = useState(cuenta.incluye ?? '')
  const [locales, setLocales] = useState(cuenta.tableroLocales ?? '')
  const [fabrica, setFabrica] = useState(cuenta.tableroFabrica ?? '')
  const [pasaA, setPasaA] = useState('')
  const [padre, setPadre] = useState('')

  useEffect(() => {
    let vigente = true
    detalleCuenta(cuenta.codigo).then(r => {
      if (!vigente) return
      if (r.ok) setDetalle(r.data)
      else setErrorDetalle(r.error)
    })
    return () => { vigente = false }
  }, [cuenta.codigo])

  const destinos = useMemo(
    () => conAyudas(plan).filter(c => c.imputable && c.activa && c.codigo !== cuenta.codigo && (c.usoGastos === 'gasto' || c.usoGastos === 'otro_pago')),
    [plan, cuenta.codigo],
  )

  const visto = vistoDe(cuenta)
  const que = QUE[cuenta.nivel] ?? 'cuenta'
  const uso = detalle?.uso
  const fija = cuenta.delSistema || uso?.fija === true
  const cargado = uso ? textoCargado(uso) : ''
  const sigue = uso ? textoSigue(uso) : ''
  const laUsan = uso && uso.reglas + uso.repite + uso.proveedores === 1 ? 'La usa' : 'La usan'
  const conHijos = plan.some(c => c.padre === cuenta.codigo)
  const sinUso = uso != null && !fija && !cargado && !sigue && !conHijos
  const cambioLinea = cuenta.imputable && (locales !== (cuenta.tableroLocales ?? '') || fabrica !== (cuenta.tableroFabrica ?? ''))
  const hayCambios = nombre.trim() !== cuenta.nombre || incluye.trim() !== (cuenta.incluye ?? '') || cambioLinea

  function correr(accion: () => Promise<Resultado<unknown>>, listo: string) {
    iniciar(async () => {
      const r = await accion()
      if (!r.ok) { toast.error(r.error); return }
      // En la misma transición que la lista: se cierra cuando el cambio ya se ve.
      startTransition(() => { toast.success(listo); onCerrar() })
    })
  }

  function guardar() {
    if (!nombre.trim()) { toast.error('Escribí el nombre.'); return }
    const datos: DatosCuenta = {}
    if (nombre.trim() !== cuenta.nombre) datos.nombre = nombre
    if (incluye.trim() !== (cuenta.incluye ?? '')) datos.incluye = incluye
    if (cambioLinea) { datos.tablero_locales = locales; datos.tablero_fabrica = fabrica }
    correr(() => guardarCuenta(cuenta.codigo, datos, visto), 'Cambios guardados')
  }

  function borrar() {
    confirmar({
      titulo: `Borrar «${cuenta.nombre}»`,
      mensaje: 'Nunca se usó, así que no cambia ningún gasto. Se puede deshacer desde el historial.',
      textoConfirmar: 'Borrar',
      peligroso: true,
      onConfirmar: () => correr(() => borrarCuenta(cuenta.codigo, visto), `Listo: se borró «${cuenta.nombre}»`),
    })
  }

  const titulo = paso === 'apagar' ? 'Apagar cuenta' : paso === 'mover' ? 'Mover cuenta' : `Editar ${que}`
  return (
    <Modal open onClose={onCerrar} title={titulo} size="lg">
      <div className="space-y-4">
        <p className="text-sm text-muted">
          <span className="font-mono tabular-nums">{cuenta.codigo}</span>{' '}
          {[...rutaDe(plan, cuenta.codigo), ...(paso === 'editar' ? [] : [cuenta.nombre])].join(' › ')}
        </p>

        {paso === 'editar' && (
          <>
            {!cuenta.activa && <Aviso>Está apagada: no se ofrece al cargar. Lo que ya la usa sigue igual.</Aviso>}
            {fija && <Aviso>La usa el sistema por su cuenta: se le cambia el nombre y la descripción, nada más.</Aviso>}
            <CamposTexto nombre={nombre} incluye={incluye} onNombre={setNombre} onIncluye={setIncluye} disabled={pendiente} />
            {cuenta.imputable && !fija && (
              <CamposLinea lineas={lineas} locales={locales} fabrica={fabrica} onLocales={setLocales} onFabrica={setFabrica} disabled={pendiente} />
            )}
            {cambioLinea && <Aviso>Al cambiar la línea, el Resumen por local cambia en todos los meses, también en los cerrados.</Aviso>}
            <div className="flex flex-wrap justify-end gap-2">
              <button type="button" onClick={onCerrar} className={botonSecundario}>Cancelar</button>
              <button type="button" onClick={guardar} disabled={pendiente || !hayCambios} className={botonPrimario}>{pendiente ? 'Guardando…' : 'Guardar'}</button>
            </div>

            <div className="space-y-3 border-t border-border pt-4">
              {errorDetalle ? <p role="alert" className="text-sm text-brand-red">{errorDetalle}</p>
                : !uso ? <p className="flex items-center gap-2 text-sm text-muted">Buscando dónde se usa <Puntos /></p>
                : (
                  <>
                    {cuenta.imputable && (
                      <p className="text-sm text-muted">
                        {!cargado && !sigue ? (fija ? 'Todavía no tiene nada cargado.' : 'Todavía no se usó: se puede mover o borrar.')
                          : <>{cargado && <>Tiene {cargado}. </>}{sigue && <>{laUsan} {sigue}. </>}{!fija && 'Como ya se usó, no se mueve ni se borra.'}</>}
                      </p>
                    )}
                    {!cuenta.imputable && !fija && conHijos && cuenta.nivel === 3 && <p className="text-sm text-muted">Tiene cuentas adentro: para borrarla, primero movelas o borralas.</p>}
                    <div className="flex flex-wrap gap-2">
                      {cuenta.imputable && !fija && (cuenta.activa
                        ? <button type="button" disabled={pendiente} onClick={() => setPaso('apagar')} className={botonSecundario}><IconPower size={16} aria-hidden /> Apagar</button>
                        : <button type="button" disabled={pendiente} className={botonSecundario}
                            onClick={() => correr(() => encenderCuenta(cuenta.codigo, visto), `Listo: «${cuenta.nombre}» se vuelve a ofrecer`)}><IconPower size={16} aria-hidden /> Encender</button>)}
                      {cuenta.imputable && sinUso && <button type="button" disabled={pendiente} onClick={() => setPaso('mover')} className={botonSecundario}><IconArrowsMove size={16} aria-hidden /> Mover</button>}
                      {cuenta.nivel > 2 && sinUso && <button type="button" disabled={pendiente} onClick={borrar} className={`${botonSecundario} text-brand-red`}><IconTrash size={16} aria-hidden /> Borrar</button>}
                    </div>
                  </>
                )}
            </div>

            {detalle && detalle.cambios.length > 0 && (
              <section className="space-y-2 border-t border-border pt-4" aria-labelledby="historial-cuenta">
                <h3 id="historial-cuenta" className="text-sm font-semibold text-text">Historial</h3>
                <div className="-mx-4"><HistorialPlan cambios={detalle.cambios} nombreDe={nombreDe} onDeshecho={onCerrar} /></div>
              </section>
            )}
          </>
        )}

        {paso === 'apagar' && uso && (
          <>
            <p className="text-sm text-text">
              «{cuenta.nombre}» no se va a ofrecer más.{' '}
              {cargado ? `Lo que ya está cargado (${cargado}) queda igual y sigue sumando.` : 'No tiene nada cargado.'}
            </p>
            {sigue && (
              <>
                <Aviso>{laUsan} {sigue}. Elegí a qué cuenta pasan: lo que entre desde ahora va a esa.</Aviso>
                <Field label="Pasan a" obligatorio>
                  <CampoCuenta cuentas={destinos} value={pasaA} onChange={setPasaA} disabled={pendiente} />
                </Field>
              </>
            )}
            <div className="flex flex-wrap justify-end gap-2 pt-2">
              <button type="button" onClick={() => setPaso('editar')} className={botonSecundario}>Volver</button>
              <button type="button" disabled={pendiente || (sigue !== '' && !pasaA)} className={botonPrimario}
                onClick={() => correr(() => apagarCuenta(cuenta.codigo, sigue ? pasaA : null, visto), `Listo: «${cuenta.nombre}» quedó apagada`)}>
                {pendiente ? 'Apagando…' : 'Apagar cuenta'}
              </button>
            </div>
          </>
        )}

        {paso === 'mover' && (
          <>
            <p className="text-sm text-text">Pasa a otra categoría y cambia de número. Sigue en la misma línea del Resumen: si no corresponde, cambiala después.</p>
            <CampoGrupo plan={plan} nivel={3} value={padre} onChange={setPadre} excluir={cuenta.padre} disabled={pendiente} />
            <div className="flex flex-wrap justify-end gap-2 pt-2">
              <button type="button" onClick={() => setPaso('editar')} className={botonSecundario}>Volver</button>
              <button type="button" disabled={pendiente || !padre} className={botonPrimario}
                onClick={() => correr(() => moverCuenta(cuenta.codigo, padre, visto), `Listo: «${cuenta.nombre}» está en ${nombreDe(padre)}`)}>
                {pendiente ? 'Moviendo…' : 'Mover cuenta'}
              </button>
            </div>
          </>
        )}
      </div>
    </Modal>
  )
}
