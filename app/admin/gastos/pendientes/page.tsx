import { redirect } from 'next/navigation'

// G5: Pendientes de pago pasó a ser la Agenda de pagos.
export default function PendientesPage() {
  redirect('/admin/gastos/agenda')
}
