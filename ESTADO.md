# Estado del proyecto

Última actualización: 2026-12-16

## Próxima entrega

- Qué: Salida a producción de Gastos v2, con los cambios que pidió Nico: carga, formas de pago, controles, notas de crédito, compra interna y liquidación semanal. También salen la proyección de fondos y la posición de IVA (pedido de la reunión del 09-12).
- Fecha: 2026-12-16
- Para quién: Nico, de YA! Chipacitos

## Pendientes

- [ ] Terminar la prueba de Gastos y Tesorería en la rama qa y pasarla a producción.
- [ ] Respuestas de Nico (16-12) para resolver en la próxima sesión: (1) cheque propio rechazado: se vuelve a deber solo ese cheque, que es como funciona hoy; (2) idealmente, facturar desde el sistema (factura electrónica de ARCA): es un proyecto grande para planificar; (3) usuario propio para Rubén o uno general de respaldo de Tesorería: hace falta su mail y definir qué rol, porque hoy Gastos es solo para Admin; (4) facturas de proveedores que no se pagan y de las que solo se quiere el crédito fiscal: antes de construir nada, Santiago tiene que confirmar con el contador qué operación es (ver la nota de la sesión del 16-12). La pregunta de si se suma por período o por fecha la contesta Santiago.
- [ ] Lo que se habló en la reunión del 09-12 ya está en la rama qa: «Transferir entre cuentas», Tesorería › Proyección y Gastos › Posición de IVA (15-12). Falta que Ricardo y Ceci prueben la proyección y que el contador mire la posición de IVA. Salen con Gastos v2 el 16-12 (decisión de Santiago del 15-12): su migración (20261215100000, solo lectura) va última en la lista de la salida y su reversión está en docs/gastos/down. En la base de prueba la proyección da en rojo por vencimientos viejos de gastos de Fudo sin pagar: en producción conviene revisar con Nico si esos gastos ya se pagaron. Ninguna unidad tiene todavía razón social asignada, así que el IVA sale todo junto hasta que se carguen.
- [ ] Organizar una reunión con Marcos para hablar del tema de fábrica y de las ideas sin planificar (catálogo distinto para los locales del interior y los de capital, y el registro de congelados de cada local). Sin fecha.
- [ ] Cuenta corriente de los clientes mayoristas: está en la rama qa desde el 14-12 para que Ceci la pruebe con Nico el miércoles 16-12. Las facturas de venta y los clientes se traen solos de Posberry (Martín sigue facturando allá) y los cobros se registran en el sistema, eligiendo qué facturas cancelan. Las claves de Posberry se cargan desde Integraciones › Conexión Posberry (también se pueden conectar los locales que venden con Posberry, como Goya e Ituzaingó). Nico confirmó (15-12) que el mayorista cobra desde Fábrica: el cobro ya viene con esa unidad. Los cobros de octubre a diciembre que no están en Posberry los va a ver Nico con Ceci; si hace falta, Ceci los carga a mano cuando el sistema esté en producción, antes de cerrar esos meses. Falta: darle a Martín el permiso «Ver la cuenta corriente de los clientes» y pasar las dos migraciones a producción. Las sucursales vienen después, con la liquidación semanal.
- [ ] Nomenclador de productos: hoy está vacío en producción y no está conectado a ningún módulo. Plan en etapas: validarlo, después Fudo por local, después conectar los módulos (primero Compras) y al final el costeo.

## Bloqueos

- Un comprobante dudoso que apareció en la prueba de notas de crédito espera la decisión de Santiago y del contador.

## Hecho recientemente

- 2026-12-16: Arreglos de la prueba de la proyección: la tabla de semanas ya no se pisa en tablet y la pantalla trae todo en una sola consulta (carga más rápido).
- 2026-12-15: Tesorería › Proyección («¿me alcanza la plata?»): saldo de hoy, lo que entra y lo que vence en las próximas 6 semanas, con el detalle de cada número. Gastos › Posición de IVA: IVA de las compras contra el de las ventas del mayorista, por razón social y mes. Las dos piden ver Tesorería.

- 2026-12-15: «Mover plata» pasó a llamarse «Transferir entre cuentas» en Tesorería, y guía completa de Gastos y Tesorería para Nico (docs/entregas).
- 2026-12-15: Arreglos de la QA de Clientes: notas de crédito que se usan en parte, aviso de factura cobrada en Posberry y acá, importación de Posberry que retoma si se corta y no saltea ventas, textos que no se cortan en mobile.
- 2026-12-15: El cobro a un cliente mayorista viene con la unidad YA! FABRICA (pedido de Nico).
- 2026-12-14: Entregables de cada mes para la planificación en Peeqhouse: dos guías de uso nuevas (Compras y fábrica, para agosto y septiembre; Pedidos de locales y nomenclador, para octubre) y el PDF de las presentaciones y guías que estaban solo en HTML, todo en docs/entregas. Las tareas del programa Desarrollo de julio a diciembre ya están cargadas en el Gantt de Peeqhouse.
- 2026-12-14: Cuenta corriente de clientes mayoristas con las ventas de Posberry (Tesorería › Clientes), pantalla de Conexión Posberry, guía de prueba para Nico y prueba de la nota de crédito en qa.
- 2026-12-11: Arreglos de la prueba guiada de Gastos y Tesorería; una nota de crédito tiene un solo vencimiento.
- 2026-12-10: Pasada de pantallas y menú de Gastos, con guía de prueba.
- 2026-12-10: Ricardo puede reabrir meses, y el aviso de pedidos pendientes aparece antes de cerrar el mes.
