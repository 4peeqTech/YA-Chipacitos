import { Suspense } from 'react'
import Tabs from '@/components/ui/Tabs'
import { Truck, Receipt, MessageSquare, Undo2 } from 'lucide-react'
import { IconLink } from '@tabler/icons-react'
import { faltaVincular } from '@/lib/gastos/nombresFudo'
import { cargarNombresFudo, puedeVincularFudo } from './vincular-fudo/datos'

function Pestanas({ vincular, sinVincular, sinDato }: { vincular: boolean; sinVincular?: number; sinDato?: boolean }) {
  return (
    <Tabs
      items={[
        { href: '/admin/proveedores', label: 'Proveedores', icon: <Truck size={14} /> },
        // Solo quien tiene Clasificar Fudo: los nombres que llegaron y nadie resolvió.
        ...(vincular ? [{ href: '/admin/proveedores/vincular-fudo', label: 'Vincular Fudo', icon: <IconLink size={14} />, contador: sinVincular, sinDato }] : []),
        { href: '/admin/proveedores/facturacion', label: 'Datos de facturación', icon: <Receipt size={14} /> },
        { href: '/admin/proveedores/plantillas', label: 'Plantillas WPP', icon: <MessageSquare size={14} /> },
        // B4: en la pestaña alcanza con "Motivos de devolución"; el título dice "al proveedor".
        { href: '/admin/proveedores/motivos-devolucion', label: 'Motivos de devolución', icon: <Undo2 size={14} /> },
      ]}
    />
  )
}

async function PestanasConContador() {
  const fudo = await cargarNombresFudo()
  return <Pestanas vincular={fudo != null} sinVincular={fudo?.nombres.filter(faltaVincular).length} sinDato={fudo?.error} />
}

export default async function ProveedoresLayout({ children }: { children: React.ReactNode }) {
  const vincular = await puedeVincularFudo()

  return (
    <div>
      {/* Contar los nombres de Fudo recorre todos los gastos: las pestañas no lo esperan. */}
      {vincular
        ? <Suspense fallback={<Pestanas vincular />}><PestanasConContador /></Suspense>
        : <Pestanas vincular={false} />}
      {children}
    </div>
  )
}
