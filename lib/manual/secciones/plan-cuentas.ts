import { ListTree } from 'lucide-react'
import type { SeccionManual } from '../tipos'

/** Aparte de Administración: la lee quien ve la pantalla, y quien edita el plan no es Admin. */
export const planCuentas: SeccionManual = {
  slug: 'plan-cuentas',
  titulo: 'Plan de cuentas',
  icono: ListTree,
  area: 'administracion',
  roles: ['admin'],
  modulos: ['plan_cuentas'],
  resumen: 'Buscar en qué cuenta va un gasto y, con el permiso, agregar, cambiar, apagar o borrar cuentas.',
  actualizado: '2026-12-30',
  novedades: [
    { fecha: '2026-12-30', texto: 'El plan se cambia desde el sistema: quien tiene **Editar el plan de cuentas** agrega, renombra, apaga, mueve y borra cuentas, y elige qué líneas del **Resumen por local** son variables o fijas. Cada cambio queda en el **Historial** y se puede deshacer.' },
  ],
  apartados: [
    {
      ancla: 'buscar',
      titulo: 'Encontrar una cuenta',
      bloques: [
        { tipo: 'parrafo', texto: 'En **Gastos › Plan de cuentas** están las cuentas con las que se clasifica cada gasto, ordenadas en rubros y categorías. Tocá un rubro para abrirlo. Cada cuenta dice qué entra en ella.' },
        { tipo: 'parrafo', texto: 'En el buscador sirve una palabra («luz», «alquiler») o el número. Con **Las que se eligen en Gastos** quedan solo las que aparecen al cargar un gasto. Las que dicen **Apagada** ya no se ofrecen.' },
      ],
    },
    {
      ancla: 'cambiar',
      titulo: 'Cambiar el plan',
      bloques: [
        { tipo: 'parrafo', texto: 'Para cambiar el plan hace falta el permiso **Editar el plan de cuentas**: un Admin no lo tiene por ser Admin, y solo lo da quien ya lo tiene. Con el permiso aparecen **Agregar cuenta** y las pestañas **Cuentas**, **Resumen por local** e **Historial**.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: '**Agregar**: tocá **Agregar cuenta** y elegí **Una cuenta** (va en una categoría) o **Una categoría** (va en un rubro). Escribí el nombre, qué entra ahí y en qué línea del Resumen cae, para los locales y para la fábrica. El número lo pone el sistema. Dentro de una categoría, **Agregar acá** ya la trae elegida.' },
            { texto: '**Cambiar el nombre o la descripción**: tocá la cuenta, o **Editar la categoría** o **Editar el rubro**. El nombre nuevo se ve en todos los gastos, también en los de meses cerrados. Los importes no cambian.' },
            { texto: '**Apagar**: abrí la cuenta y tocá **Apagar**. No se ofrece más; lo que ya está cargado queda igual y sigue sumando. Si la usan reglas de Fudo, gastos que se repiten o proveedores, elegí a qué cuenta **pasan**: lo que entre desde ahora va a esa. Las apagadas se ven con el filtro **Apagadas**, y con **Encender** se vuelven a ofrecer.' },
            { texto: '**Mover o borrar**: solo si la cuenta nunca se usó. Al moverla cambia de número. Si ya se usó, creá otra donde corresponde y apagá la vieja. Una categoría se borra cuando no tiene cuentas adentro.' },
            { texto: '**Cambiar cómo suma en el Resumen**: en la pestaña **Resumen por local**, cada línea es **Variable**, **Fijo** o **Queda afuera**. Para que una sola cuenta caiga en otra línea, cambiala en la cuenta.' },
            { texto: '**Deshacer**: en **Historial** está cada cambio, con quién lo hizo, cuándo, el antes y el después. **Deshacer** vuelve atrás el último cambio de esa cuenta. Si la habías apagado, también vuelven las reglas, los gastos que se repiten y los proveedores que pasaron a otra. El botón aparece solo cuando se puede: por ejemplo, el alta de una cuenta que ya se usó no se deshace; apagala.' },
            { texto: '**Si dos personas la cambian a la vez**: vale el primer cambio. A la segunda le avisa que alguien la cambió y no guarda nada: hay que cerrar la ventana y volver a abrirla para ver cómo quedó.' },
          ],
        },
        { tipo: 'alerta', texto: 'Cambiar una línea del Resumen, o la línea de una cuenta, cambia el **Resumen por local** de todos los meses, también de los cerrados. Los gastos no se tocan.' },
        {
          tipo: 'queHagoSi',
          casos: [
            { situacion: 'No me deja apagar, mover ni borrar una cuenta', camino: 'Si dice que la usa el sistema (compras a la fábrica, ingredientes base, aportes de capital, comprobantes solo para crédito fiscal), solo se le cambian el nombre y la descripción. Si dice que ya se usó, apagala.' },
            { situacion: 'Quiero pasar a otra cuenta los gastos ya cargados', camino: 'Apagar una cuenta no los mueve. Abrí cada gasto en **Gastos** y cambiale la cuenta.' },
            { situacion: 'Dice que después de ese cambio hubo otro', camino: 'Se deshace de a uno, del más nuevo al más viejo. Deshacé primero el último de esa cuenta.' },
            { situacion: 'Veo la lista, pero no puedo cambiar nada', camino: 'Tu usuario no tiene **Editar el plan de cuentas**. Pedile el cambio a quien lo tiene (hoy, el dueño).' },
          ],
        },
      ],
    },
  ],
}
