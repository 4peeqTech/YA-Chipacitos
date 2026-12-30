# Estado del proyecto

Última actualización: 2026-12-30

## Próxima entrega

- Qué: salida a producción de todo lo que está en la rama `qa`: Gastos y Tesorería, cuenta corriente
  de clientes, liquidación semanal de los locales, gastos en efectivo de Goya e Ituzaingó,
  Resumen por local, roles nuevos y nomenclador conectado a Compras.
- Fecha: sin fecha. Primero Nico tiene que hablar con Ceci y confirmar que está lista para usar el
  sistema de verdad.
- Para quién: Nico, de YA! Chipacitos

## Pendientes

Antes de la salida, en orden:

- [ ] Terminar la prueba de la pantalla para que Ricardo edite el plan de cuentas. La prueba completa
      del 30-12 no encontró nada que frene la salida, y lo que encontró ya está corregido en `qa`. Falta
      volver a probar solo eso y que Santiago la mire. En la base de prueba la editan Ricardo y
      Santiago; en producción, solo Ricardo.
- [ ] Nico habla con Ceci: si ya entendió el sistema y si está lista para usarlo.
- [ ] OK de Nico después de su prueba, y hasta qué día está todo liquidado en el Excel (propuesta:
      domingo 27-12). Ver si ya tiene usuario en la base de prueba: el 23-12 no tenía.
- [ ] Reunión con Ceci, sin fecha: a qué cuenta entra la plata de cada local (banco de Goya y
      PedidosYa), un ejemplo de cliente que le paga directo a un proveedor, las diferencias entre lo
      que la fábrica les vendió a los locales y lo que ellos cargaron, y qué es lo que se le factura
      al cliente «Suc. Fábrica». Corregir ahí mismo, con ella, el gasto «Mixto» (un pago por cada
      forma, con su importe) y la forma y el monto del gasto que se repite asociado.
- [ ] Decidir si lo que Ceci cargó en la base de prueba pasa a producción (lo decide Santiago). Hoy
      pasan la configuración y las clasificaciones, no los pagos, cheques ni cobros. Avisarle.
- [ ] Santiago prueba en su teléfono el aviso de corte de internet y se lo muestra a Ceci.
- [ ] Elegir qué proveedor es cada uno de los 17 nombres de Fudo sin vincular.
- [ ] Falta que Ceci pruebe en `qa` su rol y Cerrar mes; Ricardo y Ceci, la proyección; y Nico, qué
      gastos son variables y cuáles fijos en el Resumen por local.

Para hablar con otras personas, sin fecha:

- [ ] Ricardo: pagar Vercel, el servicio donde corre el sistema (USD 20 por mes). El plan gratis no
      permite uso comercial. Ya dijo que no una vez; Santiago lo consulta antes con el grupo interno.
- [ ] Nico: si los gastos en efectivo de Goya e Ituzaingó se cargan en el sistema, como está
      previsto, o solo en Posberry; el sobrante de caja de Ituzaingó; y si los cobros con cheque del
      mayorista se traen de Posberry.
- [ ] Nico, preguntas sin contestar: qué son los medios T01 a T53 de Posberry, el precio del
      depósito, desde cuándo rige la primera lista de precios y qué meses comparar con el Excel.
      Contarle también cómo quedó «sin IVA» en el Resumen por local.
- [ ] Marcos: reunión por el tema de fábrica, el catálogo del interior y los congelados.
- [ ] Definir los roles: el coordinador operativo y de compras no debería ver el Resumen por local.

Mejoras y arreglos, sin fecha:

- [ ] Que lo pagado de más a un proveedor quede a su favor, el pago directo de un cliente a un
      proveedor y el manual con capturas (pedidos de Ceci).
- [ ] Decidir dos avisos: nota de crédito mayor que la deuda al pagarle a un proveedor, y gastos que
      se repiten con «Desde» en un mes pasado, que crean esos meses sin decirlo.
- [ ] Corregir el nombre del rol «Adminitración / Tesorería» en la base de prueba, desde Roles.
- [ ] Decidir si se hace una copia aparte de las fotos y los PDF: Supabase no los guarda en su copia.
- [ ] Cargar los insumos del nomenclador con la planilla de Marcos y después el costeo.
- [ ] Actualizar `ARQUITECTURA.md`: es de agosto y no cubre Tesorería, el nomenclador ni los roles nuevos.
- [ ] Después de la salida: liquidación semanal completa, listas de precios, stock valorizado en el
      Resumen por local y cuenta corriente de las sucursales.

## Bloqueos

- La salida depende de Nico y de Ceci, y no tiene fecha. Nico quería dejar el Excel el 2-1-2027.

## Hecho recientemente

- 2026-12-30: El ensayo completo de la salida contra producción se repitió con todo adentro, 82 cambios
  de base: sin errores ni avisos, y producción quedó igual. Si entra otro cambio, hay que repetirlo.
- 2026-12-30: Si dos personas cambian la misma cuenta del plan a la vez, a la segunda le avisa y no pisa
  el cambio de la primera. También se corrigieron otros cuatro detalles que encontró la prueba.
- 2026-12-30: «Mixto» ya no frena la salida: queda apagada y lo cargado con ella no cambia. El ensayo
  completo contra producción, con los 79 cambios de base que faltan, salió bien y no dejó nada escrito.
- 2026-12-30: Los cambios de Fudo que esperan por un mes cerrado se avisan al actualizar Gastos.
- 2026-12-29: Si en Fudo corrigen el importe de un pago, el sistema también lo corrige.
- 2026-12-29: Si se corta internet al guardar, la ventana queda abierta y avisa que hay que revisar.
- 2026-12-28: Primeros pedidos de Ceci en `qa`: cuotas, un cheque por cuota, gastos que se repiten y
  pagarle a un proveedor sin elegir la factura.

El historial completo está en `docs/BITACORA.md`. El repositorio es público: acá no van importes,
clientes ni datos de personas.
