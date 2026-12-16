import { Shield } from 'lucide-react'
import type { SeccionManual } from '../tipos'

export const usuariosRoles: SeccionManual = {
  slug: 'usuarios-roles',
  titulo: 'Usuarios y roles',
  icono: Shield,
  area: 'administracion',
  roles: ['admin'],
  modulos: ['usuarios', 'roles'],
  resumen: 'Qué trae cada rol, qué tiene distinto cada persona, sus sucursales y quién cambió qué.',
  actualizado: '2026-12-03',
  novedades: [
    { fecha: '2026-12-03', texto: 'Cada rol muestra su **historial** de cambios. Nueva acción **Editar las listas de Supervisión**. Una **cuenta de local** se puede pasar a otra sucursal, y al dar de alta una se elige su sucursal de una lista.' },
    { fecha: '2026-11-19', texto: 'Nuevas pantallas de **Roles** y de la **ficha de usuario**: cada rol define áreas, pantallas y acciones, y en la ficha se ajusta lo puntual de cada persona.' },
  ],
  apartados: [
    {
      ancla: 'como-funciona',
      titulo: 'Cómo funciona el acceso',
      bloques: [
        { tipo: 'parrafo', texto: 'Cada persona tiene **un rol**. El rol dice a qué **áreas** entra (Administración, Locales, Fábrica, Depósito, Mayorista) y qué **pantallas** y **acciones** trae. En la ficha de la persona se le puede **agregar** o **quitar** algo puntual sin tocar el rol.' },
        {
          tipo: 'lista',
          items: [
            '**Áreas:** las da solo el rol. Con más de un área, la persona elige en cuál está en **Área** (debajo del encabezado en el celular, arriba del menú en la computadora) y al volver a entrar arranca en la última.',
            '**Pantallas:** se tildan las de Administración y Tareas. Las de Locales, Fábrica, Depósito y Mayorista vienen con el área.',
            '**Acciones:** lo que no alcanza con tener la pantalla, como **Ver la plata de Compras** o **Gestionar usuarios y roles**.',
            '**Sucursales:** si el rol entra a Locales, cada persona trabaja con las sucursales que tenga elegidas; con más de una, elige en cuál está en **Sucursal** y los pedidos salen a nombre de esa.',
          ],
        },
        { tipo: 'parrafo', texto: '**Usuarios** y **Roles** son para quien tiene la acción **Gestionar usuarios y roles**. Sin ella, la pantalla avisa que hay que pedírsela a un Admin.' },
        { tipo: 'alerta', texto: 'Nadie puede dar lo que no tiene: si no tenés **Ver la plata de Compras**, no se la podés dar a un rol ni a una persona. **Admin** tiene todo y no se edita.' },
      ],
    },
    {
      ancla: 'roles',
      titulo: 'Roles',
      bloques: [
        { tipo: 'parrafo', texto: 'En **Parámetros › Roles** está la lista de roles a la izquierda y, a la derecha, lo que trae el rol elegido. En el celular, tocá un rol para abrirlo; **‹ Roles** o el botón atrás del teléfono vuelven a la lista.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Elegí el rol en la lista.' },
            { texto: 'Tildá sus **áreas**, las **pantallas** de cada sección (o **Todas**) y las **acciones**.' },
            { texto: 'Tocá **Guardar cambios**. Antes de guardar se ve a quién afecta: quién **gana** y quién **pierde** cada cosa.' },
            { texto: 'Confirmá con **Guardar**. Cada persona lo ve la próxima vez que abre la app.' },
          ],
        },
        {
          tipo: 'lista',
          titulo: 'Para tener en cuenta',
          items: [
            'Las pantallas marcadas **solo Admin** (Conexión Fudo, Conexión Posberry, Avisos, Pedidos de locales y las de Fábrica en Administración) se ven pero no se pueden tildar.',
            'El rol **Administración y Tesorería** es para quien lleva la plata sin ser Admin: Gastos, Agenda de pagos, Que se repiten, Clasificar Fudo, Resumen por local, Tesorería entera, los parámetros de plata (Cuentas, Formas de pago, Medios de Fudo, Unidades y razones sociales, Clientes, Proveedores) y Pedidos y Facturas de Compras. **Cerrar meses** no va en un rol: se le da a la persona en su ficha.',
            '**Cargar y editar gastos** es la acción que deja cargar, editar y adjuntar en Gastos. Con la pantalla Gastos sola, la persona ve los gastos pero no carga.',
            '**Facturas y notas de crédito** va junto con **Ver la plata de Compras**: al tildar la primera se tilda la segunda.',
            '**Corregir cargas viejas de Fábrica** aparece cuando el rol tiene el área Fábrica.',
            '**Editar las listas de Supervisión** (lugares, ítems y parámetros del checklist) aparece cuando está tildada la pantalla **Supervisión**, y se destilda con ella.',
            'Abajo del editor está el **historial del rol**: cuándo, quién y qué áreas, pantallas y acciones sumó o sacó, y a cuántas personas les cambió el acceso.',
            'Si le sumás **Locales** a un rol, la vista previa avisa quién no tiene sucursal: elegíla en su ficha.',
            'Lo que una persona tiene ajustado en su ficha se respeta aunque cambie el rol.',
            '**Nuevo rol** crea uno vacío; **Cambiar nombre** y el tacho solo están en los roles que no son del sistema (y el tacho, cuando nadie lo tiene).',
          ],
        },
      ],
    },
    {
      ancla: 'ficha',
      titulo: 'Ficha de usuario',
      bloques: [
        { tipo: 'parrafo', texto: 'En **Parámetros › Usuarios**, elegí a la persona en la lista. La ficha muestra su rol, sus áreas, sus sucursales, un tilde por cada pantalla y acción con **lo que tiene hoy**, y el historial.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Para darle o sacarle algo puntual, tildá o destildá. Lo que no coincide con su rol queda marcado **agregada** o **quitada**.' },
            { texto: '**Volver al rol** al lado de una marca deshace ese ajuste.' },
            { texto: 'Para cambiarle el rol, usá **Rol**: los tildes pasan a ser los del rol nuevo.' },
            { texto: 'Tocá **Guardar**.' },
          ],
        },
        { tipo: 'tip', texto: 'Si tenés cambios sin guardar y querés salir (otra pantalla del menú, recargar o cerrar), la app te avisa antes de perderlos.' },
        { tipo: 'tip', texto: 'Con el lápiz cambiás nombre y email; con la llave, la contraseña; con el tacho, la persona deja de entrar (lo que cargó se conserva).' },
        { tipo: 'alerta', texto: 'No podés cambiar tu propio rol. Solo Admin puede dar o sacar el rol Admin.' },
      ],
    },
    {
      ancla: 'sucursales',
      titulo: 'Sucursales',
      bloques: [
        { tipo: 'parrafo', texto: 'Si el rol entra a **Locales**, la ficha muestra las sucursales para elegir (o **Todas**). **Hay que elegir al menos una**: sin ninguna no se puede guardar.' },
        { tipo: 'parrafo', texto: 'Las **cuentas de local** (rol Local) van con una sola sucursal, y cada sucursal tiene una sola cuenta. Para pasar una cuenta a otra sucursal, elegí en su ficha una de las que no tienen cuenta y tocá **Guardar**: la sucursal anterior queda sin cuenta. Ahí también está el **Cliente en Posberry** de esa cuenta.' },
        { tipo: 'parrafo', texto: 'Si otras personas (supervisores, gerentes) tienen elegida la sucursal anterior, el aviso las nombra: sin la nueva dejan de ver ese local en Locales. Con el tilde **Pasarles también…** (viene marcado) reciben la nueva al guardar y conservan la anterior; queda en el historial de cada una.' },
        { tipo: 'alerta', texto: 'Los pedidos que ya hizo la cuenta siguen siendo de ella, no de la sucursal anterior. El **nombre del local** (el que sale en Pedidos y en Posberry) no cambia solo: si corresponde, cambialo con el lápiz.' },
      ],
    },
    {
      ancla: 'historial',
      titulo: 'Historial',
      bloques: [
        { tipo: 'parrafo', texto: 'Al pie de la ficha queda cada cambio: cuándo, quién lo hizo y qué ganó o perdió la persona, sea por un cambio en su ficha o en su rol.' },
      ],
    },
    {
      ancla: 'ver-como',
      titulo: 'Ver como',
      bloques: [
        { tipo: 'parrafo', texto: 'Para revisar qué ve una persona, en su ficha tocá **Ver como**. La app se abre como la ve ella: sus áreas, su menú, sus pantallas y botones, y su sucursal.' },
        {
          tipo: 'lista',
          items: [
            'Arriba queda una franja **Viendo como … · solo lectura** y un borde de color alrededor de la pantalla.',
            '**No se guarda nada**: si tocás guardar, enviar o borrar, aparece el aviso de solo lectura.',
            'Los datos que ves son los que vos podés ver: sirve para revisar menús y permisos, no para leer lo que esa persona cargó.',
            '**Salir** te devuelve a tu sesión, en la ficha de esa persona.',
          ],
        },
        { tipo: 'tip', texto: 'No hace falta "ver como" un Admin: entra a todo.' },
      ],
    },
    {
      ancla: 'nuevo-usuario',
      titulo: 'Nuevo usuario',
      bloques: [
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Tocá **Nuevo usuario** y completá email, contraseña, nombre y rol.' },
            { texto: 'Si es una **cuenta de local**, elegí su **sucursal** (solo aparecen las que no tienen cuenta). El nombre del local se completa solo; corregilo si hace falta.' },
            { texto: 'Si el rol entra a Locales y no es una cuenta de local, elegí sus sucursales.' },
            { texto: 'Entra con lo que trae su rol. Lo puntual se ajusta después en su ficha.' },
          ],
        },
        { tipo: 'tip', texto: 'Al agregar un local en **Integraciones › Conexión Fudo**, el aviso trae **Asignarle un usuario**, que abre este alta con la sucursal elegida. En esa lista, cada local muestra **Asignar usuario** o **Ver cuenta**.' },
      ],
    },
  ],
}
