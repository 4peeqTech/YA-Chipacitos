import EstadoBadge from '@/components/ui/EstadoBadge'
import { esAFavor, type GastoVista } from '@/lib/gastos/modelo'

/** El estado de un gasto; una nota de crédito vigente se muestra «A favor» (no se paga). */
export default function EstadoGasto({ g }: { g: Pick<GastoVista, 'signo' | 'estado'> }) {
  return <EstadoBadge dominio="gastos" estado={esAFavor(g) ? 'A favor' : g.estado} />
}
