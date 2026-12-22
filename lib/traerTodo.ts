// PostgREST devuelve hasta 1000 filas por pedido: esto pide de a 1000 hasta traer todas.
// Si un pedido falla no devuelve lo que alcanzó a traer: un total parcial parece bueno y no lo es.

export const FILAS_POR_PEDIDO = 1000

export async function traerTodo<T, E>(
  pedir: (desde: number, hasta: number) => PromiseLike<{ data: T[] | null; error: E | null }>,
): Promise<{ data: T[]; error: null } | { data: null; error: E }> {
  const filas: T[] = []
  for (let desde = 0; ; desde += FILAS_POR_PEDIDO) {
    const { data, error } = await pedir(desde, desde + FILAS_POR_PEDIDO - 1)
    if (error) return { data: null, error }
    filas.push(...(data ?? []))
    if ((data ?? []).length < FILAS_POR_PEDIDO) return { data: filas, error: null }
  }
}
