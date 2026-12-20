// Clasificar por primera vez (20-12): ponerle cuenta a un gasto que no tenía (de Fudo o
// cargado por el local) no pide «Motivo del cambio» aunque ya tenga pagos, porque no
// cambia la plata ni el mes en que suma. La base aplica la misma regla (gastos_guardar).
import type { FormGasto } from './modelo'

type Campos = Pick<FormGasto, 'cuenta' | 'monto' | 'fecha' | 'local' | 'periodo' | 'formaPago'>

export function soloClasifica(inicial: Campos, ahora: Campos): boolean {
  return inicial.cuenta === '' && ahora.cuenta !== ''
    && ahora.monto === inicial.monto
    && ahora.fecha === inicial.fecha
    && ahora.local === inicial.local
    && ahora.periodo === inicial.periodo
    && ahora.formaPago === inicial.formaPago
}
