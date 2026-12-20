import EstadoBadge from '@/components/ui/EstadoBadge'
import { esAFavor, esNcAplicada, type GastoVista } from '@/lib/gastos/modelo'

/**
 * El estado de un gasto; una nota de crédito vigente se muestra «A favor» (no se paga) y una ya usada, «Aplicada».
 * Un comprobante solo para el crédito fiscal se muestra «Solo IVA»: nunca se paga (20-12).
 */
export default function EstadoGasto({ g }: { g: Pick<GastoVista, 'signo' | 'estado' | 'usoGastos'> }) {
  const estado = g.usoGastos === 'solo_iva' && g.estado !== 'Anulado' ? 'Solo IVA'
    : esAFavor(g) ? 'A favor' : esNcAplicada(g) ? 'Aplicada' : g.estado
  return <EstadoBadge dominio="gastos" estado={estado} />
}
