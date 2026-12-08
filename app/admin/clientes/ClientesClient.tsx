'use client'

import TablaMaestra from '@/components/ui/TablaMaestra'

/** Clientes a los que se les registra un cobro (Gastos y pagos G2; los usa Registrar cobro). */
export default function ClientesClient() {
  return (
    <TablaMaestra
      titulo="Clientes"
      singular="cliente"
      descripcion="A quién se le cobra: Supermax, mayoristas y otros. Los que se dan de alta rápido al cobrar quedan «a revisar»."
      apiPath="/api/clientes"
      camposExtra={[
        { key: 'cuit', label: 'CUIT (opcional)', tipo: 'texto', placeholder: '30-12345678-9', inputMode: 'numeric' },
        { key: 'a_revisar', label: 'A revisar', tipo: 'checkbox', porDefecto: false, ayuda: 'Se dio de alta rápido al registrar un cobro. Destildalo cuando revises sus datos.' },
      ]}
      resumenFila={c => (
        <>
          {c.cuit ? <span className="text-muted"> · CUIT {String(c.cuit)}</span> : null}
          {c.a_revisar ? <span className="ml-2 rounded-full bg-warning-bg px-2 py-0.5 text-2xs font-semibold text-warning">A revisar</span> : null}
        </>
      )}
    />
  )
}
