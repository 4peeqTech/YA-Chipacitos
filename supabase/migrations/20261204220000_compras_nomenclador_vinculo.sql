-- Nomenclador v2 · T4: Compras apunta al nomenclador.
-- Plan: artifact de Traycer "Nomenclador v2: plan técnico" (épica nomenclador-v2).
--
-- Cada insumo de Compras pasa a apuntar a un ítem del nomenclador (materia
-- prima o insumo). Varios insumos pueden ser el mismo ítem (dos formas de
-- comprar huevo). Al dar de alta un insumo sin elegir ítem se crea uno «a
-- revisar» (o se reusa uno activo con el mismo nombre): quien compra no
-- necesita acceso al nomenclador. compras_items no se reemplaza: tiene 14
-- claves foráneas, entre ellas los conteos de Fábrica.
--
-- La columna queda nullable: el vínculo de los insumos que ya existen y el
-- check de obligatorio van en T5.
--
--   1. compras_categorias.tipo_nomenclador
--   2. compras_items.nomenclador_item_id + trigger que valida el ítem
--   3. _nomenclador_crear_desde_compras (interno)
--   4. compras_guardar_insumo con el vínculo (cuerpo de 20261005180000 + T4)
--   5. El nomenclador no deja archivar ni cambiar a otro tipo un ítem que usa Compras
--   6. compras_opciones_nomenclador: los ítems para elegir desde Compras
--
-- Down: docs/nomenclador/down/20261204220000_compras_nomenclador_vinculo.sql


-- ---------------------------------------------------------------------------
-- 1. Tipo del nomenclador según la categoría de Compras
-- ---------------------------------------------------------------------------

alter table public.compras_categorias
  add column tipo_nomenclador text not null default 'insumo'
  check (tipo_nomenclador in ('materia_prima', 'insumo'));
update public.compras_categorias set tipo_nomenclador = 'materia_prima'
 where lower(btrim(nombre)) = 'materia prima';


-- ---------------------------------------------------------------------------
-- 2. Vínculo y validación
-- ---------------------------------------------------------------------------

alter table public.compras_items
  add column nomenclador_item_id uuid references public.nomenclador_items(id) on delete restrict;
create index compras_items_nomenclador_idx on public.compras_items (nomenclador_item_id)
  where nomenclador_item_id is not null;

create or replace function public._compras_items_nomenclador_valido()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.nomenclador_item_id is null then return new; end if;
  if tg_op = 'UPDATE' and new.nomenclador_item_id is not distinct from old.nomenclador_item_id then return new; end if;
  if not exists (select 1 from nomenclador_items
                  where id = new.nomenclador_item_id and estado = 'activo' and tipo in ('materia_prima', 'insumo')) then
    raise exception 'Ese ítem del nomenclador no sirve para Compras: tiene que ser materia prima o insumo, y estar activo.';
  end if;
  return new;
end $$;

create trigger compras_items_nomenclador_valido
  before insert or update of nomenclador_item_id on public.compras_items
  for each row execute function public._compras_items_nomenclador_valido();


-- ---------------------------------------------------------------------------
-- 3. Crear el ítem desde Compras
-- ---------------------------------------------------------------------------
-- Si ya hay un ítem activo de materia prima o insumo con ese nombre (o con
-- ese nombre entre sus alternativos), se usa ese. Si no, se crea uno «a
-- revisar» con el tipo de la categoría de Compras. Sin grant: solo lo llama
-- compras_guardar_insumo (y el script de vínculo inicial, con service role).

create or replace function public._nomenclador_crear_desde_compras(
  p_nombre text, p_categoria_id uuid default null, p_unidad_base text default null
) returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_tipo text;
  v_id uuid;
  v_nombre text := btrim(p_nombre);
