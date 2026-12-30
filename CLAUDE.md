@AGENTS.md

<!-- Reglas generales de trabajo: ~/.claude/CLAUDE.md. Acá solo lo propio de YA! Chipacitos. -->

# YA! Chipacitos — sistema de gestión

## Para arrancar

Leer en este orden, antes de preguntarle algo a Santiago:

1. `ESTADO.md` (en `qa`): próxima entrega, pendientes y bloqueos. Historial y decisiones: `docs/BITACORA.md`.
2. La tarea de Traycer. En la Mac de Santiago: `~/.traycer/epics/13f648e6-35c0-473b-91e9-6fe17d7a2cc2/artifacts/`. Traspasos en `plan-reunion-ceci-2026-12-23/traspasos/` (el último, `2026-12-29-fudo-pago-corregido`); importes, locales y personas en `detalle-privado-estado-2026-12-30/`; planes en `plan-salida-produccion` y `plan-cierre-gastos`.
3. Para la salida a producción: `docs/salida-2026-12/README.md`.
4. `.claude/qa.md` antes de probar (está solo en la carpeta principal, no en git).

## Qué no tocar sin el OK de Santiago

- **El repositorio es público.** No subir importes, clientes, proveedores, datos de personas ni claves. `docs/qa-credenciales-dev.md` no se sube nunca.
- `main` y la base de producción (`ahlpthzsjipdpcnjbfdk`). Tampoco pushear a `qa` sin OK: publica qa.yachipacitos.com.ar.
- La forma de pago «Mixto» en producción: lo decide Santiago.
- La base de prueba (`fafckqysyvtlslfnpzrh`) tiene gastos y ventas reales de Fudo y Posberry, y la usan otras personas. Datos de prueba con prefijo «QA», borrados al terminar. Migraciones, solo con OK.
- Las conexiones de Fudo y Posberry: son claves reales.
- Ricardo y los administradores reciben avisos reales desde la base de prueba (`.claude/qa/meses.md`).
- Los cambios sin commitear y archivos sueltos de la carpeta principal: ni incluirlos ni descartarlos.

## Qué es

- Cliente: YA! Chipacitos, fábrica de chipá y churros con locales propios y venta mayorista (Corrientes). Personas: Ricardo, dueño (Gerencia Directiva); Marcos administra el sistema (rol `admin`); Nico coordina Gastos y Tesorería y da el OK de la salida; Ceci los va a usar (rol Administración y Tesorería; no es la Ceci de 4Peeq).
- Sistema interno: pedidos entre locales, fábrica y depósito; compras a proveedores (pedido por WhatsApp → remito → factura → stock); producción y conteo semanal de fábrica; gastos; conciliación de ventas Posberry y Fudo; tareas.
- Producto, usuarios y principios: `PRODUCT.md`. Módulos, rutas, tablas y deuda: `ARQUITECTURA.md`. **Leer el que corresponda antes de tocar un módulo.** Ojo: `ARQUITECTURA.md` es de agosto de 2026 y no cubre Tesorería, el nomenclador ni el rol de Ceci; para eso, mirar el código, las migraciones y `docs/gastos/`.
- Entornos y ramas: `qa` (qa.yachipacitos.com.ar, base de prueba) → `main` (producción, app.yachipacitos.com.ar). Ramas de trabajo `bloque2/*` desde `qa`, sin previews en Vercel, en una carpeta temporal `../_wt-ya/<rama>` que se borra al terminar. Los entregables van en `docs/entregas/`.
- La landing es otro proyecto: `../YA-Landing` (repo `yachipacitoscompras-stack/ya-chipacitos-web`). No mezclarla.

## Stack y comandos

- Next.js 16 (`proxy.ts`, no `middleware.ts`) · TypeScript strict · Supabase (SSR + RLS) · Tailwind v4 sin config · Zod · Vercel con crons · npm.
- Todo en español (`es-AR`), incluidas tablas y columnas. Zona horaria a mano (`ARQUITECTURA.md` §10.4).

```bash
npm run dev
npm run build
npm run lint
npx tsc --noEmit
npm test             # pruebas de lib/**/*.test.mjs
```

## Marca y dirección visual

- Acento amarillo de marca (`accent`), Syne en títulos y DM Sans en el cuerpo. Tema oscuro por defecto y claro opcional.
- Voz: castellano rioplatense con "vos", frases cortas, sin jerga técnica; los botones se nombran como aparecen en pantalla.
- Mobile a 375px es el caso principal (operativos con las manos ocupadas); objetivos táctiles de 44px o más.

## Skills que aplican

- Migraciones en `supabase/migrations/` y RLS: `postgres-best-practices` + `database-migration`.
- Lógica que mueve stock o plata (cálculo de compra, conciliación, recetas): `test-driven-development`.
- UI: `impeccable` (lee `PRODUCT.md`), `ux-copy` para textos y manual. Sin GSAP ni SEO (app interna).

## Verificación de este proyecto

- `npm test`, `npx tsc --noEmit` y `npm run build` en verde. `npm run lint` tiene 26 errores de antes (30-12): no sumar ninguno.
- Toda lógica nueva o modificada de stock o plata suma un test en `lib/**/*.test.mjs`. Las migraciones llevan escenarios SQL y su vuelta atrás en `docs/<área>/`.
- Las pruebas contra la base de prueba, de a una: juntas pasan el límite de 8 segundos.
- Pantallas por rol a 375px y en desktop, en tema oscuro y claro. Credenciales de QA en `docs/qa-credenciales-dev.md`.
- Migración nueva: probarla en una transacción que se descarta, aplicarla en la base de prueba, sumar lo nuevo a mano en `lib/database.types.ts` (`npm run types` genera otro formato y rompe los tipos) y revisar que RLS siga dejando ver a cada rol solo lo suyo.
- Una función nueva no está terminada sin su sección del manual en `lib/manual/secciones/`.

## Decisiones del cliente

Las vigentes están en `docs/BITACORA.md`. Lo que pidió o rechazó Marcos en cada entrega, en `docs/avances-sistema-ya-chipacitos.md` (solo en la carpeta principal) y `docs/entregas/`. Leerlo antes de cambiar comportamiento visible.
