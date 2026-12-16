# Estado del proyecto

Última actualización: 2026-12-16

## Próxima entrega

- Qué: Salida a producción de todo lo que está en la rama qa: Gastos v2 (carga, formas de pago, controles, notas de crédito, pagos, cheques, tarjetas y cierre de mes), Tesorería (cuentas, cobros, cuenta corriente de clientes, proyección de fondos), posición de IVA, el rol «Administración y Tesorería» para Ceci y el nomenclador conectado a Compras. La compra interna y la liquidación semanal no van: están en espera de las respuestas de Nico.
- Fecha: sin fecha. Se pasa a producción recién cuando Ceci y Nico prueben todo en la base de prueba y den el OK (decisión de Santiago del 16-12). Ese día se borran los datos de ejemplo «(guía)» de la base de prueba, no antes.
- Para quién: Nico, de YA! Chipacitos

## Pendientes

- [ ] Terminar la prueba de Gastos y Tesorería en la rama qa y pasarla a producción.
- [ ] Respuestas de Nico (16-12): el cheque propio rechazado ya funciona como pidió (se vuelve a deber solo ese cheque). Facturar desde el sistema (factura electrónica de ARCA) queda para más adelante: por ahora se sigue facturando en Posberry y Fudo y el sistema trae la información por sus APIs (decisión de Santiago del 16-12). A Rubén le crean el usuario ellos, cuando haga falta, con el rol «Administración y Tesorería». Las facturas de proveedores que no se pagan y de las que solo se quiere el crédito fiscal se le preguntan a Nico (no hay un contador aparte). Por período o por fecha: lo decidió Santiago el 16-12 (por período) y ya está en qa.
- [ ] Plan de compra interna, liquidación semanal y estado de resultados (artefacto «plan-compra-interna-liquidacion» de la épica, 16-12): en vez de mandar el plan, primero van las preguntas a Nico: 16 preguntas con ejemplos e imágenes en docs/entregas/2026-12-16-preguntas-nico.pdf y .html (16-12, listas para mandar). Juntan todo lo que espera a Nico: las razones sociales, las cuentas de Mercado Pago de los locales, qué son los medios T01 a T53 de Posberry, lo impositivo, la compra interna, la liquidación y el estado de resultados. Con sus respuestas se define el plan. Ya decidido por Santiago (16-12): en una diferencia de recepción de un pedido de local vale lo recibido y queda registrado el motivo; la lista de precios internos posiblemente la maneje Marcos con aprobación de Ricardo (se le pregunta a Nico). Fudo no trae el IVA de las ventas de los locales: para sumarlos a la posición de IVA habría que traerlo de otro lado (pregunta 4). Hallazgo: el 95 % de lo que figura vencido sin pagar ($258 M en la base de prueba) son compras de los locales a la fábrica cargadas en Fudo como «Mayorista Ya!»; la primera etapa propuesta es sacarlas de la agenda y de la proyección, y espera el OK de Nico.
- [ ] Rol de Ceci (16-12, en qa): Cecilia Cabrera pasó de Admin a «Administración y Tesorería» (Gastos, Tesorería, parámetros de plata y facturas de Compras). Falta que Ceci lo pruebe en QA. Ricardo (Gerencia Directiva) ve los gastos sin poder cargarlos y, desde el 16-12, también Tesorería en solo lectura (proyección y posición de IVA incluidas). Quien ve Gastos sin poder cargar abre cada gasto en modo lectura.
- [ ] Ventas de Goya e Ituzaingó desde Posberry (16-12, en qa): con las claves que cargó Santiago se traen por día y medio de pago, igual que los cobros de Fudo, y ya están cargadas desde el 01-10 en la base de prueba. El efectivo va a la caja de cada local; los otros medios aparecen como «Posberry T01», «T02», «T51», «T52» y «T53» hasta que Nico confirme qué son y a qué cuenta van. En la salida hay que cargar las claves de los dos locales en producción y correr scripts/posberry-locales-carga.ts.
- [ ] Lo que se habló en la reunión del 09-12 ya está en la rama qa: «Transferir entre cuentas», Tesorería › Proyección y Gastos › Posición de IVA (15-12). Falta que Ricardo y Ceci prueben la proyección y que Nico mire la posición de IVA. Salen con Gastos v2 en la próxima salida (decisión de Santiago del 15-12). Las migraciones nuevas de qa tienen su reversión en docs/gastos/down y docs/nomenclador/down. La proyección da en rojo en la base de prueba por las compras internas cargadas en Fudo (ver el plan de compra interna). Ninguna unidad tiene todavía razón social asignada, así que el IVA sale todo junto hasta que se carguen.
- [ ] Organizar una reunión con Marcos para hablar del tema de fábrica y de las ideas sin planificar (catálogo distinto para los locales del interior y los de capital, y el registro de congelados de cada local). Sin fecha.
- [ ] Cuenta corriente de los clientes mayoristas: está en la rama qa desde el 14-12 para que Ceci la pruebe con Nico el miércoles 16-12. Las facturas de venta y los clientes se traen solos de Posberry (Martín sigue facturando allá) y los cobros se registran en el sistema, eligiendo qué facturas cancelan. Las claves de Posberry se cargan desde Integraciones › Conexión Posberry (también se pueden conectar los locales que venden con Posberry, como Goya e Ituzaingó). Nico confirmó (15-12) que el mayorista cobra desde Fábrica: el cobro ya viene con esa unidad. Los cobros de octubre a diciembre que no están en Posberry los va a ver Nico con Ceci; si hace falta, Ceci los carga a mano cuando el sistema esté en producción, antes de cerrar esos meses. Falta: darle a Martín el permiso «Ver la cuenta corriente de los clientes» y pasar las dos migraciones a producción. Las sucursales vienen después, con la liquidación semanal.
- [ ] Nomenclador de productos: hoy está vacío en producción. En qa, cada insumo de Compras ya apunta a un ítem del nomenclador (T4, 16-12). Sigue la carga de los insumos con la planilla de Marcos (T5) y después el costeo.

## Bloqueos

- Un comprobante dudoso que apareció en la prueba de notas de crédito: se asumió que es el tema de las facturas que se quieren cargar solo por el crédito fiscal y va en la pregunta 7 del documento para Nico; Santiago tiene que confirmarlo.

## Hecho recientemente

- 2026-12-16: Ventas de Goya e Ituzaingó desde Posberry, por día y medio de pago: suman a las cuentas, entran en la proyección y se ven en el Resumen por local. «Medios de Fudo» pasa a llamarse «Medios de pago».
- 2026-12-16: La lista de Gastos y el Resumen por local suman cada gasto en el mes al que corresponde (período), no en el de la factura.
- 2026-12-16: Rol «Administración y Tesorería» y Gastos funcionando para quien no es Admin (antes, quien tenía la pantalla la veía vacía). Cuenta de prueba qa-tesoreria@chipacitos.test.
- 2026-12-16: Nomenclador conectado a Compras (T4) mergeado a qa. Limpieza: 41 ramas remotas y 29 locales ya mergeadas, borradas.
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