begin
  if coalesce(v_nombre, '') = '' then raise exception 'El nombre es obligatorio.'; end if;
  v_tipo := coalesce((select tipo_nomenclador from compras_categorias where id = p_categoria_id), 'insumo');

  select id into v_id from nomenclador_items
   where estado = 'activo' and tipo in ('materia_prima', 'insumo')
     and (lower(btrim(nombre)) = lower(v_nombre)
          or exists (select 1 from unnest(nombres_alternativos) a where lower(btrim(a)) = lower(v_nombre)))
   order by (tipo = v_tipo) desc, (lower(btrim(nombre)) = lower(v_nombre)) desc, codigo
   limit 1;
  if found then return v_id; end if;

  insert into nomenclador_items (tipo, nombre, unidad_base, a_revisar, notas)
  values (v_tipo, v_nombre, coalesce(p_unidad_base, 'unidades'), true, 'Creado desde Compras al dar de alta el insumo.')
  returning id into v_id;
  return v_id;
end $$;

revoke execute on function public._nomenclador_crear_desde_compras(text, uuid, text) from public, anon, authenticated;
grant execute on function public._nomenclador_crear_desde_compras(text, uuid, text) to service_role;
revoke execute on function public._compras_items_nomenclador_valido() from public, anon, authenticated;


-- ---------------------------------------------------------------------------
-- 4. compras_guardar_insumo: cuerpo de 20261005180000 (3.6) + T4
-- ---------------------------------------------------------------------------
-- p_datos acepta nomenclador_item_id: un ítem existente, o null para crear
-- uno nuevo con el nombre del insumo. En un alta, si no viene, se crea.

