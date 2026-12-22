# Salida a producción de diciembre 2026

Sale `qa` entera a `main`: roles y permisos, Supervisión v2, Gastos v2 y Tesorería, cuenta corriente de clientes, nomenclador conectado a Compras, compras internas, liquidación simple, gastos del local, crédito fiscal e IVA de los locales. Fecha propuesta: **martes 29-12-2026** (reserva miércoles 30; el 31 no se toca producción). Plan: artefacto `plan-salida-produccion` de la épica.

- Prod: `ahlpthzsjipdpcnjbfdk` · `app.yachipacitos.com.ar`. QA: `fafckqysyvtlslfnpzrh` · `qa.yachipacitos.com.ar`.
- Todo se corre con `scripts/salida-2026-12.sh` desde la raíz del repo, con `export PATH=~/.local/bin:~/.local/node/bin:$PATH`. Los archivos generados quedan en `~/Documents/Dev/Trabajo/4peeq/_salidas/ya-2026-12/` (fuera del repo).

## Ensayo del 21-12 (contra producción, con rollback)

| Qué | Resultado |
|---|---|
| Migraciones de `qa` que faltan en prod | 63 (prod iba en `20261117190000`; la salida de roles de diciembre nunca se hizo) |
| `qa` → `main` | Merge limpio; el resultado es igual a `qa` (en `main` solo hay un commit de merge que ya está en `qa`) |
| Migraciones + permisos + apertura en una transacción | Sin errores. **2,3 s en la base**, 6 s en total. Después del rollback prod quedó igual (126 migraciones, Ceci Admin) |
| Lo que dejó antes del rollback | 189 migraciones; Ceci → `administracion_tesoreria`; Marcos sigue Admin; Ricardo con Tesorería en lectura y Reabrir meses; Goya e Ituzaingó con «Cargar los gastos en efectivo de su local»; Martín con la cuenta corriente de clientes; forma de pago «Liquidación»; cuenta 1.4.01.03; 8 locales con Fudo; apertura: 0 locales (en prod todavía no hay gastos de Fudo) |
| Claves de Fudo de Vercel (prod y preview) | **Todas vencidas**: Fudo responde 401 o faltan. Por eso las conexiones se copian de QA |
| Claves de QA | Las 8 de Fudo, aceptadas por Fudo; las 3 de Posberry (mayorista, Goya, Ituzaingó), leídas bien |
| Backup completo de prod | 95 tablas, 50 MB, 6 min (`scripts/salida-backup.sh <ref> --todas`) |

No se pueden ensayar con rollback (escriben por la API, y las tablas son nuevas en prod): la primera sincronización de gastos de Fudo, las cargas de ventas y facturas de Fudo y de ventas de Posberry, y la apertura con datos reales. Los scripts son los mismos que ya cargaron la base de prueba.

## Antes del día

1. **OK de Nico** después de su prueba en QA (semana del 21).
2. **Nico confirma** que todo lo anterior a la salida ya se liquidó con el Excel, y hasta qué día. Propuesta: **hasta el domingo 27-12**, así la primera liquidación en el sistema es la semana completa del 28-12 al 3-1.
3. **Lunes 28:** `scripts/salida-2026-12.sh ensayar` otra vez (toma las migraciones que se hayan sumado). Tiene que terminar sin errores.

## El día (martes 29, temprano, antes de que abran los locales)

Entre el paso 2 y el 4 la app nueva no está todavía y la base sí: Supervisión v2 renombra tablas, así que la Supervisión vieja falla esos minutos. Hacer los pasos 2 a 4 seguidos.

