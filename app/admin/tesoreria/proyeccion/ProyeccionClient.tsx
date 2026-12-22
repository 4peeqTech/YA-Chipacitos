'use client'

import { useMemo, useState } from 'react'
import Link from 'next/link'
import { IconAlertTriangle, IconChartLine, IconCircleCheck } from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import AyudaLink from '@/components/ui/AyudaLink'
import { formatearMoneda } from '@/lib/formato'
import {
  armarProyeccion, DIAS_FUDO, SEMANAS_PROYECCION,
  type FuenteProyeccion, type GrupoProyeccion, type SemanaProyeccion,
} from '@/lib/tesoreria/proyeccion'

/** «15/12». */
const dm = (f: string) => `${f.slice(8, 10)}/${f.slice(5, 7)}`
const rango = (s: Pick<SemanaProyeccion, 'desde' | 'hasta'>) => `${dm(s.desde)} al ${dm(s.hasta)}`
const plural = (n: number, uno: string, varios: string) => `${n} ${n === 1 ? uno : varios}`

export default function ProyeccionClient({
  fuentes, hoy, errorCarga,
}: {
  fuentes: FuenteProyeccion[]
  hoy: string
  errorCarga: string | null
}) {
  const [contarVencido, setContarVencido] = useState(true)
  const p = useMemo(() => armarProyeccion(fuentes, hoy, { contarVencido }), [fuentes, hoy, contarVencido])
  const rojo = p.primeraEnRojo == null ? null : p.semanas[p.primeraEnRojo]

  return (
    <div className="space-y-6">
      <PageHeader
        icono={IconChartLine}
        titulo="Proyección de fondos"
        descripcion={`Lo que hay hoy en las cuentas, lo que entra y lo que vence en las próximas ${SEMANAS_PROYECCION} semanas.`}
        acciones={<AyudaLink seccion="admin" ancla="tesoreria-proyeccion" />}
      />

      {errorCarga && <p role="alert" className="text-sm text-brand-red">{errorCarga}</p>}

      {!errorCarga && (
        <>
          <section aria-label="Resumen" className="space-y-3 rounded-2xl border border-border bg-surface p-4">
            <p className="text-sm text-muted">Hoy hay en las cuentas</p>
            <p className={`font-syne text-3xl font-bold tabular-nums ${p.saldoInicial < 0 ? 'text-brand-red' : 'text-text'}`}>
              {formatearMoneda(p.saldoInicial)}
            </p>
            {rojo ? (
              <p role="status" className="flex items-start gap-2 rounded-xl bg-danger-bg px-3 py-2 text-sm font-semibold text-danger">
                <IconAlertTriangle size={18} className="mt-0.5 shrink-0" aria-hidden />
                <span>
                  No alcanza: en la semana del {rango(rojo)} faltan {formatearMoneda(-rojo.fin)}.
                </span>
              </p>
            ) : (
              <p role="status" className="flex items-start gap-2 rounded-xl bg-green-bg px-3 py-2 text-sm font-semibold text-success">
                <IconCircleCheck size={18} className="mt-0.5 shrink-0" aria-hidden />
                <span>Alcanza las {SEMANAS_PROYECCION} semanas: al final quedan {formatearMoneda(p.semanas.at(-1)?.fin ?? p.saldoInicial)}.</span>
              </p>
            )}
            <details className="group">
              <summary className="presionable flex min-h-11 cursor-pointer list-none items-center text-sm font-semibold text-muted hover:text-text">
                <span className="group-open:hidden">{p.cuentas.length === 1 ? 'Ver la cuenta' : `Ver las ${p.cuentas.length} cuentas`}</span>
                <span className="hidden group-open:inline">{p.cuentas.length === 1 ? 'Ocultar la cuenta' : 'Ocultar las cuentas'}</span>
              </summary>
              {p.cuentas.length === 0 ? (
                <p className="text-sm text-muted">
                  Ninguna cuenta tiene saldo inicial. Cargalo en{' '}
                  <Link href="/admin/tesoreria/cuentas" className="font-semibold text-text underline decoration-2 underline-offset-4">Tesorería › Cuentas</Link>.
                </p>
              ) : (
                <ul className="divide-y divide-border text-sm">
                  {p.cuentas.map((c, i) => (
                    <li key={`${c.nombre}-${c.unidad}-${i}`} className="flex items-baseline justify-between gap-3 py-2">
                      <span className="min-w-0 text-text">{c.nombre}{c.unidad && <span className="text-muted"> · {c.unidad}</span>}</span>
                      <span className={`shrink-0 font-semibold tabular-nums ${c.saldo < 0 ? 'text-brand-red' : 'text-text'}`}>{formatearMoneda(c.saldo)}</span>
                    </li>
                  ))}
                </ul>
              )}
            </details>
          </section>

          {p.vencido.cantidad > 0 && (
            <label className="flex min-h-11 cursor-pointer items-start gap-3 rounded-2xl border border-warning bg-warning-bg px-4 py-3 text-sm text-text">
              <input
                type="checkbox"
                checked={contarVencido}
                onChange={e => setContarVencido(e.target.checked)}
                className="mt-0.5 size-5 shrink-0 accent-[var(--color-accent)]"
              />
              <span>
                <b>Contar lo vencido sin pagar en la primera semana.</b>{' '}
                Hay {plural(p.vencido.cantidad, 'vencimiento', 'vencimientos')} anteriores a hoy por {formatearMoneda(p.vencido.total)}.
                Si alguno ya se pagó y no se cargó, registralo en la{' '}
                <Link href="/admin/gastos/agenda" className="font-semibold underline decoration-2 underline-offset-4">Agenda de pagos</Link>.
              </span>
            </label>
          )}

          <TablaSemanas semanas={p.semanas} />

          <ol className="space-y-3">
            {p.semanas.map((s, i) => <Semana key={s.desde} s={s} n={i + 1} />)}
          </ol>

          <section aria-labelledby="sin-fecha" className="space-y-2 rounded-2xl border border-border bg-surface p-4">
            <h2 id="sin-fecha" className="font-syne text-lg font-bold text-text">Sin fecha cierta</h2>
            <p className="text-sm text-muted">
              Lo que deben los clientes con cuenta corriente. No hay un plazo por cliente, así que no se suma a ninguna semana.
            </p>
            {p.clientes.lineas.length === 0 ? (
              <p className="text-sm text-muted">Nadie debe nada.</p>
            ) : (
              <details className="group">
                <summary className="presionable flex min-h-11 cursor-pointer list-none items-center justify-between gap-3 text-sm">
                  <span className="font-semibold text-text">A cobrar de {plural(p.clientes.lineas.length, 'cliente', 'clientes')}</span>
                  <span className="font-semibold tabular-nums text-success">{formatearMoneda(p.clientes.total)}</span>
                </summary>
                <ul className="divide-y divide-border text-sm">
                  {p.clientes.lineas.map((l, i) => (
                    <li key={`${l.descripcion}-${i}`} className="flex items-baseline justify-between gap-3 py-2">
                      <span className="min-w-0">
                        <span className="text-text">{l.descripcion}</span>
                        <span className="block text-xs text-muted">
                          {l.detalle && plural(Number(l.detalle), 'comprobante', 'comprobantes')}{l.fecha && ` · el más viejo del ${dm(l.fecha)}/${l.fecha.slice(2, 4)}`}
                        </span>
                      </span>
                      <span className="shrink-0 tabular-nums text-text">{formatearMoneda(l.importe)}</span>
                    </li>
                  ))}
                </ul>
                <Link href="/admin/tesoreria/clientes" className="mt-1 inline-flex min-h-11 items-center text-sm font-semibold text-text underline decoration-2 underline-offset-4">
                  Ver Clientes
                </Link>
              </details>
            )}
          </section>

          <details className="group rounded-2xl border border-border px-4">
            <summary className="presionable flex min-h-11 cursor-pointer list-none items-center text-sm font-semibold text-muted hover:text-text">
              Cómo se calcula
            </summary>
            <ul className="list-disc space-y-1.5 pb-4 pl-5 text-sm text-muted">
              <li><b className="text-text">Entra:</b> los cheques de terceros en cartera el día que se pueden cobrar, y las ventas de los locales (Fudo, y Posberry en Goya e Ituzaingó): el promedio de los últimos {DIAS_FUDO} días de cada medio de pago ({formatearMoneda(p.fudo.semanal)} por semana), solo los medios que suman a una cuenta.</li>
              <li>Cada medio entra a su cuenta los <b className="text-text">días de acreditación</b> que tenga en Parámetros › Medios de pago (por ejemplo, las tarjetas). Por eso las primeras semanas pueden traer menos ventas: lo que se vende hoy con un medio que tarda 3 días entra recién en 3 días. Lo vendido antes de hoy ya está en el saldo de la cuenta.</li>
              <li><b className="text-text">Sale:</b> los vencimientos de la agenda de pagos, los cheques propios que el banco todavía no debitó, los resúmenes de tarjeta y los gastos que se repiten que todavía no se generaron.</li>
              <li>El vencimiento de un resumen de tarjeta es aproximado: diez días después del cierre.</li>
              <li>Las notas de crédito de proveedores no se restan, y las ventas al contado del mayorista no se proyectan: la proyección prefiere quedarse corta.</li>
              <li>Lo que ya se tenía que cobrar o pagar antes de hoy (un cheque sin depositar, un resumen vencido) cae en la primera semana.</li>
            </ul>
          </details>
        </>
      )}
    </div>
  )
}

