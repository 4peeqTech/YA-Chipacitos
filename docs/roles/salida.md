# Salida de la épica roles y permisos (T8)

Instructivo del pase a producción. Plan: `artifacts/roles-permisos/plan-tecnico` (Migración y salida). Prod: `ahlpthzsjipdpcnjbfdk` · `app.yachipacitos.com.ar`. Dev/QA: `fafckqysyvtlslfnpzrh`.

## Antes

1. **OK de Marcos** en QA con la guía `docs/entregas/R1-2026-11-26-guia-de-prueba-roles.html`.
2. **Qué sale.** La épica se hizo sobre `qa`, que además tiene Gastos G1–G3 (plan de cuentas, espera el OK de Nico), Supervisión v2 y Fudo (locales nuevos, Conexión y Ventas Fudo), que tampoco están en `main`. Llevar solo la épica a `main` no compila sin esos bloques (probado el 26-11: 8 archivos en conflicto y 22 errores de tipos). Decidir antes:
   - **A. Sale `qa` entera** (elegida el 04-12, con **Gastos escondido** por el interruptor `GASTOS_OCULTO`: Gastos v2 sigue en desarrollo; ver `lib/gastosOculto.ts` y el paso 4b). Migraciones: las 24 de `qa` que no están en prod, en orden (con las tres de T9 y, al final, `20261204100000_supervision_checklist_editor`). Contadas contra prod el 04-12.
   - **B. Sale solo la épica**, portada a mano sobre `main`: hay que resolver los conflictos con las versiones de `main` y probar ese `main` en otro entorno (QA tiene todo junto). Migraciones: `20261113120000_locales_fudo_nuevos` y las 11 de permisos (8 de T1–T7 y 3 de T9). Ojo: `20261203100000_permisos_supervision_listas` cambia políticas de las tablas de Supervisión v2; si Supervisión v2 no sale, esa no va (y el código de T9 en Supervisión tampoco). Lo mismo con `20261204100000_supervision_checklist_editor` (editor del checklist): depende de Supervisión v2 y de `puede_editar_listas_supervision()`, así que va solo si salen las dos.
3. **Orden:** `20261113120000_locales_fudo_nuevos` va antes que `20261119120000_permisos_modelo` (crea YA! SANTA FE con Fudo y caja; si no, la de permisos la crea sin Fudo y la de Fudo la saltea por el `on conflict`). El guard del archivo lo exige con `--requiere 20261113120000`.

## Paso a paso

```bash
cd <repo>; export PATH=~/.local/node/bin:$PATH
PROD=ahlpthzsjipdpcnjbfdk
MIGS=(…migraciones de la opción elegida, en orden de versión…)

# 1. Archivos
python3 -I scripts/salida-migraciones.py subir --requiere 20261113120000 $MIGS > salida.sql
python3 -I scripts/salida-migraciones.py subir --sin-transaccion --requiere 20261113120000 $MIGS > salida-ensayo.sql
python3 -I scripts/salida-migraciones.py bajar <downs en orden inverso> > bajada.sql   # docs/roles/down/ y docs/supervision/down/

# 2. Backup (solo lectura) → ~/Documents/Dev/Trabajo/4peeq/_backups/
scripts/salida-backup.sh $PROD

# 3. Ensayo contra prod: corre todo y deshace. Tiene que decir "Sin diferencias".
npm run permisos:comparar -- --remote $PROD --ensayo salida-ensayo.sql

# 4. Aplicar (con la app todavía en el código viejo: la migración es compatible)
supabase db query --remote=$PROD --yes -f salida.sql

# 4b. Gastos escondido: GASTOS_OCULTO=1 en Production ANTES del merge a main (se lee en el build).
#     Desde la carpeta principal del repo (tiene .vercel/). La sincronización de gastos de Fudo
#     tiene que seguir apagada: GASTOS_FUDO_SYNC no debe figurar como "on" en Production.
printf '1' | vercel env add GASTOS_OCULTO production
vercel env ls production | grep -E "GASTOS_(OCULTO|FUDO_SYNC)"

# 5. Código: merge a main y push. Esperar el deploy (~2 min) y verificar el commit
curl -s https://app.yachipacitos.com.ar/api/entorno
# Gastos escondido: como Admin, el menú no tiene Gastos ni Plan de cuentas y
# /admin/gastos vuelve al Dashboard. Si se ve, el deploy salió sin la variable:
# revisar el paso 4b y redesplegar (vercel redeploy <deployment de main>).

# 6. Después: comparador contra prod, sin ensayo
npm run permisos:comparar -- --remote $PROD
```

7. **Santiago revisa en prod con Ver como** a una persona de cada rol (local, supervisor de fábrica, depósito, mayorista y los de Administración): ve lo mismo que antes.
8. Si sale Fudo: `node scripts/fudo-claves-a-la-base.mjs --prod` con las variables de prod (ver memoria de deploy).

## Si algo sale mal

- **Código:** en Vercel, volver al deployment anterior de `main` (Promote). El código viejo no lee las tablas nuevas.
- **Gastos se ve en prod:** falta `GASTOS_OCULTO=1` en Production o el deploy es anterior a cargarla. Cargarla y redesplegar; no hace falta tocar la base.
- **Base:** `supabase db query --remote=$PROD --yes -f bajada.sql` (todos los downs, en orden inverso). `profiles.modulos_permitidos` nunca se tocó: con el código anterior, cada persona vuelve a lo de antes.
- Probado el 26-11 sobre dev: bajar toda la épica y volver a subirla en una sola transacción con `rollback` (las 8 migraciones, el guard, y que el down deje la base como antes).

## Notas

- **Cuando Gastos esté listo:** borrar `GASTOS_OCULTO` de Production (`vercel env rm GASTOS_OCULTO production`) y redesplegar `main`. Cada persona vuelve a ver las pantallas de Gastos que tenga en su rol o ficha (el interruptor no toca permisos). Recién ahí decidir si se prende `GASTOS_FUDO_SYNC`.

- El comparador mide contra la regla vieja (`rol` + `modulos_permitidos`). En dev marca a Supervisor de locales QA "gana Locales": es a propósito (configurado en T4). En prod no debería haber ninguna diferencia.
- T9 (correcciones de la reunión con Marcos, 30-11) suma `20261203100000_permisos_supervision_listas` (acción Editar las listas de Supervisión) `20261203110000_permisos_mover_cuenta_local` (`persona_guardar_acceso` mueve una cuenta de local de sucursal) y `20261203120000_permisos_mover_cuenta_pasar` (al moverla, `p_pasar_a` les da la sucursal nueva a quienes tenían la vieja; cambia la firma a 5 parámetros, el último opcional). Las tres son compatibles con el código anterior.
- El editor del checklist de Supervisión (04-12, anotado en T9) suma `20261204100000_supervision_checklist_editor`: funciones `supervision_checklist_*` para guardar secciones y preguntas, que exigen `puede_editar_listas_supervision()` (por eso va después de `20261203100000`). Es aditiva: sin ella el código anterior anda igual, pero el editor nuevo no puede guardar. Su down está en `docs/supervision/down/` y va **primero** en la bajada (es la última en subir). Escenarios: `docs/supervision/escenarios-checklist.sql`.
- Los downs por migración están en `docs/roles/down/` (y el del editor del checklist en `docs/supervision/down/`); los escenarios, en `docs/roles/escenarios*.sql` y `docs/supervision/escenarios-checklist.sql` (begin … rollback).
