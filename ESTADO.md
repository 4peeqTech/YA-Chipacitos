# Estado del proyecto

Última actualización: 2026-12-13

## Próxima entrega

- Qué: Salida a producción de Gastos v2, con los cambios que pidió Nico: carga, formas de pago, controles, notas de crédito, compra interna y liquidación semanal.
- Fecha: 2026-12-16
- Para quién: Nico, de YA! Chipacitos

## Pendientes

- [ ] Terminar la prueba de Gastos y Tesorería en la rama qa y pasarla a producción.
- [ ] Decidir si los importes se suman por período.
- [ ] Después de Gastos: cuenta corriente de clientes (primero mayoristas; las sucursales vienen después, con la liquidación semanal). Ya está decidido cómo funciona; falta definir de dónde salen las facturas de venta. Posberry ahora tendría una API: Santiago lo consulta con Marcos el lunes 14-12 a la mañana, y con esa respuesta se escribe el plan.
- [ ] Nomenclador de productos: hoy está vacío en producción y no está conectado a ningún módulo. Plan en etapas: validarlo, después Fudo por local, después conectar los módulos (primero Compras) y al final el costeo.

## Bloqueos

- Un comprobante dudoso que apareció en la prueba de notas de crédito espera la decisión de Santiago y del contador.

## Hecho recientemente

- 2026-12-11: Arreglos de la prueba guiada de Gastos y Tesorería; una nota de crédito tiene un solo vencimiento.
- 2026-12-10: Pasada de pantallas y menú de Gastos, con guía de prueba.
- 2026-12-10: Ricardo puede reabrir meses, y el aviso de pedidos pendientes aparece antes de cerrar el mes.
