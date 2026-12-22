export class SinTiempo extends Error {
  constructor() { super('No alcanzó el tiempo: queda para la próxima actualización.') }
}

/**
 * Una fila: cada tarea arranca cuando terminó la anterior, haya salido bien o mal.
 * Devuelve lo que devuelve la tarea; si falla, falla solo esa. La que recibe su turno
 * pasados `limiteMs` desde que se creó la fila no arranca: falla con SinTiempo.
 */
export function crearTurno(limiteMs: number) {
  const hasta = Date.now() + limiteMs
  let ultima: Promise<unknown> = Promise.resolve()
  return <T>(tarea: () => PromiseLike<T>): Promise<T> => {
    const mia = ultima.then(() => {
      if (Date.now() > hasta) throw new SinTiempo()
      return tarea()
    })
    ultima = mia.catch(() => undefined)
    return mia
  }
}