/** Desde tablet: las semanas una al lado de la otra, para compararlas. */
function TablaSemanas({ semanas }: { semanas: SemanaProyeccion[] }) {
  const filas: { etiqueta: string; valor: (s: SemanaProyeccion) => number; signo?: string; fuerte?: boolean }[] = [
    { etiqueta: 'Saldo al empezar', valor: s => s.inicio },
    { etiqueta: 'Entra', valor: s => s.entra, signo: '+' },
    { etiqueta: 'Sale', valor: s => s.sale, signo: '−' },
    { etiqueta: 'Saldo proyectado', valor: s => s.fin, fuerte: true },
  ]
  return (
    // Con el ancho justo (tablet, o desktop con el menú abierto) scrollea de costado: los importes no se pisan.
    <div className="hidden overflow-x-auto rounded-2xl border border-border bg-surface md:block">
      <table className="w-full whitespace-nowrap text-sm">
        <caption className="sr-only">Proyección por semana</caption>
        <thead>
          <tr className="border-b border-border text-left text-xs text-muted">
            <th scope="col" className="sticky left-0 bg-surface px-3 py-2 font-medium"><span className="sr-only">Concepto</span></th>
            {semanas.map((s, i) => (
              <th key={s.desde} scope="col" className="px-3 py-2 text-right font-medium">
                <span className="block font-semibold text-text">Semana {i + 1}</span>{rango(s)}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {filas.map(f => (
            <tr key={f.etiqueta} className={f.fuerte ? 'border-t border-border' : ''}>
              <th scope="row" className={`sticky left-0 bg-surface px-3 py-2 text-left ${f.fuerte ? 'font-semibold text-text' : 'font-normal text-muted'}`}>{f.etiqueta}</th>
              {semanas.map(s => {
                const v = f.valor(s)
                return (
                  <td key={s.desde} className={`px-3 py-2 text-right tabular-nums ${f.fuerte ? 'font-semibold' : ''} ${f.fuerte && v < 0 ? 'text-brand-red' : f.signo === '+' && v > 0 ? 'text-success' : 'text-text'}`}>
                    {f.signo && v !== 0 ? `${f.signo} ` : ''}{formatearMoneda(f.signo ? Math.abs(v) : v)}
                  </td>
                )
              })}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}

function Semana({ s, n }: { s: SemanaProyeccion; n: number }) {
  const enRojo = s.fin < 0
  const vacia = s.entradas.length === 0 && s.salidas.length === 0
  return (
    <li className={`rounded-2xl border bg-surface ${enRojo ? 'border-danger' : 'border-border'}`}>
      <details className="group">
        <summary className="presionable flex cursor-pointer list-none flex-col gap-2 px-4 py-3">
          <span className="flex items-baseline justify-between gap-3">
            <span className="font-semibold text-text">Semana {n} <span className="block text-sm font-normal text-muted sm:inline">del {rango(s)}</span></span>
            <span className={`shrink-0 font-syne text-lg font-bold tabular-nums ${enRojo ? 'text-brand-red' : 'text-text'}`}>{formatearMoneda(s.fin)}</span>
          </span>
          <span className="flex flex-wrap gap-x-4 gap-y-1 text-xs text-muted tabular-nums">
            <span>Empieza {formatearMoneda(s.inicio)}</span>
            <span className="text-success">+ {formatearMoneda(s.entra)}</span>
            <span>− {formatearMoneda(s.sale)}</span>
            {!vacia && <span className="ml-auto font-semibold text-text underline decoration-2 underline-offset-4 group-open:hidden">Ver detalle</span>}
          </span>
        </summary>
        {!vacia && (
          <div className="space-y-4 border-t border-border px-4 py-3">
            {s.entradas.length > 0 && <Grupos titulo="Entra" grupos={s.entradas} entra />}
            {s.salidas.length > 0 && <Grupos titulo="Sale" grupos={s.salidas} />}
          </div>
        )}
      </details>
    </li>
  )
}

function Grupos({ titulo, grupos, entra = false }: { titulo: string; grupos: GrupoProyeccion[]; entra?: boolean }) {
  return (
    <div className="space-y-2">
      <h3 className="text-xs font-bold uppercase tracking-wide text-muted">{titulo}</h3>
      {grupos.map(g => (
        <details key={g.clave} className="group/g rounded-xl bg-surface2">
          <summary className="presionable flex min-h-11 cursor-pointer list-none items-center justify-between gap-3 px-3 text-sm">
            <span className="min-w-0 text-text">
              {g.clave === 'vencido' && <IconAlertTriangle size={14} className="mr-1 inline text-warning" aria-hidden />}
              {g.etiqueta} <span className="text-muted">({g.lineas.length})</span>
            </span>
            <span className={`shrink-0 font-semibold tabular-nums ${entra ? 'text-success' : 'text-text'}`}>{formatearMoneda(g.total)}</span>
          </summary>
          <ul className="divide-y divide-border px-3 pb-2 text-sm">
            {g.lineas.slice(0, 200).map((l, i) => (
              <li key={`${l.descripcion}-${l.fecha}-${i}`} className="flex items-baseline justify-between gap-3 py-2">
                <span className="min-w-0">
                  <span className="text-text">{l.descripcion}</span>
                  <span className="block text-xs text-muted">
                    {[
                      l.fecha && (l.atrasado ? `${g.clave === 'vencido' ? 'venció' : 'era'} el ${dm(l.fecha)}` : dm(l.fecha)),
                      l.detalle,
                      l.unidad && g.clave !== 'fudo' ? l.unidad : null,
                    ].filter(Boolean).join(' · ')}
                  </span>
                </span>
                <span className="shrink-0 tabular-nums text-text">{formatearMoneda(l.importe)}</span>
              </li>
            ))}
            {g.lineas.length > 200 && (
              <li className="py-2 text-xs text-muted">Y {g.lineas.length - 200} más. El detalle completo está en la Agenda de pagos.</li>
            )}
          </ul>
        </details>
      ))}
    </div>
  )
}
