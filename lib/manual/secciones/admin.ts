import { Settings } from 'lucide-react'
import type { SeccionManual } from '../tipos'

export const admin: SeccionManual = {
  slug: 'admin',
  titulo: 'Administración',
  icono: Settings,
  area: 'administracion',
  roles: ['admin'],
  modulos: [],
  resumen: 'Gastos, ventas y conciliación, catálogo, usuarios, parámetros y tareas.',
  actualizado: '2026-12-30',
  pendiente: 'Esta sección viene del manual anterior. Se revisa módulo por módulo en próximas entregas; Compras y Fábrica tienen sus propias secciones.',
  novedades: [
    { fecha: '2026-12-30', texto: 'El **plan de cuentas** se cambia desde el sistema: en **Gastos › Plan de cuentas**, quien tiene **Editar el plan de cuentas** (hoy, el dueño) agrega, renombra, apaga, mueve y borra cuentas, y elige qué líneas del **Resumen por local** son variables o fijas. Cada cambio queda en el **Historial** y se puede deshacer.' },
    { fecha: '2026-12-30', texto: 'Una **forma de pago apagada** ya no se puede elegir en un gasto, un pago, un cobro o un gasto que se repite. Lo que ya la tenía queda igual.' },
    { fecha: '2026-12-29', texto: 'Si en Fudo **corrigen el importe de un pago** que ya se trajo, acá también se corrige. Si toca un **mes cerrado**, el gasto y sus pagos quedan como estaban y se corrigen juntos al reabrirlo: el aviso **Cambio de Fudo en espera** te dice qué mes reabrir.' },
    { fecha: '2026-12-28', texto: 'Si se **corta internet** al registrar un pago o al agregar una cuenta, la ventana queda abierta con lo que cargaste y te avisa. El pago pudo haber quedado guardado: antes de repetirlo, tocá **Cerrar y revisar** y fijate si ya figura. Después de pagar, el gasto dice **Actualizando** hasta que se ve el pago. Pasa lo mismo al cargar un gasto, un gasto que se repite, un cobro, una transferencia, un ingreso, una liquidación, un pedido a proveedor, un remito o una devolución.' },
    { fecha: '2026-12-28', texto: 'En **Gastos**, el filtro de cuenta tiene **buscador**: escribí «luz» o «alquiler» y elegí el rubro entero o una cuenta suelta. Al **Registrar pago**, si falta el banco o la caja, tocá **Agregar cuenta** ahí mismo y seguís con el pago como estaba.' },
    { fecha: '2026-12-28', texto: 'En **Tesorería**: al **Liquidar** un local podés **elegir las compras por fechas**; **Clientes** muestra en columnas cuánto debe cada uno según la antigüedad, con los totales abajo; y al transferir, ajustar o liquidar, las cuentas sin **saldo inicial** aparecen apagadas y dicen qué les falta.' },
    { fecha: '2026-12-28', texto: 'Al **Registrar pago** de un gasto en cuotas elegís **qué cuotas pagás**. Con cheque propio o E-Cheq se arma **un cheque por cuota**, con su fecha y su importe: solo ponés los números. En la **Agenda de pagos**, tildar una cuota tilda también las anteriores del mismo gasto.' },
    { fecha: '2026-12-28', texto: 'Al **Partir en cuotas** un gasto ya no hace falta la calculadora: **Completar** pone lo que falta, **En %** deja escribir porcentajes y **Armar iguales** arma cuotas iguales cada tantos días.' },
    { fecha: '2026-12-28', texto: 'En **Proveedores** hay una pestaña nueva, **Vincular Fudo**: junta los nombres que llegaron de Fudo y el sistema no pudo relacionar solo con un proveedor. El número al lado dice cuántos faltan.' },
    { fecha: '2026-12-28', texto: 'En **Clasificar Fudo** hay una pestaña nueva, **Proveedores**: vinculás cada nombre que viene de Fudo con su proveedor una sola vez, y desde ahí sus facturas se pueden **pagar juntas** en la Agenda. Vale para los gastos que ya están y para los que lleguen.' },
    { fecha: '2026-12-23', texto: 'En **Parámetros › Cuentas** ya no se elige la razón social: es siempre la de la **unidad** de la cuenta, y se ve debajo al elegirla. Se asigna una sola vez en **Unidades y razones sociales**.' },
    { fecha: '2026-12-23', texto: 'En la computadora, el botón al lado del logo ahora **achica el menú** en vez de esconderlo: queda una barra angosta con un ícono por sección. Pasá el mouse o hacé clic en un ícono para ver sus pantallas y entrar directo. Para volver al menú completo, tocá el mismo botón, debajo del logo.' },
    { fecha: '2026-12-22', texto: 'El **Resumen por local** se mira **por mes** y va **sin IVA**: a las ventas se les saca solo el IVA que figura en las facturas. Las compras de cada local a la fábrica salen de lo que la fábrica le facturó en Posberry, aunque el local no las haya cargado. Al final está el **Control de compras a la fábrica**: lo que vendió el mayorista contra lo que cargó cada local.' },
    { fecha: '2026-12-22', texto: 'En la **Liquidación semanal**, lo comprado a la churrería se liquida igual pero ya no se compara con Posberry, y debajo de la tabla aparecen los locales a los que la fábrica les facturó y **no cargaron la compra**.' },
    { fecha: '2026-12-22', texto: 'En la **Liquidación semanal**, cada local muestra también lo que la fábrica le facturó en **Posberry** esa semana. Si difiere en más de 1 % de lo que cargó en Fudo, aparece un aviso con las facturas (no frena la liquidación). El local de cada sucursal se elige en la ficha del cliente, en **Tesorería › Clientes**.' },
    { fecha: '2026-12-22', texto: 'El **Resumen por local** es ahora un **estado de resultados**: por local y para todo el grupo, **Ventas − Costos variables = Contribución marginal** (con su % de lo vendido) **− Gastos fijos = Resultado**. Cada gasto cae en la agrupación del tablero de su cuenta. Los gastos **sin clasificar** se muestran aparte y no se restan hasta que tengan cuenta.' },
    { fecha: '2026-12-22', texto: 'Goya e Ituzaingó cargan sus gastos **con el tipo de gasto** (la cuenta del plan) y dicen si ya los pagaron con la caja. Los pagados entran pagados; los demás quedan pendientes en la Agenda para que los pague Administración. Todos aparecen con **Revisar cuenta**: abrí el gasto y tocá **Confirmar la cuenta**, o cambiala y guardá.' },
    { fecha: '2026-12-22', texto: 'En **Gastos**, **Limpiar filtros** saca también el mes y muestra todo, como la Agenda de pagos. Al dar de alta un proveedor desde un gasto se puede elegir **Empleado (nómina)**, sin CUIT, para pagar sueldos. El motivo de **Sin factura** es opcional. En **Tesorería › Cuentas** está **Agregar cuenta**, y **Cerrar mes** recuerda que el mes anterior se cierra hasta el 10.' },
    { fecha: '2026-12-22', texto: 'En la **Liquidación semanal**, al liquidar elegís qué compras del local se pagan y la transferencia se completa con **Usar $…** (lo que falta menos el efectivo rendido). Se puede liquidar un local más de una vez por semana. El pago de una liquidación se anula desde la liquidación, no desde el gasto.' },
    { fecha: '2026-12-21', texto: 'El **Resumen por local** muestra las **ventas de la fábrica** (YA! FABRICA): todas las facturas del mayorista en Posberry, separadas en lo vendido **a clientes** y lo vendido **a los locales**. El total **Vendido** de arriba suma todo y aclara cuánto fue a los locales, porque eso después se vuelve a vender en cada local.' },
    { fecha: '2026-12-21', texto: 'En la **Agenda de pagos**, el total **A pagar** descuenta las notas de crédito, cada una solo hasta lo que se le debe a su mismo proveedor.' },
    { fecha: '2026-12-22', texto: 'La **Proyección de fondos** promedia las ventas de cada local **por medio de pago**, y cada medio entra los **días de acreditación** que le pongas en **Parámetros › Medios de pago** (por ejemplo, las tarjetas). Por eso las primeras semanas pueden traer menos ventas.' },
    { fecha: '2026-12-22', texto: 'En **Gastos**, **Descargar Excel** baja la lista con los filtros que tengas puestos, todas las páginas juntas, lista para abrir en Excel.' },
    { fecha: '2026-12-22', texto: 'Nuevo en **Tesorería › Cuentas**: **Registrar un ingreso**, para los aportes del socio y los préstamos. Suma al saldo de la cuenta donde entra la plata, con su cuenta del plan (Capital y aportes, Préstamos), y no va al resultado. Se anula como los demás movimientos.' },
    { fecha: '2026-12-22', texto: 'Cada gasto tiene su **Historial de cambios**, abajo en la ficha: quién cambió la cuenta, el monto, la fecha, el mes, el local, el proveedor, el comprobante, la forma de pago o el estado, y cuándo. Lo que hace sola la sincronización figura como **Sincronización de Fudo**.' },
    { fecha: '2026-12-20', texto: 'La **posición de IVA** suma las ventas facturadas de los **locales con Fudo**: el IVA de cada factura que emitieron, agrupado por local y día. Se traen solas, junto con los cobros de Fudo. Las facturas C (sin IVA) se muestran aparte. Goya e Ituzaingó (Posberry) todavía no entran.' },
    { fecha: '2026-12-20', texto: 'Nueva cuenta **Comprobantes solo para crédito fiscal** (1.4.01.03): la factura A se carga como cualquier gasto, con su neto e IVA, y suma en la **posición de IVA**, pero no es gasto, no aparece en la agenda ni en la proyección y no se paga. En Gastos se ven aparte, con el estado **Solo IVA** y el filtro de cuenta **Solo crédito fiscal**; al cargarlos no se pide forma de pago ni vencimiento, y sí el **neto y el IVA** (tiene que ser Factura A o su nota de crédito), porque es lo único que suma.' },
    { fecha: '2026-12-20', texto: 'Los locales que no usan Fudo (Goya, Ituzaingó) cargan sus **gastos en efectivo** desde su cuenta: entran pagados con la caja del local y **sin cuenta**, como los de Fudo, para que los clasifiques. En Gastos se filtran con el origen **Cargados por el local**. Se habilita con la acción **Cargar los gastos en efectivo de su local**, en la ficha de la cuenta del local.' },
    { fecha: '2026-12-18', texto: 'Nueva **Tesorería › Liquidación semanal**: el efectivo que rinde cada local y lo que transfiere desde su Mercado Pago pagan sus compras a la fábrica, y las cajas quedan al día. Lo que se paga de más queda a favor del local para la semana siguiente.' },
    { fecha: '2026-12-18', texto: 'Las **compras de los locales a la fábrica y a la churrería** que vienen de Fudo («Mayorista Ya! Chipacitos», «Ya! Mayorista», «Sucursal Ya! Chipacitos», «Churros Tubo») pasan a la cuenta **Compras internas**: ya no figuran como deuda en la agenda de pagos ni en la proyección, porque se pagan con la liquidación semanal. En Gastos se ven aparte y con el filtro de cuenta **Compras internas**.' },
    { fecha: '2026-12-16', texto: '**Cerrar mes** muestra un mes a la vez: tocá el nombre del mes para elegir cualquiera, sin pasar uno por uno. Abajo hay un **Historial** de todos los meses que dice en palabras qué pasó: cerró, reabrió, pidió que lo reabran, no lo reabrió. **Posición de IVA** usa el mismo selector de mes.' },
    { fecha: '2026-12-16', texto: 'En la computadora, el botón al lado del logo **oculta el menú** y deja más lugar para la pantalla. Para volver a verlo, tocá el mismo botón arriba a la izquierda. El sistema lo recuerda en ese navegador.' },
    { fecha: '2026-12-16', texto: 'Las **ventas de Goya e Ituzaingó** se traen de Posberry por día y medio de pago, igual que los cobros de Fudo: suman a la cuenta de cada medio y entran en la proyección. **Medios de Fudo** pasa a llamarse **Medios de pago**.' },
    { fecha: '2026-12-16', texto: 'En **Gastos** y en el **Resumen por local**, cada gasto suma en el **mes al que corresponde** (su período), no en el de la fecha de la factura: la luz de octubre facturada el 5/11 suma en octubre.' },
    { fecha: '2026-12-16', texto: 'Nuevo rol **Administración y Tesorería**: Gastos, Tesorería, los parámetros de plata y las facturas de Compras, sin ser Admin. Con la pantalla Gastos sola se ven los gastos; para cargarlos hace falta **Cargar y editar gastos**.' },
    { fecha: '2026-12-15', texto: 'Nuevo **Tesorería › Proyección**: lo que hay hoy en las cuentas, lo que entra y lo que vence en las próximas 6 semanas, y si alcanza la plata. Nuevo **Gastos › Posición de IVA**: el IVA de las compras contra el de las ventas del mayorista, por razón social y mes.' },
    { fecha: '2026-12-15', texto: 'En **Tesorería › Cuentas**, **Mover plata** ahora se llama **Transferir entre cuentas** (pedido de la reunión del 09-12): la rendición de efectivo, la transferencia, el depósito y la extracción se cargan igual que antes.' },
    { fecha: '2026-12-10', texto: 'Menú ordenado: en **Gastos**, **Cerrar mes** pasa al final, y **Tesorería** sigue como sección propia. En **Parámetros**, lo de Gastos y Tesorería va primero.' },
    { fecha: '2026-12-10', texto: 'Nuevo **Gastos › Cerrar mes**: un mes cerrado no se toca (ni gastos, ni pagos, ni cobros con fecha de ese mes). Para corregir algo se pide que lo reabran, con un motivo, y lo decide quien tiene **Reabrir meses** (hoy, el dueño). Lo que trae Fudo de un mes cerrado queda **En espera** y se elige a qué mes va.' },
    { fecha: '2026-12-10', texto: 'Nueva **Agenda de pagos** (reemplaza a Pendientes de pago): lo que hay que pagar ordenado por vencimiento. Elegí varios gastos del mismo proveedor, aunque sean de locales distintos, y pagalos juntos en un solo pago; la nota de crédito se descuenta sola. Si pagás una parte, se cubre de lo que vence antes a lo que vence después. Los débitos automáticos aparecen «a confirmar».' },
    { fecha: '2026-12-10', texto: 'Nuevo **Tesorería › Cuentas**: el saldo de cada caja, banco, Mercado Pago y tarjeta, calculado desde su saldo inicial. Desde ahí se registra **Transferir entre cuentas** (incluido el efectivo que un local le rinde a la fábrica) y **Ajustar saldo** contra lo que hay de verdad. **Parámetros › Cajas** pasa a llamarse **Cuentas**, con tipo, unidad y saldo inicial, y cada **forma de pago** tiene un tipo. La forma «Mixto» ya no existe.' },
    { fecha: '2026-12-08', texto: 'En **Nuevo gasto**: proveedor obligatorio con **Dar de alta** rápido, comprobante y número, neto e IVA en la Factura A (la unidad responsable inscripta suma sin IVA), período, vencimientos en cuotas, reparto entre unidades y aviso de **Puede estar repetido**. Un gasto ya no se borra: se **anula** con motivo.' },
    { fecha: '2026-12-08', texto: 'Nuevo en **Parámetros**: **Unidades y razones sociales** (con qué CUIT factura cada unidad y si es responsable inscripta) y **Clientes**. En **Proveedores**, cada uno puede tener cuenta por defecto, plazo de pago y plazos en cuotas, y un **Historial de cambios**. Los montos se escriben con puntos de miles solos (1.500.000,00).' },
    { fecha: '2026-12-04', texto: 'Cada **insumo de Compras** apunta ahora a un ítem del **Nomenclador**: en la ficha del insumo, **Ítem del nomenclador**. Si al dar de alta no elegís ninguno, se crea uno con el nombre del insumo y queda **a revisar** en el Nomenclador.' },
    { fecha: '2026-12-04', texto: 'En **Parámetros › Nomenclador › Fudo** decidís qué productos de Fudo sigue el sistema, local por local: los **vinculás** a un ítem del nomenclador o marcás que **no se controlan**. El catálogo de cada local se trae solo todos los días, y lo nuevo aparece arriba.' },
    { fecha: '2026-11-26', texto: 'Si entrás a **más de un área** (por ejemplo Administración y Locales), elegí en cuál estás en **Área**: arriba del menú en la computadora, debajo del encabezado en el celular. Qué ve cada rol y cada persona se maneja en **Parámetros › Roles** y **Usuarios** (sección del manual **Usuarios y roles**).' },
    { fecha: '2026-11-17', texto: 'Cuando sale una **versión nueva** del sistema aparece un cartel arriba. Guardá lo que estés cargando y tocá **Actualizar**.' },
    { fecha: '2026-10-23', texto: 'En **Catálogo** podés elegir el **ícono** de cada producto de fábrica. Si no elegís ninguno, sale solo del nombre.' },
  ],
  apartados: [
    {
      ancla: 'vision-general',
      titulo: 'Visión general',
      bloques: [
        { tipo: 'parrafo', texto: 'Como administrador tenés acceso completo a todos los módulos: pedidos, gastos, ventas Posberry, conciliación, catálogo, usuarios y configuración. El menú lateral agrupa los módulos por sección. En la computadora, el botón al lado del logo lo achica a una barra de íconos: cada ícono despliega las pantallas de su sección, y el mismo botón vuelve al menú completo.' },
      ],
    },
    {
      ancla: 'dashboard',
      titulo: 'Dashboard',
      bloques: [
        { tipo: 'parrafo', texto: 'Punto de partida del sistema. Muestra un resumen del día: pedidos activos, alertas y accesos rápidos a los módulos más usados.' },
      ],
    },
    {
      ancla: 'gastos',
      titulo: 'Gastos',
      bloques: [
        { tipo: 'parrafo', texto: 'En **Gastos** está todo lo que se gasta en cada local, venga de donde venga: lo que cargás acá, lo que nace de una factura de proveedor, lo que los locales cargan en **Fudo** y los gastos que se repiten. Los de Fudo y los que se repiten llevan una marca chica; el resto se trabaja igual.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Tocá **Nuevo gasto** y completá fecha, local, monto, proveedor, cuenta y forma de pago prevista. El **proveedor** es obligatorio: si no está, tocá **Dar de alta** (nombre, CUIT y su cuenta) y queda «a revisar» en Proveedores. Para pagar un **sueldo**, en **Dar de alta** elegí **Empleado (nómina)**: el CUIL es opcional y no aparece en Compras. Si un comprobante es **Sin factura**, el motivo es opcional. Si no hay proveedor (una compra en efectivo sin ticket), tildá **Sin proveedor** y contá por qué. Al elegir el proveedor se completan solas su cuenta y los vencimientos de su plazo.' },
            { texto: 'En **Comprobante** elegí Factura A, B, C, Nota de crédito, Ticket o Sin factura (con el motivo) y cargá el número con el punto de venta (0001-00001234). En una **Factura A** abrí **Neto, IVA e impuestos**: si la unidad es responsable inscripta, el gasto le suma sin IVA (las percepciones son crédito fiscal). Una **nota de crédito** resta y queda **A favor**: no se paga, se descuenta al pagarle una factura al proveedor. Un gasto que ya tiene pagos no se puede pasar a nota de crédito: primero anulá los pagos.' },
            { texto: '**Período** es el mes al que corresponde el gasto (por defecto, el de la fecha): la luz de octubre pagada en noviembre va en octubre. **Vence** lo propone el plazo del proveedor; con **Partir en cuotas** cargás varios vencimientos, que tienen que sumar el monto. Para no hacer cuentas: **Armar iguales** reparte el monto en las cuotas que digas, cada tantos días (los centavos van en la última); **Completar** le pone a una cuota lo que falta; y con **En %** escribís porcentajes en vez de importes.' },
            { texto: 'Para un gasto compartido (F.931, sindicato, servicios), tildá **Repartir entre unidades** y poné la parte de cada una en % o en $: tiene que dar el 100 % o el total.' },
            { texto: 'Antes de guardar, si hay otro gasto del mismo proveedor con el mismo número, o con el mismo importe a menos de 7 días, aparece **Puede estar repetido**: revisalo o tocá **Guardar igual**.' },
            { texto: 'En **Cuenta** escribí lo que es (luz, alquiler, nafta, sueldos…) y elegila de la lista: cada opción dice qué entra en ella. Abajo te explica qué significan el rubro, la categoría y la cuenta elegidos. Las que dicen **No es gasto** (retiros del socio, compra de una máquina, cuota de un préstamo) se cargan igual pero no suman en lo gastado. La de **Solo crédito fiscal** es para las facturas que se registran solo por su IVA: suman en la posición de IVA, no se pagan y no suman en lo gastado.' },
            { texto: 'Si ya está pagado, tildá **Ya está pagado**: pide la fecha del pago, la caja y, si querés, el comprobante.' },
            { texto: 'En **Factura o ticket** adjuntás las fotos o PDF del gasto (hasta 10 MB cada uno).' },
            { texto: 'Arriba de la lista elegís el período (por defecto, el mes actual), el estado, el local, el origen y la cuenta, y buscás por proveedor, cuenta, factura o pedido (sin importar las tildes). El filtro de cuenta tiene su propio buscador: podés elegir un rubro entero o una cuenta suelta. El link de la página guarda los filtros: lo podés compartir.' },
          ],
        },
        { tipo: 'parrafo', texto: '**Pagos.** Se pagan desde la **Agenda de pagos** (varios gastos juntos) o abriendo el gasto y tocando **Registrar pago**: forma de pago, la cuenta de la que sale la plata (solo las que corresponden: efectivo de una caja, transferencia de un banco o Mercado Pago; si no está, con **Agregar cuenta** la creás sin perder el pago), fecha, importe y comprobante. Si el gasto está en cuotas, arriba elegís **qué cuotas pagás**: viene marcada la primera que falta, y al marcar otra se marcan las anteriores, porque se pagan de la más vieja a la más nueva; **Todas** marca el resto. Si pagás una parte, el gasto queda **Parcial** con lo que falta, y en el gasto se ve qué cuota quedó pagada. Cada pago queda en el historial; si uno está mal, tocá **Anular** y contá por qué: deja de sumar pero no se borra. Si el pago cubría varios gastos, se anula entero. Para pagar con **cheques** mirá **Tesorería › Cheques**; con **tarjeta de crédito**, **Tarjetas de crédito** más abajo.' },
        { tipo: 'parrafo', texto: '**Gastos de Fudo.** La app trae los gastos que los locales cargan en Fudo al abrir Gastos o Pendientes, con el botón **Actualizar** y una vez por día. Lo que en Fudo está en **Cta. Cte.** entra como pendiente de pago (es deuda con el proveedor); lo pagado en efectivo entra pagado con la caja del local. Entran **Sin clasificar**: abrilos y elegí la cuenta (arriba de la lista hay un aviso con los que faltan). Acá se clasifican y se pagan; el monto, la fecha y el proveedor se corrigen en Fudo. La app **nunca cambia nada en Fudo**: si pagás acá, en Fudo sigue figurando impago.' },
        { tipo: 'parrafo', texto: '**Gastos que se repiten** (alquiler, sueldos, servicios): en **Gastos › Que se repiten** cargás el gasto una vez y la app lo crea cada mes como pendiente de pago, siempre con fecha del día 1. Vos elegís **qué día vence** y si es **de ese mes** o **del mes siguiente** (si el mes es más corto, vence el último día). **Desde** y **Hasta** cuentan por mes entero. Si el monto cambia todos los meses (luz, agua), nace con el monto del mes anterior y marcado **monto a confirmar** hasta que lo confirmes o lo corrijas. Si un mes no corresponde, eliminá ese gasto: queda anulado y no se vuelve a generar.' },
        { tipo: 'parrafo', texto: '**Anular.** Un gasto no se borra: abrilo, tocá **Anular gasto** y contá por qué. Deja de sumar y queda en el historial con quién, cuándo y el motivo. Si tiene pagos, primero anulá los pagos. Cambiar un gasto que ya tiene pagos también pide un motivo, salvo ponerle la cuenta por primera vez a uno de Fudo o cargado por el local: eso no cambia la plata.' },
        { tipo: 'parrafo', texto: '**Descargar Excel.** Arriba en Gastos, **Descargar Excel** baja la lista con los filtros que tengas puestos (fechas, estado, local, cuenta, origen, búsqueda), todas las páginas juntas. Trae fecha, mes, local, proveedor, cuenta, comprobante, neto, IVA, total, estado, pagado, saldo y origen; las notas de crédito van en negativo, así las sumas dan lo mismo que la app.' },
        { tipo: 'parrafo', texto: '**Historial de cambios.** Abajo en la ficha del gasto, tocá **Historial de cambios**: muestra cada cambio de cuenta, monto, fecha, mes, local, proveedor, comprobante, forma de pago o estado, con el valor de antes tachado, el nuevo, quién y cuándo. Lo que cambió la sincronización sola (por ejemplo, la cuenta que pone una equivalencia) figura como **Sincronización de Fudo**, igual que los gastos que trae y los pagos que actualiza. La sección aparece solo si podés pagar gastos o ver Tesorería.' },
        { tipo: 'parrafo', texto: '**Proveedores de Fudo.** Fudo manda el nombre del proveedor como texto. En **Clasificar Fudo › Proveedores** elegís una sola vez qué proveedor es cada nombre (si no existe, **Dar de alta**), y todos sus gastos quedan a su nombre: los que ya están, también los de meses cerrados, y los que lleguen. No cambia importes, fechas, cuentas ni pagos. Si el nombre no es de un proveedor (Cadetería interna, Logística), marcá **No es un proveedor**: esos gastos se pagan de a uno. Si te equivocaste, tocá **Deshacer** en el aviso que aparece al guardar, o elegí otro más tarde: lo que ya se pagó desde la app queda como estaba. Los que faltan también están en **Proveedores › Vincular Fudo**, con el número de pendientes en la pestaña: conviene mirarla cada tanto, porque ahí cae todo nombre nuevo que no coincide con un proveedor.' },
        { tipo: 'parrafo', texto: '**Compras internas.** Lo que un local le compra a la fábrica o a la churrería (en Fudo: «Mayorista Ya! Chipacitos», «Ya! Mayorista», «Sucursal Ya! Chipacitos», «Churros Tubo») va a la cuenta **Compras internas**. Es un costo del local y suma en su Resumen por local, pero no es plata que se le deba a un proveedor: se paga con la **liquidación semanal**. Por eso no aparece en la agenda de pagos, ni en la proyección, ni en **Pendiente de pago**, y en **Gastado en el período** se muestra aparte. Para verlas, elegí la cuenta **Compras internas (a la fábrica)** arriba de la lista. Si un nombre de Fudo está mal clasificado, cambialo en **Clasificar Fudo**. Desde la ficha se puede pagar a mano con **Registrar pago** (avisa que es una compra a la fábrica): hacelo solo si esa compra no va a entrar en una liquidación, porque si no la plata se cuenta dos veces.' },
        { tipo: 'parrafo', texto: '**Pendientes de pago** pasó a ser la **Agenda de pagos** (ver abajo).' },
        { tipo: 'parrafo', texto: '**Cada gasto suma en el mes al que corresponde** (su período), no en el de la fecha de la factura: la luz de octubre facturada el 5/11 suma en octubre, en la lista de Gastos y en el Resumen por local. Si elegís un rango de días, cuenta el mes entero de esos días. Lo pagado sí se cuenta por la fecha del pago.' },
        { tipo: 'parrafo', texto: 'En **Resumen por local** ves cuánto vendió y cuánto ganó cada sucursal en un mes, como un **estado de resultados**: **Ventas − Costos variables = Contribución marginal** (y qué % de lo vendido es) **− Gastos fijos = Resultado**. Arriba está **Todo el grupo**; abajo, cada local con lo principal en el encabezado (tocalo para ver el detalle). Si filtrás un local, se abre solo. El mes se elige arriba: abre en el último **cerrado** (si no hay ninguno, en el anterior). El mes en curso también se puede elegir y dice **parcial**. No tiene en cuenta el stock: si un local compró de más para el mes siguiente, este mes le da menos resultado.' },
        { tipo: 'parrafo', texto: '**De dónde sale cada número.** Las ventas, de Fudo (con ventas, ticket promedio y medio de pago); las de Goya e Ituzaingó, de Posberry; las de **YA! FABRICA**, de las facturas del mayorista en Posberry (las notas de crédito restan), separadas en lo vendido **a clientes** y **a los locales**. Los gastos caen en la agrupación del tablero de su cuenta (el de locales para los locales y la churrería; el de fábrica para la fábrica, el depósito y la administración), y cada agrupación es **variable** (compras a la fábrica, otras compras, comisiones, materia prima, combustible y fletes) o **fija** (sueldos, cargas sociales, alquiler, servicios, impuestos y demás). Lo que no es gasto (retiros, inversiones, cuotas de préstamos) va en **Fuera del resultado**. ' },
        { tipo: 'parrafo', texto: '**Sin IVA.** Se saca solo el IVA que figura en una factura; lo que no tiene factura va completo. En los locales con Fudo, a lo cobrado se le resta el IVA de sus comprobantes (lo ves en el detalle: **Cobrado**, **IVA facturado** y **Ventas sin IVA**). En la fábrica, las facturas van por el neto y los comprobantes sin factura (PSP), por el total. Goya e Ituzaingó van con lo cobrado, IVA incluido, y un aviso: Posberry no nos pasa el IVA de esas ventas. Lo mismo un local sin facturas de Fudo importadas en ese mes.' },
        { tipo: 'parrafo', texto: '**Compras a fábrica.** Son las facturas de Posberry al cliente «Suc. …» de cada local (se vincula en **Tesorería › Clientes**). Reemplazan a las que el local cargó en Fudo, así no se cuentan dos veces ni falta el costo del que no las cargó. Se conserva lo comprado a la churrería y a otros locales. Si la fábrica no le facturó nada en el mes, el local tiene un aviso: su resultado no incluye el costo de la mercadería.' },
        { tipo: 'parrafo', texto: '**Sin clasificar.** Un gasto sin cuenta, o con una cuenta que no tiene lugar en el tablero, se muestra aparte en amarillo y **no se resta** del resultado. Abrilo para ver cuáles son, clasificalos en **Gastos** (o en **Clasificar Fudo**) y el resultado se completa.' },
        { tipo: 'parrafo', texto: '**Compra interna.** Lo que la fábrica les vende a los locales suma en las ventas de la fábrica, y cada local lo resta en **Compras a fábrica**. Son las mismas facturas, así que en **Todo el grupo** se compensan. Lo facturado a «Suc. Fábrica» se muestra aparte y no suma, hasta definir qué es. Las ventas sin IVA y las facturas de Posberry las ve quien puede ver Tesorería, y Gerencia Directiva ve los totales; sin ese permiso, las ventas y el resultado no se muestran.' },
        { tipo: 'parrafo', texto: '**Control de compras a la fábrica.** Al final del Resumen, mes por mes: lo que el mayorista le vendió a cada local (Posberry) contra lo que el local cargó como compra (Fudo), por el total de los comprobantes y sin churros. Tienen que dar igual. El triángulo marca las diferencias de más de 1 %, y **Nada cargado**, al local que no cargó ninguna compra. Es un aviso: no cambia el resultado.' },
        { tipo: 'parrafo', texto: '**Plan de cuentas.** En **Gastos › Plan de cuentas** está el plan completo, con lo que entra en cada cuenta y un buscador. Lo cambia solo quien tiene **Editar el plan de cuentas** (ver la sección **Plan de cuentas** de esta ayuda).' },
        {
          tipo: 'estados',
          dominio: 'gastos',
          estados: [
            { estado: 'Pendiente de pago', texto: 'Todavía no se pagó nada.' },
            { estado: 'Parcial', texto: 'Se pagó una parte: el resto sigue en Pendientes.' },
            { estado: 'Pagado', texto: 'Está saldado.' },
            { estado: 'A favor', texto: 'Una nota de crédito: plata a favor con el proveedor. No se paga y resta en los totales.' },
            { estado: 'Anulado', texto: 'Se anuló con motivo (o se canceló en Fudo). No suma en ningún total, pero queda en la lista con el filtro Anulados y en el historial.' },
          ],
        },
        {
          tipo: 'queHagoSi',
          casos: [
            { situacion: 'Un gasto de Fudo dice "Revisar"', camino: 'Cambió en Fudo después de que lo pagaste acá (se canceló, ya no figura o bajó el monto). Abrilo, mirá los pagos y anulá el que no corresponda.' },
            { situacion: 'Aparece "no se pudo actualizar" con una sucursal', camino: 'Fudo no respondió para ese local (o sus credenciales no andan). Sus gastos se ven como estaban la última vez. Avisá al admin técnico si sigue.' },
            { situacion: 'No puedo eliminar un gasto', camino: 'Si salió de una factura, se anula la factura; si viene de Fudo, se anula en Fudo; si tiene pagos, primero anulalos.' },
          ],
        },
      ],
    },
    {
      ancla: 'gastos-agenda',
      titulo: 'Agenda de pagos',
      bloques: [
        { tipo: 'parrafo', texto: 'En **Gastos › Agenda de pagos** está todo lo que falta pagar, un renglón por vencimiento: **Vencido**, **Vence esta semana**, **Más adelante** y, aparte, las notas de crédito **A favor**. Arriba, el total a pagar, lo vencido y lo que hay a favor. El total **A pagar** ya descuenta las notas de crédito, pero cada una solo hasta lo que se le debe a su mismo proveedor: si a ese proveedor no se le debe nada, no descuenta. Filtrá por proveedor, local o forma de pago, o buscá por proveedor, cuenta o factura.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Tildá los vencimientos que vas a pagar. Tienen que ser **del mismo proveedor** (pueden ser de locales distintos); un gasto sin proveedor se paga solo. Si es de Fudo y sí tiene proveedor, vinculalo en **Clasificar Fudo › Proveedores**. Abajo aparece el total elegido.' },
            { texto: 'Si el proveedor tiene una **nota de crédito**, tildala también: se descuenta entera de lo que pagás.' },
            { texto: 'Tocá **Pagar**. Elegí la forma de pago y la cuenta; el importe viene con el total. En **Qué cancelás con este pago** ves, gasto por gasto, cuánto va a cada uno, si queda pagado, qué cuotas cubre o cuánto falta: si pagás menos, se cubre de lo que vence antes a lo que vence después, y lo que falta queda pendiente. Con **Elegir cuánto a cada uno** lo repartís a mano. Al registrarlo, la ventana muestra lo que cancelaste y cuánto le quedás debiendo; cerrala con **Listo**.' },
            { texto: 'Si el proveedor tiene **saldo a favor**, aparece **Usar … que el proveedor tiene a favor**: se descuenta del importe. También podés pagar solo con la forma **Saldo a favor**.' },
            { texto: 'Si la cuenta tiene un **ajuste de saldo** posterior a la fecha del pago, te avisa: el pago cambia el saldo desde esa fecha.' },
          ],
        },
        { tipo: 'parrafo', texto: '**Pagar a un proveedor sin elegir facturas.** Tocá **Pagar a un proveedor**, arriba. Elegí a quién (la lista muestra cuánto se le debe y cuánto está vencido) y poné **Cuánto le pagás**, o tocá **Todo**. Se cancela de lo que vence antes a lo que vence después, cuota por cuota, y sus notas de crédito se descuentan solas. Debajo del importe, **Qué cancelás con este pago** cambia mientras escribís y dice qué gastos quedan pagados y cuáles en parte. Para verlo más adelante, abrí cualquiera de esos gastos y, en su pago, tocá **Ver qué canceló ese pago**. Los gastos sin proveedor no aparecen ahí: se pagan de a uno, desde la agenda.' },
        { tipo: 'parrafo', texto: '**Débito automático.** En **Gastos › Que se repiten**, un gasto con la forma **Débito automático** pide la cuenta de la que se debita. En la agenda aparece **Débito a confirmar**: cuando lo ves en el banco, tocá **Confirmar débito** (ya viene con la forma y la cuenta). Si rebotó, anulá ese pago desde el gasto.' },
      ],
    },
    {
      ancla: 'tesoreria-cuentas',
      titulo: 'Tesorería › Cuentas',
      bloques: [
        { tipo: 'parrafo', texto: 'En **Tesorería › Cuentas** está cuánta plata hay en cada caja, banco, Mercado Pago y tarjeta, agrupadas por unidad. El saldo **no se carga a mano**: sale del **saldo inicial** de la cuenta más todo lo que pasa en el sistema desde esa fecha (pagos de gastos, cobros, lo que cobran los locales en Fudo, movimientos entre cuentas y ajustes). Lo anterior al saldo inicial no suma. Arriba ves lo **Disponible** (todo menos las tarjetas), el **Efectivo en cajas** y lo que hay que pagar de **tarjeta**.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Primero, cada cuenta necesita su **saldo inicial**: lo que había **al empezar** un día, con esa fecha. Se carga en **Parámetros › Cuentas**. Desde ese día suma todo (también lo de ese mismo día); lo anterior, no. Hasta que lo tenga, en Tesorería dice **Cargá el saldo inicial** y, al transferir, ajustar o liquidar, la cuenta aparece apagada. Para sumar una cuenta nueva, tocá **Agregar cuenta** arriba.' },
            { texto: 'Tocá una cuenta para ver sus movimientos del mes, con lo que **queda** después de cada uno. Filtrá por tipo (pagos, movimientos, ajustes) y cambiá de mes con las flechas.' },
            { texto: '**Transferir entre cuentas**: elegí qué es (**Rendición de efectivo** de un local a la fábrica, **Transferencia**, **Depósito** de una caja al banco o **Extracción**), de qué cuenta sale, en cuál entra, el importe y la fecha. Antes de guardar te muestra cómo quedan las dos cuentas.' },
            { texto: '**Ajustar saldo**: contá la caja o mirá el home banking, elegí la cuenta y la fecha del conteo y poné el **saldo real**. La app te muestra cuánto dice el sistema y la diferencia; con el motivo, el saldo pasa a ser el real. Si coincide, guardalo igual: queda como control y la cuenta muestra la fecha del **último ajuste**.' },
            { texto: '**Registrar un ingreso**: para la plata que entra desde afuera, como un **aporte del socio** o un **préstamo**. Elegí en qué cuenta entra, de dónde viene (la cuenta del plan: **Capital y aportes** para un aporte, **Préstamos del socio** o **Préstamos bancarios y de billeteras** para un préstamo, o cualquier otra que haya en **Deudas financieras**), la fecha y el importe. Suma al saldo de la cuenta y no cuenta como venta ni entra en el resultado. Lo que sale para el socio (**retiros**) y las **cuotas** de un préstamo se cargan como gasto, con la cuenta del plan que corresponde (Retiros del socio, Préstamos o Intereses de préstamos).' },
            { texto: 'Un movimiento o un ajuste mal cargado se **anula** desde el detalle de la cuenta (tocá **Anular** y contá por qué): deja de sumar, pero se sigue viendo tachado y queda en el historial.' },
          ],
        },
        { tipo: 'parrafo', texto: 'Un pago descuenta de su cuenta solo si la forma coincide con el tipo de la cuenta: efectivo de una caja; transferencia y débito automático de un banco o Mercado Pago; tarjeta de la tarjeta. Si no coincide (por ejemplo, un pago con débito que Fudo cargó en la caja del local), no descuenta de ninguna y arriba aparece el aviso **pagos no descuentan de ninguna cuenta**: tocá **Ver cuáles** para abrir cada gasto. Los pagos con **cheque** o en **cuenta corriente** no mueven ninguna cuenta al registrarse: el cheque propio descuenta del banco cuando lo marcás **Se debitó**, y el de terceros suma cuando lo depositás (ver **Tesorería › Cheques**). La tarjeta muestra lo que se **debe**. Para ver Tesorería hace falta el permiso **Ver cuentas, saldos, cheques y cobros**; para transferir entre cuentas, ajustar y editar cuentas, **Registrar cobros, movimientos, ajustes y cheques**.' },
        {
          tipo: 'queHagoSi',
          casos: [
            { situacion: 'No me deja transferir a una cuenta', camino: 'Las dos cuentas necesitan saldo inicial y la fecha no puede ser anterior a él. La rendición de efectivo va de una caja a otra; el depósito, de una caja a un banco; la extracción, al revés.' },
            { situacion: 'El saldo no coincide con el banco', camino: 'Revisá los movimientos del mes en el detalle de la cuenta. Si falta algo que no está en el sistema (una comisión, un débito), hacé un **Ajuste de saldo** con el motivo.' },
          ],
        },
      ],
    },
    {
      ancla: 'tesoreria-cheques',
      titulo: 'Tesorería › Cheques',
      bloques: [
        { tipo: 'parrafo', texto: 'En **Tesorería › Cheques** se sigue cada cheque hasta que se cobra. Hay dos pestañas: **Propios a vencer** (los que emitimos, con Cheque o E-Cheq) y **Cartera de terceros** (los que nos dieron). Cada cheque tiene su **historial de cambios**.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: '**Pagar con cheques propios**: en la **Agenda de pagos** (o en el gasto) tocá **Registrar pago**, elegí **Cheque** o **E-Cheq** y el **banco de los cheques**. Si el gasto está en cuotas, aparece **un cheque por cuota** con su fecha y su importe, y solo falta el número de cada uno (una cuota vencida va con la fecha del pago). Si no, cargá el cheque con su número, la fecha en que se cobra y el importe. Podés cambiar lo que haga falta; con **Agregar otro cheque** sumás más. El importe del pago es la suma de los cheques.' },
            { texto: 'El gasto queda **pagado al entregar** el cheque, pero el banco **no baja** hasta que lo marques. Cuando lo veas en el home banking, en **Propios a vencer** tocá **Se debitó** y poné la fecha: desde ese día descuenta del banco. Arriba están los que se cobran en los **próximos 7 días**; después, el resto por día, con el total de cada día y de cada banco.' },
            { texto: '**Pagar con cheques de terceros**: en **Registrar pago** elegí **Cheque de terceros** y tildá los de la cartera. Ves lo elegido contra lo que hay que pagar: si sobra, queda **a favor del proveedor** para el próximo pago; si falta, el resto queda pendiente. El cheque pasa a **Endosado**.' },
            { texto: '**Depositar** un cheque de la cartera: tocá **Depositar**, elegí el banco y la fecha. Desde ese día suma al banco.' },
            { texto: 'Los cheques que te dan los clientes entran a la cartera cuando registrás el cobro en **Tesorería › Cobros**. Uno cargado por error se saca anulando ese cobro.' },
          ],
        },
        {
          tipo: 'queHagoSi',
          casos: [
            { situacion: 'Rechazaron un cheque propio', camino: 'Tocá **Lo rechazaron**, poné la fecha y el motivo. Vuelve a deberse **solo su importe**: los otros cheques del pago siguen igual y el gasto vuelve a la **Agenda de pagos** por lo que falta.' },
            { situacion: 'Rechazaron un cheque de terceros que endosamos', camino: 'Tocá **Lo rechazaron**. Si el pago había dejado saldo a favor, se descuenta primero de ahí; el resto vuelve a deberse en los gastos, empezando por el que vence más tarde. Si ese saldo a favor ya se usó en otro pago, la app te pide anular primero ese pago.' },
            { situacion: 'Rechazaron un cheque que ya depositamos', camino: 'Tocá **Lo rechazaron**: se descuenta del banco en la fecha del rechazo. Lo de antes no cambia.' },
            { situacion: 'Quiero anular un pago con cheques', camino: 'Anulalo desde el gasto: los cheques propios quedan anulados y los de terceros vuelven a la cartera. Si un cheque propio ya se debitó, el pago no se anula; si el banco lo devolvió, hacé un **Ajuste de saldo**.' },
          ],
        },
      ],
    },
    {
      ancla: 'tesoreria-tarjetas',
      titulo: 'Tarjetas de crédito',
      bloques: [
        { tipo: 'parrafo', texto: 'Cada tarjeta es una cuenta de tipo **Tarjeta** en **Parámetros › Cuentas**, con su banco emisor y, si querés, su **día de cierre**. Su saldo es lo que se **debe**: las compras lo suben y el pago de cada resumen lo baja.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: '**Pagar con tarjeta**: en **Registrar pago** elegí **Tarjeta de credito**, la tarjeta y en cuántas **cuotas** (de 1 a 24). La app te muestra las cuotas: arrancan en el resumen del mes siguiente, o en el del mismo mes si la compra es antes del día de cierre. Si no da justo, la diferencia de centavos va en la última.' },
            { texto: 'El gasto queda **pagado** y **entero en su mes**; la deuda pasa a la tarjeta. En la ficha del gasto dice «Pagado con <tarjeta> en N cuotas», con cada cuota y si ya se pagó.' },
            { texto: '**Pagar el resumen**: en la **Agenda de pagos**, arriba, están los **Resúmenes de tarjeta** por mes. Tocá **Pagar resumen**, elegí de qué cuenta sale la plata y la fecha. Vienen tildadas las cuotas de ese mes; podés sumar o sacar. El pago es la suma de las cuotas elegidas: sale de la cuenta y baja lo que se debe de la tarjeta.' },
            { texto: '**Deuda anterior**: lo que la tarjeta ya debía cuando la cargaste (la **Deuda inicial**) no tiene cuotas en el sistema. Aparece en la agenda como **Deuda anterior <tarjeta>** y en **Pagar resumen** hay un campo para pagar una parte o todo, junto con las cuotas del mes si querés. Cuando se termina de pagar, desaparece.' },
          ],
        },
        {
          tipo: 'queHagoSi',
          casos: [
            { situacion: 'Cargué mal el pago de un resumen', camino: 'Anulalo desde **Tesorería › Cuentas**, en la tarjeta o en la cuenta de la que salió: sus cuotas vuelven a quedar pendientes.' },
            { situacion: 'Quiero anular una compra con tarjeta', camino: 'Anulá el pago desde el gasto. Si alguna cuota ya se pagó en un resumen, primero anulá ese pago del resumen.' },
            { situacion: 'El resumen trae intereses o impuestos', camino: 'Cargalos como un gasto aparte y pagalos con el resumen o como corresponda.' },
          ],
        },
      ],
    },
    {
      ancla: 'gastos-cerrar-mes',
      titulo: 'Cerrar mes',
      bloques: [
        { tipo: 'parrafo', texto: 'En **Gastos › Cerrar mes** se ve un mes a la vez. Cambiá con las flechas o tocá el nombre del mes para elegir cualquiera: en la grilla, cada mes dice si está **cerrado** o tiene un **pedido** para reabrir. La regla es cerrar el mes anterior **hasta el día 10** (el sistema lo recuerda, pero no lo cierra solo). Abajo, el **Historial** junta todo lo que pasó con los meses (quién cerró, reabrió o pidió reabrir, cuándo y por qué), lo más nuevo arriba; **Solo** muestra el del mes elegido. Cuando un mes está **cerrado**, nadie carga, cambia, anula ni paga un gasto de ese mes, y no se registra ni anula ningún pago, cobro, movimiento, ajuste o cheque con fecha en ese mes. Así los números que ya se pasaron al contador no cambian solos. Cerrar es de **Cerrar meses**, que viene con Admin; reabrir es de **Reabrir meses**, que es del dueño. Las dos son **acciones reservadas**: se dan o se quitan a cada persona en **Usuarios** (no al rol) y solo quien tiene una la puede dar o sacar: **Reabrir meses** la da el dueño.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: '**Cerrar**: elegí el mes y tocá **Cerrar mes**. Si quedan cosas por revisar (gastos de Fudo en espera, gastos sin cuenta), te lo avisa; podés cerrar igual. Queda quién y cuándo lo cerró.' },
            { texto: '**Pedir que lo reabran**: en un mes cerrado tocá **Pedir que lo reabran** y contá por qué. Le llega a quien tiene **Reabrir meses** (campanita y aviso en el celular). Mientras espera, podés **Cancelar el pedido**. La respuesta te llega a la campanita y queda arriba en **Cerrar mes**: si lo reabrieron, el aviso te recuerda volver a cerrarlo cuando termines.' },
            { texto: '**Responder un pedido** (quien tiene **Reabrir meses**): arriba aparecen los pedidos. **Reabrir** lo reabre con el motivo del pedido; **No reabrir** pide por qué y se lo avisa a quien lo pidió. También se puede reabrir un mes sin pedido, con **Reabrir** y el motivo. Todo queda en el **Historial**; después de corregir, se vuelve a cerrar.' },
            { texto: 'En un gasto vale su **período** (el mes al que se imputa), no la fecha: un gasto con fecha 30/10 imputado a noviembre se puede cargar con octubre cerrado. Un gasto de octubre sí se puede **pagar en diciembre**: el pago es de diciembre.' },
            { texto: 'Los formularios avisan antes de guardar si la fecha cae en un mes cerrado.' },
          ],
        },
        { tipo: 'parrafo', texto: '**Lo que trae Fudo de un mes cerrado.** Un gasto nuevo queda **En espera**: no suma en ningún total, no aparece en la agenda y no se puede pagar. En **Gastos** aparece el aviso y el filtro **En espera**: abrí el gasto y elegí a qué mes va. Si lo mandás a otro mes, la fecha pasa al día 1 de ese mes, la de Fudo queda en las observaciones y sus pagos se registran ahí. Si Fudo **cambia** un gasto o un pago de un mes cerrado (monto, fecha, el importe de un pago, o lo cancela), queda **Cambio de Fudo en espera**: el gasto y sus pagos esperan juntos y se corrigen solos en la próxima actualización después de reabrir el mes. El aviso del gasto nombra el mes que hay que reabrir, que puede ser el del pago. Los **cobros** de Fudo de un mes cerrado se guardan igual, porque vienen de Fudo, y **Tesorería › Cuentas** lo avisa para que revises esos saldos.' },
        {
          tipo: 'queHagoSi',
          casos: [
            { situacion: 'Me dice «El mes … está cerrado» al guardar', camino: 'La fecha (o el período del gasto) cae en un mes cerrado. Si de verdad va en ese mes, pedí que lo reabran en **Gastos › Cerrar mes**; si no, cambiá la fecha.' },
            { situacion: 'Un gasto de Fudo quedó en espera y va en su mes', camino: 'Pedí que reabran ese mes; cuando esté abierto, abrí el gasto y elegí el mismo mes. Después volvé a cerrarlo.' },
            { situacion: 'Llegó tarde una factura de un mes ya cerrado', camino: 'Cargala imputada al mes abierto que corresponda, o pedí que reabran el mes si tiene que ir ahí.' },
            { situacion: 'Una persona no tiene que cerrar meses', camino: 'En **Usuarios**, abrí su ficha y destildá **Cerrar meses** en **Acciones reservadas**. Solo lo puede hacer alguien que cierra meses.' },
          ],
        },
      ],
    },
    {
      ancla: 'gastos-iva',
      titulo: 'Posición de IVA',
      bloques: [
        { tipo: 'parrafo', texto: 'En **Gastos › Posición de IVA** está, por razón social y mes, el IVA de las ventas contra el de las compras, y cuánto queda **a pagar** o **a favor**. Es una guía para la gestión, **no la liquidación del contador**. Cambiá de mes con las flechas, o tocá el nombre del mes para ir directo a cualquiera.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: '**IVA de las compras (crédito)**: el IVA y las percepciones de IVA de las facturas A cargadas en Gastos, por el mes al que se imputan, menos las notas de crédito.' },
            { texto: '**IVA de las ventas (débito)**: el de las facturas del mayorista que llegan de Posberry, menos sus notas de crédito. Las ventas «sin factura» no llevan IVA y se muestran aparte.' },
            { texto: 'Las ventas de los **locales con Fudo** entran con el IVA de cada factura que emitieron, agrupadas por local y día (por ejemplo «Ventas de YA! CORDOBA (Fudo) · 45 comprobantes»). Se traen solas con los cobros de Fudo. Las facturas C no llevan IVA y se muestran aparte. Goya e Ituzaingó todavía no entran.' },
            { texto: 'Tocá **Ventas** o **Compras** para ver cada comprobante. Una compra abre el gasto.' },
          ],
        },
        {
          tipo: 'queHagoSi',
          casos: [
            { situacion: 'Dice que hay facturas sin el IVA separado', camino: 'Se cargaron sin desglose y no suman al crédito. Tocá el aviso, abrí cada una y completá neto, IVA y percepciones.' },
            { situacion: 'Aparece «Sin razón social asignada»', camino: 'Esas unidades no tienen razón social. Asignala en **Parámetros › Unidades y razones sociales** para separar el IVA de cada una.' },
          ],
        },
      ],
    },
    {
      ancla: 'integraciones-posberry',
      titulo: 'Integraciones › Conexión Posberry',
      bloques: [
        { tipo: 'parrafo', texto: 'Las claves de la API de Posberry. Solo las ve y las cambia un administrador. En Posberry se sacan en **Apps Externas**: tocá **Ver** en la integración y copiá el **API Key** y el **API Secret**.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: '**Mayorista**: la cuenta de Posberry del mayorista. De ahí salen las facturas y los clientes de Tesorería › Clientes. Tocá **Cargar claves** (o **Cambiar claves**), pegá las dos y tocá **Probar y guardar**: si Posberry las rechaza, no se guardan.' },
            { texto: '**Locales con Posberry**: los locales que venden con Posberry en vez de Fudo (Goya, Ituzaingó). Tocá **Conectar un local**, elegilo y pegá sus claves. Se van a usar en la liquidación semanal.' },
          ],
        },
        {
          tipo: 'queHagoSi',
          casos: [
            { situacion: 'Regeneraron el secret en Posberry', camino: 'El anterior deja de andar: tocá **Cambiar claves** y cargá el nuevo.' },
            { situacion: 'Tesorería › Clientes dice que falló la importación', camino: 'Mirá acá si Posberry rechazó las claves y cargalas de nuevo.' },
          ],
        },
      ],
    },
    {
      ancla: 'tesoreria-clientes',
      titulo: 'Tesorería › Clientes (cuenta corriente)',
      bloques: [
        { tipo: 'parrafo', texto: 'Cuánto debe cada cliente del mayorista y desde cuándo. **Las facturas vienen solas de Posberry**: Martín sigue facturando allá y acá no se cargan. Se traen al abrir la pantalla (si pasaron más de 10 minutos), con **Actualizar** y todas las mañanas. Los **cobros** se registran acá.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Arriba: **A cobrar** (lo que deben todos), **De más de 30 días** y **A cuenta** (lo cobrado que todavía no se aplicó a ninguna factura).' },
            { texto: 'Cada cliente muestra su saldo y cuánto debe según la antigüedad (0 a 15, 16 a 30, 31 a 60 y más de 60 días). En la computadora es una tabla con los totales abajo: tocá el título de una columna para ordenar. Si pasó su **límite de crédito** de Posberry, aparece en rojo. Por defecto se ven los que tienen saldo; **Todos** muestra el resto y **Sucursales**, las sucursales.' },
            { texto: 'Tocá un cliente para ver su ficha: lo que debe (factura por factura), sus cobros y los últimos comprobantes de Posberry.' },
            { texto: 'En la ficha de una sucursal («Suc. …») está **Local en el sistema**: el local al que corresponde. Viene elegido por el nombre; cambialo si no es el que va. La **Liquidación semanal** lo usa para comparar lo que el local cargó en Fudo con lo que le facturó la fábrica.' },
            { texto: 'En la ficha, **Registrar cobro** abre el cobro con el cliente elegido y la unidad en **YA! FABRICA** (el mayorista cobra desde Fábrica). Abajo aparece **Qué facturas cancela**: se proponen todas, primero las notas de crédito y después de la más vieja a la más nueva. Destildá las que no correspondan (por ejemplo, si el detalle del cheque dice otras). Lo que sobra queda **a cuenta** del cliente.' },
          ],
        },
        {
          tipo: 'queHagoSi',
          casos: [
            { situacion: 'Un cobro quedó a cuenta y ya sé qué facturas paga', camino: 'En la ficha del cliente, tocá **Aplicar a facturas** en ese cobro (o **Aplicar lo que está a cuenta**) y elegí las facturas.' },
            { situacion: 'Apliqué un cobro a la factura equivocada', camino: 'En la ficha, tocá la **X** al lado de esa factura dentro del cobro: lo aplicado vuelve a quedar a cuenta y lo podés aplicar de nuevo.' },
            { situacion: 'Una factura dice «Se anuló en Posberry»', camino: 'Se anuló allá después de que le aplicaste un cobro: la plata quedó a cuenta del cliente. Aplicala a otra factura.' },
            { situacion: 'Lo que debe no coincide con lo que sé', camino: 'Lo pendiente parte de lo que Posberry tiene sin cobrar (hasta septiembre los cobros se cargaban allá) y le resta los cobros registrados acá. Los cobros de octubre en adelante que no están en Posberry se cargan acá con **Registrar cobro**, con su fecha y las facturas que pagaron. Cargalos antes de cerrar esos meses: con el mes cerrado, no se puede.' },
          ],
        },
        { tipo: 'parrafo', texto: 'Quien tiene el permiso **Ver la cuenta corriente de los clientes** (por ejemplo, el mayorista) ve esta pantalla y la ficha, pero no registra cobros.' },
      ],
    },
    {
      ancla: 'tesoreria-cobros',
      titulo: 'Tesorería › Cobros',
      bloques: [
        { tipo: 'parrafo', texto: 'En **Tesorería › Cobros** se carga lo que entra y no sale de ningún sistema: los mayoristas, Supermax y otros. Lo que cobran los locales con Fudo **entra solo** (ver más abajo).' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Tocá **Registrar cobro** y elegí el **cliente**. Si es nuevo, **Dar de alta** con el nombre (el CUIT es opcional).' },
            { texto: 'Elegí la **unidad que cobró**, la fecha y **cómo se cobró**. Con **Efectivo** o **Transferencia**, elegí la cuenta a la que entra y el importe: desde esa fecha suma a esa cuenta.' },
            { texto: 'Con **Cheque de terceros** o **E-Cheq de terceros**, cargá cada cheque: número, banco, fecha de cobro e importe (el librador, si lo dejás vacío, es el cliente). El importe del cobro es la suma, y los cheques van a la **cartera** de Tesorería › Cheques para depositarlos o pagar con ellos.' },
            { texto: 'Si el cliente tiene facturas pendientes (de Posberry), aparece **Qué facturas cancela**: ver Tesorería › Clientes.' },
            { texto: 'La lista muestra los cobros del mes, con filtros por cliente y unidad. Cambiá de mes con las flechas.' },
          ],
        },
        {
          tipo: 'queHagoSi',
          casos: [
            { situacion: 'Cargué un cobro mal', camino: 'Tocá **Anular** en el cobro y contá por qué: deja de sumar y sus cheques salen de la cartera. Si uno de sus cheques ya se depositó o se usó para pagar, no se puede anular.' },
          ],
        },
        { tipo: 'parrafo', texto: '**Cobros de los locales con Fudo.** Se traen solos al abrir **Tesorería › Cuentas** (si pasaron más de 10 minutos), con el botón **Actualizar** y todas las noches. Se suma lo cobrado por día y por medio de pago (lo mismo que la pestaña Caja de Ventas Fudo) y entra a la cuenta que tenga ese medio en **Parámetros › Medios de pago**.' },
        { tipo: 'parrafo', texto: '**Ventas de los locales con Posberry** (Goya e Ituzaingó). Con las claves cargadas en **Integraciones › Conexión Posberry**, se traen en los mismos momentos que los cobros de Fudo y de la misma forma: por día y por medio de pago, a la cuenta de cada medio. En el detalle de la cuenta figuran como **Cobros Posberry**. El efectivo se llama **Efectivo**; los otros medios aparecen con su código de Posberry (por ejemplo **Posberry T01**) hasta que se confirme qué son. La facturación sigue en Posberry: el sistema solo lee.' },
      ],
    },
    {
      ancla: 'tesoreria-liquidacion',
      titulo: 'Tesorería › Liquidación semanal',
      bloques: [
        { tipo: 'parrafo', texto: 'En **Tesorería › Liquidación semanal** se pagan las compras que cada local le hace a la fábrica y a la churrería (lo que el local carga en Fudo como «Mayorista Ya! Chipacitos», «Ya! Mayorista», «Sucursal Ya! Chipacitos» o «Churros Tubo»). Con el efectivo que rinde el local y lo que transfiere desde su Mercado Pago, el sistema da por pagadas esas compras y deja bien las cajas. Hace falta poder pagar gastos y mover plata en Tesorería.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Arriba elegí la semana (de lunes a domingo). Cada local muestra lo que **debía de antes**, lo que **compró en la semana**, lo que tiene **a favor** y lo que queda **por pagar**.' },
            { texto: 'Tocá **Liquidar** en el local. En **Qué compras paga** aparecen todas sus compras por pagar, tildadas: destildá las que no paga esta vez. Para pagar solo las de unos días, tocá **Elegir por fechas** o **Solo la semana…**, y después podés tildar o destildar a mano.' },
            { texto: 'Cargá el **efectivo rendido**, de qué caja del local sale y a cuál entra (por defecto, la de Administración). Cargá la **transferencia** que hizo el local; si coincide con lo que falta pagar menos el efectivo, tocá **Usar $…** y se completa sola. Elegí de qué cuenta del local sale y a cuál entra (por defecto, el banco de la fábrica).' },
            { texto: 'Abajo ves qué pasa con lo que rinde: si cubre todo, si quedan pesos por pagar para la semana siguiente o si queda algo **a favor** del local. Tocá **Liquidar**.' },
            { texto: 'El sistema registra las dos transferencias en Tesorería › Cuentas y da por pagadas las compras elegidas, de la más vieja a la más nueva. Lo que el local tenía a favor se usa primero. Si un local rinde más de una vez por semana, liquidalo cada vez.' },
            { texto: 'Si una liquidación está mal, tocá **Anular** y contá por qué: se anulan las transferencias y las compras vuelven a quedar por pagar. Se anula de la más nueva a la más vieja de cada local. El pago de una liquidación no se anula desde el gasto: se anula la liquidación desde acá.' },
          ],
        },
        { tipo: 'parrafo', texto: '**Control con Posberry.** Al lado de lo que el local cargó en Fudo, la columna **Según Posberry** muestra lo que la fábrica le facturó a esa sucursal en la misma semana (las notas de crédito restan). Si difieren en más de 1 %, aparece un aviso amarillo con las dos cifras: abrilo para ver las facturas de Posberry. Es solo un aviso: podés liquidar igual, pero conviene revisar qué falta cargar o facturar. Si el local no tiene un cliente vinculado, el aviso lo dice: vinculalo en **Tesorería › Clientes**, en la ficha de su «Suc. …». Lo comprado a la churrería o a otro local no entra en la comparación, porque no está en Posberry, pero sí en lo que se liquida y se paga. Debajo de la tabla, **Sin compras cargadas** lista los locales a los que la fábrica les facturó esa semana y no cargaron la compra: no se pueden liquidar hasta que la carguen.' },
        { tipo: 'parrafo', texto: 'El día que se empezó a liquidar en el sistema, todo lo anterior quedó pago con una **liquidación de apertura**, porque se había liquidado con el Excel. Para que un local aparezca con sus cuentas, tienen que tener saldo inicial en **Parámetros › Cuentas**.' },
      ],
    },
    {
      ancla: 'tesoreria-proyeccion',
      titulo: 'Tesorería › Proyección',
      bloques: [
        { tipo: 'parrafo', texto: 'En **Tesorería › Proyección** está la respuesta a «¿me alcanza la plata?» para las próximas **6 semanas**: lo que hay hoy en las cuentas, lo que entra y lo que sale cada semana, y con qué saldo termina. Arriba dice si alcanza o en qué semana falta y cuánto. Solo muestra: no cambia nada.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: '**Saldo al empezar**: la suma de las cuentas con saldo inicial (cajas, bancos, Mercado Pago), sin las tarjetas. **Ver las cuentas** muestra cada una.' },
            { texto: '**Entra**: los cheques de terceros en cartera, el día que se pueden cobrar, y las ventas de los locales con Fudo: el promedio de los últimos 28 días de los medios que suman a una cuenta.' },
            { texto: '**Sale**: los vencimientos de la Agenda de pagos, los cheques propios que el banco todavía no debitó, los resúmenes de tarjeta (el vencimiento es aproximado: diez días después del cierre) y los gastos que se repiten que todavía no se generaron.' },
            { texto: 'Tocá una semana para ver de qué está hecho cada número, y cada renglón para ver los comprobantes.' },
            { texto: '**Contar lo vencido sin pagar en la primera semana**: los vencimientos anteriores a hoy que siguen sin pagar. Si ya se pagaron y no se cargó el pago, registralo en la Agenda de pagos; si no, destildalo para ver la proyección sin ellos.' },
            { texto: '**Sin fecha cierta**: lo que deben los clientes con cuenta corriente. No hay un plazo por cliente, así que no se suma a ninguna semana.' },
          ],
        },
        {
          tipo: 'queHagoSi',
          casos: [
            { situacion: 'El saldo de hoy no coincide con el banco', camino: 'La proyección usa el saldo de **Tesorería › Cuentas**. Corregí ahí con **Ajustar saldo** y volvé a abrir la proyección.' },
            { situacion: 'Falta un local en las ventas de Fudo', camino: 'Sus medios de pago no tienen cuenta en **Parámetros › Medios de pago**, o no hay cobros de Fudo de los últimos 28 días.' },
          ],
        },
      ],
    },
    {
      ancla: 'parametros-medios-fudo',
      titulo: 'Parámetros › Medios de pago',
      bloques: [
        { tipo: 'parrafo', texto: 'Por cada local, cada medio de pago de Fudo o de Posberry y la cuenta a la que entra lo que se cobra con él. Los medios aparecen solos la primera vez que se traen los cobros, con una cuenta propuesta: **Efectivo** a la caja del local, **Mercado Pago**, QR o transferencia a la cuenta de Mercado Pago del local (si tiene una sola), y las **tarjetas** y apps de delivery en **No suma a ninguna cuenta**.' },
        { tipo: 'parrafo', texto: '**Se acredita en … días**: al lado de la cuenta, cuántos días tarda en entrar la plata de ese medio (por ejemplo, una tarjeta que acredita a las 48 horas: 2). Lo usa la **Proyección de fondos**: lo que se vende hoy con ese medio entra recién esos días después. Por defecto es 0 (entra el mismo día). Se guarda al salir del campo.' },
        {
          tipo: 'queHagoSi',
          casos: [
            { situacion: 'Tesorería › Cuentas dice que hay medios sin cuenta', camino: 'Entrá acá y elegí la cuenta de los que están resaltados. Si a propósito no van a ninguna (por ejemplo, una tarjeta que liquida aparte), elegí **No suma a ninguna cuenta** y el aviso se va.' },
            { situacion: 'Un local tiene la plata en otra caja', camino: 'Cambiá la cuenta del medio: desde ahí todo lo cobrado con ese medio (también lo de antes) cuenta en la cuenta nueva.' },
          ],
        },
      ],
    },
    {
      ancla: 'ventas-fudo',
      titulo: 'Ventas Fudo',
      bloques: [
        { tipo: 'parrafo', texto: 'En **Integraciones › Ventas Fudo** ves las ventas de cada local en un período, sacadas de Fudo, y las podés bajar en un CSV para Excel. Se consultan hasta 62 días por vez.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Elegí la pestaña: **Ventas** (las ventas cerradas, con lo cobrado por medio de pago) o **Caja** (lo que entró por cobros de ventas y lo que salió por pagos de gastos, por medio de pago).' },
            { texto: 'Elegí el período y los locales (todos o uno) y tocá **Consultar**. Los locales se traen de a poco: la barra muestra cuántos faltan.' },
            { texto: 'Cuando terminan todos, tocá **Descargar CSV**: una fila por venta (o por movimiento) con la fecha y hora de Argentina.' },
          ],
        },
        { tipo: 'tip', texto: 'Si un local no trae datos, revisá sus claves en **Integraciones › Conexión Fudo**. Los gastos de Fudo están en **Gastos**.' },
      ],
    },
    {
      ancla: 'conexion-fudo',
      titulo: 'Conexión Fudo',
      bloques: [
        { tipo: 'parrafo', texto: 'En **Integraciones › Conexión Fudo** están todos los locales: cuáles usan Fudo, si sus claves andan y cuándo trajeron datos por última vez. Con esas claves el sistema trae los gastos, las ventas y la caja de cada local.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'En Fudo, entrá con el usuario administrador del local y abrí tu usuario: ahí están el **API Key** y el **API Secret**.' },
            { texto: 'En el local, tocá **Conectar Fudo** (o **Cambiar claves** si ya tenía) y pegá los dos, completos.' },
            { texto: 'Tocá **Probar y guardar**. Si Fudo las rechaza, no se guardan y te dice por qué. Si andan, el local trae sus gastos en ese momento.' },
          ],
        },
        { tipo: 'parrafo', texto: '**Local nuevo:** tocá **Agregar local**, poné el nombre y la caja (de dónde sale lo que el local paga en efectivo) y, si usa Fudo, cargá sus claves a continuación.' },
        { tipo: 'tip', texto: 'Las claves se guardan cifradas y no se vuelven a mostrar. Si cambian en Fudo, se reemplazan acá. **Desconectar** borra las claves y el local deja de traer datos; lo que ya se trajo queda.' },
      ],
    },
    {
      ancla: 'sincronizar',
      titulo: 'Sincronizar desde Sheets',
      bloques: [
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Andá a **Sincronizar**.' },
            { texto: 'Elegí el rango de fechas (desde / hasta) que querés importar.' },
            { texto: 'Tocá **Sincronizar desde Sheets**. El sistema lee la hoja BD de Google Sheets y guarda las ventas en la base de datos.' },
            { texto: 'Al terminar ves cuántas ventas se importaron y si hay locales sin mapear.' },
          ],
        },
        { tipo: 'tip', texto: 'También podés cargar un archivo CSV exportado desde Posberry usando la sección de carga manual.' },
        { tipo: 'alerta', texto: 'Si aparecen locales "sin mapear", el nombre en Posberry no coincide con ningún local del sistema. Solucionalo en Mapeo de productos.' },
      ],
    },
    {
      ancla: 'posberry',
      titulo: 'Ventas Posberry',
      bloques: [
        { tipo: 'parrafo', texto: 'Vista completa de la hoja BD sin filtros de local, incluyendo mayoristas.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Tocá **Cargar datos** para traer la información.' },
            { texto: 'Filtrá por fecha, cliente, producto o dirección con los campos de búsqueda.' },
            { texto: 'Usá los chips **Todos / Sucursales / Mayoristas** para segmentar la vista.' },
          ],
        },
      ],
    },
    {
      ancla: 'conciliacion',
      titulo: 'Conciliación',
      bloques: [
        { tipo: 'parrafo', texto: 'Compara lo vendido en Posberry versus lo pedido por cada local, por producto y fecha.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Elegí el rango de fechas con los campos Desde / Hasta.' },
            { texto: 'Si los datos no están actualizados, tocá **⟳ Recalcular**.' },
            { texto: 'Las filas con diferencia en rojo o ícono ⚠️ tienen discrepancia entre lo vendido y lo pedido.' },
            { texto: 'Una vez revisada una fila, tocá **○ Confirmar** para marcarla como revisada.' },
          ],
        },
        {
          tipo: 'lista',
          titulo: 'Columnas de la tabla',
          items: [
            '**Posberry** — nombre en la planilla',
            '**Sistema** — nombre mapeado internamente',
            '**Vendido** — unidades según Posberry',
            '**Pedido** — unidades según el pedido',
            '**Dif.** — Vendido − Pedido',
          ],
        },
      ],
    },
    {
      ancla: 'catalogo',
      titulo: 'Catálogo',
      bloques: [
        { tipo: 'parrafo', texto: 'Administrás todos los productos del sistema: chipacitos (fábrica) e insumos (depósito). Podés crear, editar y desactivar productos, asignarles código, categoría, unidad y destino.' },
        { tipo: 'parrafo', texto: 'Los productos de **Fábrica** tienen un **ícono**: es el que ven los locales en **Pedir** y el mayorista en su **Catálogo**. Lo ves a la izquierda de cada producto.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Tocá el lápiz del producto (o **Agregar producto**) y bajá hasta **Ícono**.' },
            { texto: 'Por defecto está en **Auto**: el ícono sale del nombre (masa, queso, jamón, salame, membrillo, dulce de leche…) o, si no reconoce ninguna palabra, de la categoría. Los congelados siempre llevan el copo de nieve.' },
            { texto: 'Para elegir otro, tocalo en la grilla (si dejás el dedo o el mouse encima, te dice qué es) y tocá **Guardar**. Queda fijo para ese producto aunque cambie el nombre.' },
            { texto: 'Para volver al automático, elegí **Auto** y guardá.' },
          ],
        },
        { tipo: 'parrafo', texto: 'En la pestaña **Categorías** (arriba, al lado de **Productos**) armás la lista de categorías de **Fábrica** y de **Depósito**. El orden de esa lista es el que ven los locales en **Pedir** y el mayorista en su **Catálogo**.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Para crear una, tocá **Nueva categoría**, poné el nombre, elegí ícono y color y tocá **Guardar**.' },
            { texto: 'Para cambiar el orden, usá las flechas de cada categoría.' },
            { texto: 'Para renombrarla o cambiarle el ícono o el color, tocá el lápiz. Si le cambiás el nombre, se cambia solo en todos sus productos.' },
            { texto: 'Para que no se pueda pedir, apagá el interruptor **Se puede pedir**. Sus productos dejan de aparecer en **Pedir** y en el **Catálogo** del mayorista; los pedidos ya hechos no cambian y no se borra nada. Volvé a prenderlo cuando quieras.' },
            { texto: 'Con **Sugerir a locales sin pedidos** (en el lápiz), los productos de esa categoría le aparecen en **Tus habituales** a un local que todavía no pidió nada. Viene prendido en Masas.' },
            { texto: 'Solo se puede eliminar una categoría sin productos. Si tiene, pasalos a otra categoría o desactivala.' },
          ],
        },
      ],
    },
    {
      ancla: 'nomenclador-fudo',
      titulo: 'Nomenclador: Fudo y Compras',
      bloques: [
        { tipo: 'parrafo', texto: 'Cada local tiene su propio Fudo, y el mismo número de producto puede ser otra cosa en otro local (el 102 es cheddar congelado en un local y cheddar horneado en otro). Por eso en **Parámetros › Nomenclador › Fudo** cada producto se decide por local: **vinculado** a un ítem del nomenclador, **no se controla** (cafés, bebidas: algo que el sistema no sigue) o **nuevo**, que todavía nadie decidió.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Entrá en la pestaña **Fudo**: arranca mostrando los **Nuevos**. Cada fila junta el mismo producto (mismo número y mismo nombre) en los locales que muestra.' },
            { texto: 'Si la fila trae una **sugerencia** (cómo se decidió ese producto en otro local), revisala. Tocá **Vincular**, elegí el ítem (viene marcada la sugerencia) y destildá los locales que no correspondan. O tocá **No se controla**.' },
            { texto: 'Si algo quedó mal, en **Vinculados** o **No se controla** tocá **Cambiar** o **Deshacer** (vuelve a Nuevos). Desde la ficha de un ítem también podés desvincular un local.' },
          ],
        },
        { tipo: 'parrafo', texto: '**El catálogo se trae solo** todos los días a las 6, y cuando tocás **Traer ahora**. Si un producto **cambió de nombre** en Fudo después de decidirlo, la decisión se mantiene pero la fila avisa el nombre anterior: si sigue siendo lo mismo, tocá **Sigue bien**; si no, **Cambiar**. Lo que se saca de la carta de Fudo deja de verse (queda en **Todos**).' },
        { tipo: 'parrafo', texto: '**Compras.** Cada insumo de Compras apunta a un ítem del nomenclador (materia prima o insumo); varios insumos pueden ser el mismo ítem, por ejemplo dos formas de comprar huevo. Se elige en la ficha del insumo, en **Ítem del nomenclador**. Si al dar de alta un insumo no se elige ninguno, se usa el ítem con ese mismo nombre o, si no hay, se crea uno **a revisar**: revisalo en el Nomenclador (filtro **A revisar**). En la ficha de cada ítem, **Dónde se usa** muestra sus insumos de Compras, sus productos de Fudo y sus códigos de Posberry. Un ítem que usa Compras no se puede archivar ni pasar a otro tipo que no sea materia prima o insumo.' },
        { tipo: 'tip', texto: 'Lo que decidís acá **no cambia nada en Fudo**. Si arriba aparece un aviso de que un local no trae el catálogo, sus claves no andan: cargalas de nuevo en **Integraciones › Conexión Fudo**.' },
      ],
    },
    {
      ancla: 'mapeos',
      titulo: 'Mapeo de productos',
      bloques: [
        { tipo: 'parrafo', texto: 'Vinculás los nombres que aparecen en Posberry con los productos internos del sistema para que la conciliación funcione correctamente.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Ves la lista de nombres del sheet de Posberry sin mapear.' },
            { texto: 'Para cada uno elegís el producto equivalente desde el selector.' },
            { texto: 'Guardás. Desde ahí la conciliación puede cruzar los datos.' },
          ],
        },
        { tipo: 'alerta', texto: 'Si en la conciliación aparece "sin mapear", el producto de Posberry no tiene mapeo. Crealo acá.' },
      ],
    },
    {
      ancla: 'usuarios',
      titulo: 'Usuarios y roles',
      bloques: [
        { tipo: 'parrafo', texto: 'Roles, la ficha de cada persona, sus sucursales y el historial de cambios tienen su propia sección del manual: **Usuarios y roles**.' },
      ],
    },
    {
      ancla: 'parametros',
      titulo: 'Otros parámetros',
      bloques: [
        {
          tipo: 'lista',
          items: [
            '**Proveedores** — alta y edición de proveedores vinculables a gastos.',
            '**APIs** — configuración de claves y conexiones externas (Posberry, Fudo, etc.).',
            '**Cuentas** — cajas, bancos, Mercado Pago y tarjetas: tipo, unidad, banco y alias o CBU, y el **saldo inicial con su fecha**, desde donde se calcula el saldo en Tesorería. La razón social de la cuenta es la de su unidad. Una cuenta que ya no se usa se desactiva (no se borra).',
            '**Formas de pago** — cada una tiene un **tipo** (efectivo, transferencia, débito automático, cheque, tarjeta, cuenta corriente…) que dice qué cuenta lleva y si mueve su saldo. Una forma que ya se usó en pagos no se renombra ni se borra: se desactiva. Apagada, no se puede elegir en un gasto, un pago, un cobro o un gasto que se repite; lo que ya la tenía queda igual.',
            '**Unidades y razones sociales** — con qué CUIT factura cada unidad y si es responsable inscripta (sus gastos con Factura A suman sin IVA). Cada unidad tiene un tipo: solo las de tipo Local son sucursales; Fábrica, Depósito, Churrería y Administración reciben gastos pero no se eligen como sucursal.',
            '**Clientes** — a quién se le registra un cobro (Supermax, mayoristas). El CUIT es opcional; los que se dan de alta rápido quedan «a revisar».',
            '**Proveedores** — en la ficha: cuenta por defecto (se propone al cargar un gasto), plazo de pago en días y plazos en cuotas (por ejemplo 30/60/90). Un proveedor dado de alta rápido desde un gasto aparece «a revisar»: revisá sus datos y tocá **Marcar revisado**. Abajo de los datos, **Historial de cambios** muestra quién cambió qué y cuándo.',
          ],
        },
      ],
    },
    {
      ancla: 'tareas',
      titulo: 'Tareas',
      bloques: [
        { tipo: 'parrafo', texto: 'Tablero compartido entre todos los usuarios con acceso al módulo. Tiene tres vistas intercambiables: **Board** (columnas por estado), **Lista** (tabla ordenable por cualquier columna) y **Calendario** (por día, semana o mes).' },
        {
          tipo: 'lista',
          titulo: 'Estados',
          items: [
            '**Pendiente** — recién creada, todavía no se empezó.',
            '**En progreso** — alguien la está trabajando.',
            '**Completada** — terminada.',
            '**Vencida** — pasó la fecha límite y no está completada; se muestra en su propia columna para no perderla de vista.',
          ],
        },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Tocá **＋** para crear una tarea: título, descripción, prioridad (Alta / Media / Baja), fecha límite (opcional), turno (Mañana / Tarde) y a quién se la asignás (podés elegir más de una persona).' },
            { texto: 'Si además querés sumar a una persona puntual o a un área que colabore sin ser responsable principal, activalo en **Colaboración**.' },
            { texto: 'En el Board, arrastrá la tarjeta a otra columna para cambiar el estado, o usá el menú **⋯** de la tarjeta.' },
          ],
        },
        { tipo: 'tip', texto: 'Las tareas se actualizan en tiempo real para todos los usuarios con acceso — no hace falta recargar la página.' },
      ],
    },
    {
      ancla: 'detalle-tarea',
      titulo: 'Detalle de una tarea',
      bloques: [
        {
          tipo: 'lista',
          titulo: 'Al abrir una tarea existente tenés 5 pestañas:',
          items: [
            '**Info** — datos de la tarea y edición.',
            '**Checklist** — subtareas con barra de progreso.',
            '**Adjuntos** — subir y descargar archivos.',
            '**Historial** — quién cambió qué campo y cuándo.',
            '**Comentarios** — hilo de conversación sobre la tarea, con notificación a los participantes.',
          ],
        },
      ],
    },
    {
      ancla: 'tareas-voz',
      titulo: 'Crear tareas por voz',
      bloques: [
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Mantené presionado el botón 🎙 y contá la tarea en voz alta (título, prioridad, fecha, a quién asignarla).' },
            { texto: 'Soltá para enviarla, o deslizá el dedo hacia la izquierda mientras la mantenés presionada para cancelar la grabación.' },
            { texto: 'La IA transcribe el audio y completa los campos automáticamente, y la tarea queda creada.' },
          ],
        },
        { tipo: 'tip', texto: 'También podés agregar un acceso directo a la pantalla de inicio del celular que arranca la grabación apenas se abre.' },
      ],
    },
    {
      ancla: 'calendario',
      titulo: 'Calendario e informes diarios',
      bloques: [
        { tipo: 'parrafo', texto: 'La vista Calendario organiza tareas y subtareas por fecha y turno (Mañana / Tarde). Tocá el **＋** de cada turno para crear una tarea, una subtarea o un informe del día en esa fecha puntual. También podés arrastrar tarjetas entre días o turnos para reprogramarlas.' },
        {
          tipo: 'pasos',
          pasos: [
            { texto: 'Al crear un informe, elegí a quién enviarlo en **Enviar a** — Ricardo (Gerencia) viene precargado por defecto, pero podés sacarlo o sumar más gente.' },
            { texto: 'Marcá qué tareas completadas ese día querés incluir y completá el **Comentario** (obligatorio) contando cómo estuvo el turno.' },
            { texto: 'Si querés, sumá actividades puntuales con horario de inicio/fin y detalle.' },
          ],
        },
        { tipo: 'tip', texto: 'En las vistas Semana y Día vas a ver un fragmento del comentario en la tarjeta del informe (📨); abrila para leerlo completo.' },
      ],
    },
    {
      ancla: 'notificaciones',
      titulo: 'Notificaciones',
      bloques: [
        { tipo: 'parrafo', texto: 'Activá las notificaciones push (🔔) para recibir avisos cuando te asignen una tarea, cambie de estado, se actualice la fecha límite o te comenten algo.' },
      ],
    },
  ],
}