create or replace function public.compras_guardar_insumo(
  p_item_id     uuid  default null,
  p_datos       jsonb default '{}'::jsonb,
  p_proveedores jsonb default null
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_campos constant text[] := array['nombre','unidad','categoria_id','cantidad_por_unidad','cantidad_por_masa',
                                    'stock_minimo','redondeo','stock_maximo','a_demanda','alicuota_iva',
                                    'unidad_base','cobra_por_default',  -- A2b
                                    'nomenclador_item_id'];             -- Nomenclador v2 T4
  v_lote uuid := gen_random_uuid();
  v_id   uuid := p_item_id;
  v_old  compras_items%rowtype;
  v_new  compras_items%rowtype;
  v_k    text;
  v_nombre text; v_unidad text; v_cat uuid; v_cpu numeric; v_cpm numeric; v_smin numeric;
  v_red text; v_smax numeric; v_ademanda boolean; v_iva numeric;
  v_ub text; v_cpd text; v_cobra text; v_cobra_ant text; v_cpd_item text;  -- A2b
  v_otro_estado text;
  v_nom uuid;  -- Nomenclador v2 T4: ítem del nomenclador (null en p_datos = crear uno)
  v_p jsonb;
  v_principal uuid;
  v_principal_activo boolean;
  v_par compras_item_proveedores%rowtype;
  v_prov_id uuid; v_prov_nombre text; v_prov_estado text;
  v_precio numeric; v_precio_ant numeric; v_codigo text; v_es_ppal boolean; v_activo boolean;
begin
  if not tiene_acceso_compras() then raise exception 'No autorizado'; end if;

  -- 1. Claves
  p_datos := coalesce(p_datos, '{}'::jsonb);
  if jsonb_typeof(p_datos) <> 'object' then raise exception 'Los datos del insumo no son válidos.'; end if;
  for v_k in select jsonb_object_keys(p_datos) loop
    if not (v_k = any(v_campos)) then
      raise exception 'El campo "%" no se edita desde Insumos.', v_k;
    end if;
  end loop;

  -- 2. Valores presentes
  if p_datos ? 'nombre' then
    v_nombre := btrim(p_datos->>'nombre');
    if coalesce(v_nombre, '') = '' then raise exception 'El nombre es obligatorio.'; end if;
  end if;
  if p_datos ? 'unidad' then
    v_unidad := btrim(p_datos->>'unidad');
    if coalesce(v_unidad, '') = '' then raise exception 'La unidad de compra es obligatoria.'; end if;
  end if;
  if p_datos ? 'categoria_id' then
    v_cat := nullif(p_datos->>'categoria_id', '')::uuid;
    if v_cat is not null and not exists (select 1 from compras_categorias where id = v_cat) then
      raise exception 'Esa categoría no existe. Recargá la página.';
    end if;
  end if;
  if p_datos ? 'cantidad_por_unidad' then
    v_cpu := (p_datos->>'cantidad_por_unidad')::numeric;
    if v_cpu is null or v_cpu <= 0 then raise exception 'Lo que trae cada unidad tiene que ser mayor a 0.'; end if;
  end if;
  if p_datos ? 'cantidad_por_masa' then
    v_cpm := (p_datos->>'cantidad_por_masa')::numeric;
    if v_cpm is null or v_cpm < 0 then raise exception 'La cantidad por masa no puede ser negativa.'; end if;
  end if;
  if p_datos ? 'stock_minimo' then
    v_smin := (p_datos->>'stock_minimo')::numeric;
    if v_smin is null or v_smin < 0 then raise exception 'El stock mínimo no puede ser negativo.'; end if;
  end if;
  if p_datos ? 'redondeo' then
    v_red := p_datos->>'redondeo';
    if v_red is null or v_red not in ('estandar', 'siempre_arriba', 'siempre_abajo', 'sin_calculo') then
      raise exception 'Elegí un redondeo válido.';
    end if;
  end if;
  if p_datos ? 'stock_maximo' then
    v_smax := (p_datos->>'stock_maximo')::numeric;
    if v_smax is not null and v_smax <= 0 then raise exception 'El stock máximo tiene que ser mayor a 0, o quedar vacío.'; end if;
  end if;
  if p_datos ? 'a_demanda' then
    v_ademanda := (p_datos->>'a_demanda')::boolean;
    if v_ademanda is null then raise exception 'Indicá si el insumo se pide a demanda.'; end if;
  end if;
  if p_datos ? 'alicuota_iva' then
    v_iva := (p_datos->>'alicuota_iva')::numeric;
    if v_iva is null or v_iva not in (0, 2.5, 5, 10.5, 21, 27) then raise exception 'Elegí una alícuota de IVA válida.'; end if;
  end if;
  -- A2b
  if p_datos ? 'unidad_base' then
    v_ub := p_datos->>'unidad_base';
    if v_ub is null or v_ub not in ('kg', 'unidades', 'litros') then raise exception 'Elegí la unidad base: kg, unidades o litros.'; end if;
  end if;
  if p_datos ? 'cobra_por_default' then
    v_cpd := p_datos->>'cobra_por_default';
    if v_cpd is null or v_cpd not in ('unidad', 'base') then raise exception 'Elegí cómo se cobra por defecto.'; end if;
  end if;

  -- Nomenclador v2 T4: el ítem se valida en el trigger de compras_items.
  if p_datos ? 'nomenclador_item_id' then
    v_nom := nullif(p_datos->>'nomenclador_item_id', '')::uuid;
  end if;

  -- 3. Crear / editar
  if v_id is null then
    if v_nombre is null then raise exception 'El nombre es obligatorio.'; end if;
    if v_unidad is null then raise exception 'La unidad de compra es obligatoria.'; end if;
    if v_ub is null then raise exception 'Elegí la unidad base del insumo.'; end if;  -- A2b
    if p_proveedores is null or jsonb_typeof(p_proveedores) <> 'array' or jsonb_array_length(p_proveedores) = 0 then
      raise exception 'El insumo necesita al menos un proveedor activo.';
    end if;
  else
    -- A2b (E15): NO KEY UPDATE no choca con el KEY SHARE que toma el historial
    -- desde confirmar factura, y sigue serializando dos ediciones del insumo.
    select * into v_old from compras_items where id = v_id for no key update;
    if not found then raise exception 'No encontramos el insumo. Recargá la página.'; end if;
  end if;

  -- 4. Nombre único (sin distinguir mayúsculas ni espacios de los bordes)
  if v_nombre is not null then
    select estado into v_otro_estado from compras_items
    where lower(btrim(nombre)) = lower(v_nombre) and id is distinct from v_id
    limit 1;
    if found then
      if v_otro_estado = 'archivado' then
        raise exception 'Ya existe un insumo llamado "%" (archivado): reactivalo en lugar de crear otro.', v_nombre;
      end if;
      raise exception 'Ya existe un insumo llamado "%".', v_nombre;
    end if;
  end if;

  -- 5. Escribir el insumo
  -- Nomenclador v2 T4: sin ítem elegido, se crea (o se reusa por nombre) uno
  -- «a revisar». En una edición solo si se pidió explícitamente (clave con null).
  if v_nom is null and (v_id is null or p_datos ? 'nomenclador_item_id') then
    v_nom := _nomenclador_crear_desde_compras(
      coalesce(v_nombre, v_old.nombre),
      case when p_datos ? 'categoria_id' then v_cat else v_old.categoria_id end,
      coalesce(v_ub, v_old.unidad_base));
  end if;

  if v_id is null then
    -- Los coalesce replican los defaults de la tabla.
    insert into compras_items (nombre, unidad, categoria_id, cantidad_por_unidad, cantidad_por_masa,
                               stock_minimo, redondeo, stock_maximo, a_demanda, alicuota_iva,
                               unidad_base, cobra_por_default,  -- A2b
                               nomenclador_item_id)             -- Nomenclador v2 T4
    values (v_nombre, v_unidad, v_cat, coalesce(v_cpu, 1), coalesce(v_cpm, 0),
            coalesce(v_smin, 0), coalesce(v_red, 'estandar'), v_smax, coalesce(v_ademanda, false), coalesce(v_iva, 21),
            v_ub, coalesce(v_cpd, 'unidad'),
            v_nom)
    returning * into v_new;
    v_id := v_new.id;
    perform _compras_item_hist(v_id, v_lote, 'creado', null, null, v_new.nombre);
  elsif p_datos <> '{}'::jsonb then
    update compras_items set
      nombre              = case when p_datos ? 'nombre'              then v_nombre   else nombre              end,
      unidad              = case when p_datos ? 'unidad'              then v_unidad   else unidad              end,
      categoria_id        = case when p_datos ? 'categoria_id'        then v_cat      else categoria_id        end,
      cantidad_por_unidad = case when p_datos ? 'cantidad_por_unidad' then v_cpu      else cantidad_por_unidad end,
      cantidad_por_masa   = case when p_datos ? 'cantidad_por_masa'   then v_cpm      else cantidad_por_masa   end,
      stock_minimo        = case when p_datos ? 'stock_minimo'        then v_smin     else stock_minimo        end,
      redondeo            = case when p_datos ? 'redondeo'            then v_red      else redondeo            end,
      stock_maximo        = case when p_datos ? 'stock_maximo'        then v_smax     else stock_maximo        end,
      a_demanda           = case when p_datos ? 'a_demanda'           then v_ademanda else a_demanda           end,
      alicuota_iva        = case when p_datos ? 'alicuota_iva'        then v_iva      else alicuota_iva        end,
      unidad_base         = case when p_datos ? 'unidad_base'         then v_ub       else unidad_base         end,  -- A2b
      cobra_por_default   = case when p_datos ? 'cobra_por_default'   then v_cpd      else cobra_por_default   end,  -- A2b
      nomenclador_item_id = case when p_datos ? 'nomenclador_item_id' then v_nom    else nomenclador_item_id end   -- Nomenclador v2 T4
    where id = v_id
    returning * into v_new;

    -- Se compara con el tipo real (numeric con numeric) y se guarda texto legible.
    insert into compras_items_historial (item_id, lote, campo, valor_anterior, valor_nuevo, creado_por)
    select v_id, v_lote, c.campo, c.ant, c.nue, auth.uid()
    from (values
      ('nombre',              v_old.nombre is distinct from v_new.nombre,                           v_old.nombre, v_new.nombre),
      ('unidad',              v_old.unidad is distinct from v_new.unidad,                           v_old.unidad, v_new.unidad),
      ('categoria',           v_old.categoria_id is distinct from v_new.categoria_id,
                              (select nombre from compras_categorias where id = v_old.categoria_id),
                              (select nombre from compras_categorias where id = v_new.categoria_id)),
      ('cantidad_por_unidad', v_old.cantidad_por_unidad is distinct from v_new.cantidad_por_unidad,
                              _compras_num_txt(v_old.cantidad_por_unidad), _compras_num_txt(v_new.cantidad_por_unidad)),
      ('cantidad_por_masa',   v_old.cantidad_por_masa is distinct from v_new.cantidad_por_masa,
                              _compras_num_txt(v_old.cantidad_por_masa), _compras_num_txt(v_new.cantidad_por_masa)),
      ('stock_minimo',        v_old.stock_minimo is distinct from v_new.stock_minimo,
                              _compras_num_txt(v_old.stock_minimo), _compras_num_txt(v_new.stock_minimo)),
      ('stock_maximo',        v_old.stock_maximo is distinct from v_new.stock_maximo,
                              _compras_num_txt(v_old.stock_maximo), _compras_num_txt(v_new.stock_maximo)),
      ('redondeo',            v_old.redondeo is distinct from v_new.redondeo,                       v_old.redondeo, v_new.redondeo),
      ('a_demanda',           v_old.a_demanda is distinct from v_new.a_demanda,
                              case when v_old.a_demanda then 'sí' else 'no' end,
                              case when v_new.a_demanda then 'sí' else 'no' end),
      ('alicuota_iva',        v_old.alicuota_iva is distinct from v_new.alicuota_iva,
                              _compras_num_txt(v_old.alicuota_iva), _compras_num_txt(v_new.alicuota_iva)),
      -- A2b: valores crudos; la pantalla los traduce.
      ('unidad_base',         v_old.unidad_base is distinct from v_new.unidad_base,             v_old.unidad_base,       v_new.unidad_base),
      ('cobra_por_default',   v_old.cobra_por_default is distinct from v_new.cobra_por_default, v_old.cobra_por_default, v_new.cobra_por_default),
      -- Nomenclador v2 T4: código y nombre del ítem.
      ('nomenclador',         v_old.nomenclador_item_id is distinct from v_new.nomenclador_item_id,
                              (select codigo || ' ' || nombre from nomenclador_items where id = v_old.nomenclador_item_id),
                              (select codigo || ' ' || nombre from nomenclador_items where id = v_new.nomenclador_item_id))
    ) c(campo, cambio, ant, nue)
    where c.cambio;
  end if;

  -- 6. Proveedores
  if p_proveedores is not null then
    if jsonb_typeof(p_proveedores) <> 'array' then raise exception 'Los proveedores del insumo no son válidos.'; end if;
    if exists (select 1 from jsonb_array_elements(p_proveedores) e where nullif(e->>'proveedor_id', '') is null) then
      raise exception 'Elegí el proveedor de cada línea.';
    end if;
    if (select count(*) <> count(distinct e->>'proveedor_id') from jsonb_array_elements(p_proveedores) e) then
      raise exception 'Hay un proveedor repetido.';
    end if;
    if not exists (select 1 from jsonb_array_elements(p_proveedores) e
                   where coalesce((e->>'activo')::boolean, true)) then
      raise exception 'El insumo necesita al menos un proveedor activo.';
    end if;
    if (select count(*) from jsonb_array_elements(p_proveedores) e
        where coalesce((e->>'es_principal')::boolean, false)) <> 1 then
      raise exception 'Marcá un solo proveedor principal (la estrella).';
    end if;
    select (e->>'proveedor_id')::uuid, coalesce((e->>'activo')::boolean, true)
      into v_principal, v_principal_activo
    from jsonb_array_elements(p_proveedores) e
    where coalesce((e->>'es_principal')::boolean, false);
    if not v_principal_activo then raise exception 'El proveedor principal tiene que estar activo.'; end if;

    select cobra_por_default into v_cpd_item from compras_items where id = v_id;  -- A2b

    -- 6.2 Quitados (están en la base y no vienen en el array)
    for v_par in
      select cip.* from compras_item_proveedores cip
      where cip.item_id = v_id
        and not exists (select 1 from jsonb_array_elements(p_proveedores) e
                        where (e->>'proveedor_id')::uuid = cip.proveedor_id)
      order by cip.created_at
      for update
    loop
      select nombre into v_prov_nombre from proveedores where id = v_par.proveedor_id;
      if _compras_par_tiene_historia(v_id, v_par.proveedor_id) then
        update compras_item_proveedores set activo = false, es_principal = false where id = v_par.id;
        perform _compras_item_hist(v_id, v_lote, 'proveedor.activo', v_par.proveedor_id,
                                   case when v_par.activo then 'sí' else 'no' end, 'no');
        perform _compras_item_hist(v_id, v_lote, 'proveedor.principal', v_par.proveedor_id,
                                   case when v_par.es_principal then 'sí' else 'no' end, 'no');
      else
        delete from compras_item_proveedores where id = v_par.id;
        perform _compras_item_hist(v_id, v_lote, 'proveedor', v_par.proveedor_id, v_prov_nombre, null);
      end if;
    end loop;

    -- 6.3 Apagar las estrellas que dejan de ser principales antes de prender
    -- la nueva (si no, choca con el índice único parcial).
    for v_par in
      update compras_item_proveedores set es_principal = false
      where item_id = v_id and es_principal and proveedor_id <> v_principal
      returning *
    loop
      perform _compras_item_hist(v_id, v_lote, 'proveedor.principal', v_par.proveedor_id, 'sí', 'no');
    end loop;

    -- 6.4 Cada elemento
    for v_p in select e from jsonb_array_elements(p_proveedores) e loop
      v_prov_id    := (v_p->>'proveedor_id')::uuid;
      v_es_ppal    := coalesce((v_p->>'es_principal')::boolean, false);
      v_activo     := coalesce((v_p->>'activo')::boolean, true);
      v_codigo     := nullif(btrim(v_p->>'codigo_proveedor'), '');
      v_precio     := (v_p->>'precio_ref')::numeric;
      v_precio_ant := (v_p->>'precio_ref_anterior')::numeric;
      v_cobra      := nullif(v_p->>'cobra_por', '');           -- A2b
      v_cobra_ant  := nullif(v_p->>'cobra_por_anterior', '');  -- A2b
      if v_precio is not null and v_precio < 0 then
        raise exception 'El precio de referencia no puede ser negativo.';
      end if;
      if v_cobra is not null and v_cobra not in ('unidad', 'base') then
        raise exception 'Cobra por: elegí % o la unidad base.', 'la unidad de compra';
      end if;

      select nombre, estado into v_prov_nombre, v_prov_estado from proveedores where id = v_prov_id;

      select * into v_par from compras_item_proveedores
      where item_id = v_id and proveedor_id = v_prov_id
      for update;

      if not found then
        if v_prov_estado is distinct from 'activo' then
          raise exception 'Ese proveedor no existe o está archivado.';
        end if;
        insert into compras_item_proveedores (item_id, proveedor_id, es_principal, activo, precio_ref, codigo_proveedor, cobra_por)
        values (v_id, v_prov_id, v_es_ppal, v_activo, v_precio, v_codigo, coalesce(v_cobra, v_cpd_item));
        perform _compras_item_hist(v_id, v_lote, 'proveedor', v_prov_id, null, v_prov_nombre);
        perform _compras_item_hist(v_id, v_lote, 'proveedor.cobra_por', v_prov_id, null, coalesce(v_cobra, v_cpd_item));  -- A2b
        perform _compras_item_hist(v_id, v_lote, 'proveedor.precio_ref', v_prov_id, null, _compras_num_txt(v_precio));
      else
        -- A2b: cobra_por antes que precio_ref, así el historial queda "Cobra por" y después "Precio ref.".
        if v_cobra is not null and v_cobra is distinct from v_par.cobra_por then
          if v_cobra_ant is distinct from v_par.cobra_por then
            raise exception 'Cómo cobra % cambió mientras editabas (lo cambió una factura). Recargá la página.',
              coalesce(v_prov_nombre, 'el proveedor');
          end if;
          update compras_item_proveedores set cobra_por = v_cobra where id = v_par.id;
          perform _compras_item_hist(v_id, v_lote, 'proveedor.cobra_por', v_prov_id, v_par.cobra_por, v_cobra);
        end if;
        -- precio_ref: solo si el usuario lo tocó (E2).
        if v_precio is distinct from v_precio_ant then
          if v_par.precio_ref is distinct from v_precio_ant then
            raise exception 'El precio de referencia de % cambió mientras editabas (ahora %). Recargá la página y volvé a intentar.',
              v_prov_nombre, coalesce(_compras_num_txt(v_par.precio_ref), 'sin precio');
          end if;
          update compras_item_proveedores set precio_ref = v_precio where id = v_par.id;
          perform _compras_item_hist(v_id, v_lote, 'proveedor.precio_ref', v_prov_id,
                                     _compras_num_txt(v_par.precio_ref), _compras_num_txt(v_precio));
        end if;
        if v_codigo is distinct from v_par.codigo_proveedor then
          update compras_item_proveedores set codigo_proveedor = v_codigo where id = v_par.id;
          perform _compras_item_hist(v_id, v_lote, 'proveedor.codigo', v_prov_id, v_par.codigo_proveedor, v_codigo);
        end if;
        if v_activo is distinct from v_par.activo then
          if v_activo and v_prov_estado is distinct from 'activo' then
            raise exception 'El proveedor % está archivado: no se puede volver a usar.', coalesce(v_prov_nombre, '');
          end if;
          update compras_item_proveedores set activo = v_activo where id = v_par.id;
          perform _compras_item_hist(v_id, v_lote, 'proveedor.activo', v_prov_id,
                                     case when v_par.activo then 'sí' else 'no' end,
                                     case when v_activo then 'sí' else 'no' end);
        end if;
        if v_es_ppal is distinct from v_par.es_principal then
          update compras_item_proveedores set es_principal = v_es_ppal where id = v_par.id;
          perform _compras_item_hist(v_id, v_lote, 'proveedor.principal', v_prov_id,
                                     case when v_par.es_principal then 'sí' else 'no' end,
                                     case when v_es_ppal then 'sí' else 'no' end);
        end if;
      end if;
    end loop;
  end if;

  -- 7. Respuesta
  return jsonb_build_object(
    'item_id', v_id,
    'cambios', (select count(*) from compras_items_historial where lote = v_lote));
end $$;
revoke execute on function public.compras_guardar_insumo(uuid, jsonb, jsonb) from public, anon;
grant  execute on function public.compras_guardar_insumo(uuid, jsonb, jsonb) to authenticated;


-- ---------------------------------------------------------------------------
-- 5. Archivar o cambiar de tipo un ítem que usa Compras
-- ---------------------------------------------------------------------------
-- Cuerpo de 20261030120000 + los chequeos de Compras.

create or replace function public._nomenclador_items_antes()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_usos text;
begin
  if tg_op = 'INSERT' then
    if new.codigo is null then new.codigo := _nomenclador_siguiente_codigo(new.tipo); end if;
    return new;
  end if;

  if new.codigo is distinct from old.codigo and new.tipo = old.tipo then
    raise exception 'El código de un ítem no se puede cambiar.';
  end if;

  if new.tipo <> old.tipo then
    -- Nomenclador v2 T4: lo que usa Compras tiene que seguir siendo materia prima o insumo.
    if new.tipo not in ('materia_prima', 'insumo') then
      select string_agg(nombre, ', ' order by nombre) into v_usos
        from compras_items where nomenclador_item_id = new.id and estado = 'activo';
      if v_usos is not null then
        raise exception 'Compras lo usa como materia prima o insumo (%): no puede ser de otro tipo.', v_usos;
      end if;
    end if;
    if not old.a_revisar then
      raise exception 'El tipo solo se puede cambiar mientras el ítem está "a revisar" (cambia el código).';
    end if;
    new.codigo := _nomenclador_siguiente_codigo(new.tipo);
    if new.tipo in ('materia_prima', 'insumo', 'concepto')
       and exists (select 1 from nomenclador_componentes where item_id = new.id) then
      raise exception 'Ese tipo no lleva composición: primero quitale los componentes.';
    end if;
    if new.tipo = 'concepto'
       and exists (select 1 from nomenclador_componentes where componente_id = new.id) then
      raise exception 'Un concepto no puede ser componente de otro ítem, y este se usa en alguna composición.';
    end if;
  end if;

  if new.estado = 'archivado' and old.estado <> 'archivado' then
    select string_agg(i.codigo || ' ' || i.nombre, ', ' order by i.codigo) into v_usos
      from nomenclador_componentes c
      join nomenclador_items i on i.id = c.item_id
     where c.componente_id = new.id and i.estado = 'activo';
    if v_usos is not null then
      raise exception 'No se puede archivar: lo usan %.', v_usos;
    end if;
    -- Nomenclador v2 T4: tampoco si lo usa un insumo activo de Compras.
    select string_agg(nombre, ', ' order by nombre) into v_usos
      from compras_items where nomenclador_item_id = new.id and estado = 'activo';
    if v_usos is not null then
      raise exception 'No se puede archivar: Compras lo usa en %. Archivá esos insumos o cambiales el ítem primero.', v_usos;
    end if;
  end if;

  if new.estado = 'activo' and old.estado = 'archivado' then
    select string_agg(i.codigo || ' ' || i.nombre, ', ' order by i.codigo) into v_usos
      from nomenclador_componentes c
      join nomenclador_items i on i.id = c.componente_id
     where c.item_id = new.id and i.estado = 'archivado';
    if v_usos is not null then
      raise exception 'No se puede reactivar: lleva componentes archivados (%). Reactivalos o sacalos de la composición.', v_usos;
    end if;
  end if;

  new.updated_at := now();
  new.updated_by := coalesce(auth.uid(), new.updated_by);
  return new;
end $$;


-- ---------------------------------------------------------------------------
-- 6. Los ítems que se pueden elegir desde Compras
-- ---------------------------------------------------------------------------
-- Quien compra no tiene por qué ver el nomenclador entero (RLS): esta función
-- le da solo las materias primas e insumos activos, con el permiso de Compras.

create or replace function public.compras_opciones_nomenclador()
returns table (id uuid, codigo text, nombre text, tipo text, unidad_base text, nombres_alternativos text[], a_revisar boolean)
language plpgsql stable security definer set search_path = public as $$
begin
  if not tiene_acceso_compras() then raise exception 'No autorizado'; end if;
  return query
    select i.id, i.codigo, i.nombre, i.tipo, i.unidad_base, i.nombres_alternativos, i.a_revisar
      from nomenclador_items i
     where i.estado = 'activo' and i.tipo in ('materia_prima', 'insumo')
     order by i.codigo;
end $$;

revoke execute on function public.compras_opciones_nomenclador() from public, anon;
grant execute on function public.compras_opciones_nomenclador() to authenticated;
