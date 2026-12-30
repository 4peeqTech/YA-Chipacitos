// Qué decir y cuándo volver a armar la página después de traer los gastos de Fudo (useActualizarFudo).

export interface ResultadoFudo {
  local: string
  ok: boolean
  omitido?: boolean
  resumen?: { nuevos: number; cambiados: number; pagos: number; anulados: number; en_espera?: number }
  error?: string
}

/**
 * `enEspera`: lo que Fudo trajo y no se aplicó por un mes cerrado. No es un cambio, pero hay
 * que decirlo: sin esto el cartel decía «todo al día». La página se vuelve a armar si cambió
 * algo o si hay más en espera que lo que ya muestra (`enEsperaPagina`; sin ese dato, no cuenta).
 */
export function avisoDeFudo(locales: ResultadoFudo[], enEsperaPagina = Infinity) {
  let cambios = 0
  let enEspera = 0
  for (const { omitido, resumen: r } of locales) {
    if (omitido || !r) continue
    cambios += r.nuevos + r.cambiados + r.pagos + r.anulados
    enEspera += r.en_espera ?? 0
  }
  const traidos = cambios ? `${cambios} cambio${cambios === 1 ? '' : 's'} traído${cambios === 1 ? '' : 's'}` : ''
  const esperan = enEspera ? `${enEspera} en espera por un mes cerrado` : ''
  return {
    texto: `Fudo: ${[traidos, esperan].filter(Boolean).join(' · ') || 'todo al día'}`,
    rearmar: cambios > 0 || enEspera > enEsperaPagina,
  }
}
