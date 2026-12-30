'use client'

import { startTransition, useState, useTransition } from 'react'
import Modal from '@/components/ui/Modal'
import { ChipGroup } from '@/components/ui/Chip'
import { Field } from '@/components/ui/Field'
import { useToast } from '@/components/ui/ProveedorUI'
import type { CuentaPlan } from '@/lib/gastos/plan'
import { lineaSugerida, type LineaResumen } from '@/lib/gastos/planEditar'
import { guardarCuenta } from './acciones'
import { CampoGrupo, CamposLinea, CamposTexto, botonPrimario, botonSecundario } from './campos'

type Que = 'cuenta' | 'categoria'

/** Una cuenta en una categoría, o una categoría en un rubro. El número lo pone la base. */
export default function AgregarCuenta({ plan, lineas, en, onCerrar }: {
  plan: CuentaPlan[]
  lineas: LineaResumen[]
  /** La categoría desde donde se abrió, si se abrió desde una. */
  en: string | null
  onCerrar: () => void
}) {
  const toast = useToast()
  const [pendiente, iniciar] = useTransition()
  const [que, setQue] = useState<Que>('cuenta')
  const [padre, setPadre] = useState(en ?? '')
  const [nombre, setNombre] = useState('')
  const [incluye, setIncluye] = useState('')
  const [locales, setLocales] = useState(en ? lineaSugerida(plan, en, 'locales') : '')
  const [fabrica, setFabrica] = useState(en ? lineaSugerida(plan, en, 'fabrica') : '')
  const [seElige, setSeElige] = useState<'si' | 'no'>('no')

  const tipo = plan.find(c => c.codigo === padre)?.tipo ?? ''
  // En costos y gastos se elige siempre; en ingresos y Ganancias, nunca (_plan_cuenta_uso_gastos).
  const preguntaSiSeElige = que === 'cuenta' && tipo !== '' && !tipo.startsWith('Resultado')

  function elegirPadre(codigo: string) {
    setPadre(codigo)
    if (que !== 'cuenta') return
    setLocales(lineaSugerida(plan, codigo, 'locales'))
    setFabrica(lineaSugerida(plan, codigo, 'fabrica'))
  }

  function guardar() {
    if (!padre) { toast.error(que === 'cuenta' ? 'Elegí en qué categoría va.' : 'Elegí en qué rubro va.'); return }
    if (!nombre.trim()) { toast.error('Escribí el nombre.'); return }
    if (que === 'cuenta' && (!locales || !fabrica)) { toast.error('Elegí en qué línea del Resumen cae, para los locales y para la fábrica.'); return }
    iniciar(async () => {
      const r = await guardarCuenta(null, {
        padre, nombre, incluye,
        ...(que === 'cuenta' ? { tablero_locales: locales, tablero_fabrica: fabrica, se_elige: preguntaSiSeElige && seElige === 'si' } : {}),
      }, null)
      if (!r.ok) { toast.error(r.error); return }
      startTransition(() => { toast.success(`Listo: se agregó «${nombre.trim()}» con el número ${r.data}`); onCerrar() })
    })
  }

  return (
    <Modal open onClose={onCerrar} title={que === 'cuenta' ? 'Agregar cuenta' : 'Agregar categoría'} size="lg">
      <div className="space-y-4">
        <ChipGroup value={que} onChange={v => { setQue(v); setPadre('') }}
          opciones={[{ value: 'cuenta', label: 'Una cuenta' }, { value: 'categoria', label: 'Una categoría' }]} />
        <CampoGrupo key={que} plan={plan} nivel={que === 'cuenta' ? 3 : 2} value={padre} onChange={elegirPadre} disabled={pendiente} />
        <CamposTexto nombre={nombre} incluye={incluye} onNombre={setNombre} onIncluye={setIncluye} disabled={pendiente} />
        {que === 'cuenta' && <CamposLinea lineas={lineas} locales={locales} fabrica={fabrica} onLocales={setLocales} onFabrica={setFabrica} disabled={pendiente} />}
        {preguntaSiSeElige && (
          <Field label="¿Se elige al cargar un gasto?" ayuda="No cuenta como gasto, pero sirve para registrar la plata que sale.">
            <ChipGroup value={seElige} onChange={setSeElige} opciones={[{ value: 'si', label: 'Sí' }, { value: 'no', label: 'No' }]} />
          </Field>
        )}
        <div className="flex flex-wrap justify-end gap-2 pt-2">
          <button type="button" onClick={onCerrar} className={botonSecundario}>Cancelar</button>
          <button type="button" onClick={guardar} disabled={pendiente} className={botonPrimario}>{pendiente ? 'Guardando…' : que === 'cuenta' ? 'Agregar cuenta' : 'Agregar categoría'}</button>
        </div>
      </div>
    </Modal>
  )
}