```bash
cd "<repo>"; export PATH=~/.local/bin:~/.local/node/bin:$PATH
git checkout qa && git pull --ff-only

# 1. Backup (solo lectura, ~6 min) y archivos
scripts/salida-backup.sh ahlpthzsjipdpcnjbfdk --todas
scripts/salida-2026-12.sh armar             # dice cuántas migraciones faltan: tiene que coincidir con el ensayo

# 2. Base: migraciones + permisos (una transacción; si algo falla, no queda nada aplicado)
scripts/salida-2026-12.sh aplicar

# 3. Variable de Vercel ANTES del merge (se lee en el build y en el cron)
printf 'on' | vercel env add GASTOS_FUDO_SYNC production
vercel env ls production | grep -E "GASTOS_(OCULTO|FUDO_SYNC)"   # GASTOS_OCULTO no tiene que estar

# 4. Código: qa → main, y esperar el deploy (~2 min)
git checkout main && git pull --ff-only && git merge --no-ff qa -m "Salida de diciembre 2026: qa a producción" && git push
curl -s https://app.yachipacitos.com.ar/api/entorno              # el commit tiene que ser el del merge
git checkout qa

# 5. Conexiones de Fudo y Posberry, de QA a prod (primero el ensayo, después de verdad)
scripts/salida-2026-12.sh conexiones
scripts/salida-2026-12.sh conexiones --aplicar

# 6. Primera sincronización de gastos de Fudo (trae toda la historia de los 8 locales)
scripts/salida-2026-12.sh gastos-fudo

# 7. Liquidación de apertura: primero ensayo (rollback), después de verdad. Queda a nombre de Marcos.
scripts/salida-2026-12.sh apertura 2026-12-27 --ensayo   # muestra locales y total
scripts/salida-2026-12.sh apertura 2026-12-27

# 8. Cargas: ventas de los locales con Fudo por medio (proyección), facturas de Fudo (IVA de los locales) y ventas de Goya e Ituzaingó
scripts/salida-2026-12.sh cargas 2026-10-01
```

9. **Revisar en prod** (como Admin, y con «Ver como» una persona de cada rol): el menú de cada uno; Gastos con los gastos de Fudo y el aviso de compras a la fábrica; Agenda sin compras internas; Liquidación semanal con la semana del 28-12; Posición de IVA de diciembre con las ventas de los locales; Integraciones con las conexiones probadas; Supervisión; un pedido de un local.
10. **Calibración con Ceci** (Nico se lo presenta): razones sociales de cada unidad; cuentas de banco, Mercado Pago y cajas (también la de efectivo de cada local, Goya e Ituzaingó incluidos) con el saldo de ese día; a qué cuenta va cada medio de Fudo y cuántos días tarda en acreditarse (Medios de pago); los pagos de lo vencido de la agenda. Sin cajas con saldo inicial, la Liquidación no deja liquidar un local.
11. **Base de prueba:** borrar los datos de ejemplo «(guía)» (recién ese día).
12. `ESTADO.md` y las memorias del proyecto, con lo que pasó.

## Si algo sale mal

- **Falla el paso 2:** la transacción se deshace sola; prod queda como estaba. Leer el error, corregir y volver a armar.
- **Falla el deploy:** en Vercel, volver al deployment anterior de `main` (Promote). Ojo: la base ya está migrada y la Supervisión vieja no anda con las tablas nuevas; lo demás del código viejo sí. Arreglar y redesplegar.
- **Volver atrás la base:** no hay reversión completa. Hay downs para 45 de las 63 migraciones (`docs/roles/down`, `docs/supervision/down`, `docs/gastos/down`, `docs/nomenclador/down`); faltan las 12 primeras de noviembre (plan de cuentas v1, Supervisión v2, Fudo) y las 6 de esta semana. Lo realista es corregir hacia adelante. Para un desastre: restaurar el backup diario de Supabase (~04:00, sin PITR: se pierde lo cargado ese día) o reponer tablas desde el backup JSON del paso 1.
- **Una conexión no anda:** cargarla a mano en Integraciones › Conexión Fudo / Conexión Posberry, con las claves que tiene Santiago.
- **La apertura salda de más o de menos:** la pantalla no muestra las de apertura, así que se anulan por SQL, con la misma identidad de Admin que usa `apertura.sql` y antes de cualquier liquidación semanal de ese local (solo se anula la más nueva): `select liquidacion_anular(id, 'Apertura con fecha equivocada') from liquidaciones_locales where apertura and anulado_en is null;` dentro de un `begin … commit` que empiece con el mismo `set_config` de `apertura.sql`. Después, volver a correr el paso 7 con la fecha buena.
