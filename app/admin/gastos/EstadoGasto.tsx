import EstadoBadge from '@/components/ui/EstadoBadge'
import { esAFavor, esNcAplicada, type GastoVista } from '@/lib/gastos/modelo'

/** El estado de un gasto; una nota de crédito vigente se muestra «A favor» (no se paga) y una ya usada, «Aplicada». */
export default function EstadoGasto({ g }: { g: Pick<GastoVista, 'signo' | 'estado'> }) {
  return <EstadoBadge dominio="gastos" estado={esAFavor(g) ? 'A favor' : esNcAplicada(g) ? 'Aplicada' : g.estado} />
}
