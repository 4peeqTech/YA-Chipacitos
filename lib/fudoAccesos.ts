// Pedir accesos (tokens) a Fudo sin pasarse de su límite.
//
// Fudo deja pedir 5 cada 20 segundos, en ventanas fijas (:00, :20, :40), y al sexto
// contesta 429 «Retry later» sin decir cuánto esperar. No está en su documentación: se
// midió el 28-12. Con 8 sucursales y todos los accesos vencidos (duran un día), 3
// quedaban afuera, y reintentar a los 5 segundos caía en la misma ventana.

const VENTANA_MS = 20_000
/** Por si el reloj de Fudo y el nuestro no coinciden. */
const MARGEN_MS = 1_000
/** Alcanza para esperar una ventana. Las rutas que usan esto se cortan a los 60 s. */
const ESPERA_MAXIMA_MS = 25_000

export class FudoPideEsperar extends Error {
  constructor() { super('Fudo pidió esperar un rato antes de volver a consultar (429).') }
}

export function hastaLaProximaVentana(ahora: number): number {
  return VENTANA_MS - (ahora % VENTANA_MS) + MARGEN_MS
}

/**
 * Los pedidos van de a uno (`enFila`) y, si Fudo pide esperar, el que está en turno espera
 * la ventana siguiente: los de atrás esperan con él en vez de gastar otro rechazo.
 * `pedir` devuelve 'esperar' cuando Fudo contesta 429.
 */
export function crearPedidoDeAcceso<C, A>({ enFila, pedir, ahora = Date.now, dormir = ms => new Promise(r => setTimeout(r, ms)) }: {
  enFila: <T>(tarea: () => PromiseLike<T>) => Promise<T>
  pedir: (clave: C) => Promise<A | 'esperar'>
  ahora?: () => number
  dormir?: (ms: number) => Promise<unknown>
}): (clave: C) => Promise<A> {
  return clave => {
    const hasta = ahora() + ESPERA_MAXIMA_MS
    return enFila(async () => {
      for (;;) {
        if (ahora() > hasta) throw new FudoPideEsperar()
        const acceso = await pedir(clave)
        if (acceso !== 'esperar') return acceso
        const espera = hastaLaProximaVentana(ahora())
        if (ahora() + espera > hasta) throw new FudoPideEsperar()
        await dormir(espera)
      }
    })
  }
}
