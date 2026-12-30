export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "14.18"
  }
  public: {
    Tables: {
      ajustes_saldo: {
        Row: {
          anulado_en: string | null
          anulado_motivo: string | null
          anulado_por: string | null
          created_at: string
          cuenta_id: string
          diferencia: number
          fecha: string
          id: string
          motivo: string
          registrado_por: string | null
          saldo_real: number
          saldo_sistema: number
        }
        ComputedFields: never
        Insert: {
          anulado_en?: string | null
          anulado_motivo?: string | null
          anulado_por?: string | null
          created_at?: string
          cuenta_id: string
          diferencia: number
          fecha: string
          id?: string
          motivo: string
          registrado_por?: string | null
          saldo_real: number
          saldo_sistema: number
        }
        Update: {
          anulado_en?: string | null
          anulado_motivo?: string | null
          anulado_por?: string | null
          created_at?: string
          cuenta_id?: string
          diferencia?: number
          fecha?: string
          id?: string
          motivo?: string
          registrado_por?: string | null
          saldo_real?: number
          saldo_sistema?: number
        }
        Relationships: [
          {
            foreignKeyName: "ajustes_saldo_cuenta_id_fkey"
            columns: ["cuenta_id"]
            isOneToOne: false
            referencedRelation: "cajas"
            referencedColumns: ["id"]
          },
        ]
      }
      cajas: {
        Row: {
          activo: boolean | null
          alias_cbu: string | null
          banco: string | null
          created_at: string | null
          dia_cierre: number | null
          id: string
          nombre: string
          razon_social_id: string | null
          saldo_inicial: number | null
          saldo_inicial_fecha: string | null
          tipo: string
          unidad: string | null
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          activo?: boolean | null
          alias_cbu?: string | null
          banco?: string | null
          created_at?: string | null
          dia_cierre?: number | null
          id?: string
          nombre: string
          razon_social_id?: string | null
          saldo_inicial?: number | null
          saldo_inicial_fecha?: string | null
          tipo?: string
          unidad?: string | null
          updated_at?: string
        }
        Update: {
          activo?: boolean | null
          alias_cbu?: string | null
          banco?: string | null
          created_at?: string | null
          dia_cierre?: number | null
          id?: string
          nombre?: string
          razon_social_id?: string | null
          saldo_inicial?: number | null
          saldo_inicial_fecha?: string | null
          tipo?: string
          unidad?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "cajas_razon_social_id_fkey"
            columns: ["razon_social_id"]
            isOneToOne: false
            referencedRelation: "razones_sociales"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cajas_unidad_fkey"
            columns: ["unidad"]
            isOneToOne: false
            referencedRelation: "locales_config"
            referencedColumns: ["sucursal"]
          },
        ]
      }
      catalogo_categorias: {
        Row: {
          activa: boolean
          color: string
          created_at: string
          destino: string
          icono: string | null
          id: string
          nombre: string
          orden: number
          sugerida: boolean
        }
        Insert: {
          activa?: boolean
          color?: string
          created_at?: string
          destino: string
          icono?: string | null
          id?: string
          nombre: string
          orden?: number
          sugerida?: boolean
        }
        Update: {
          activa?: boolean
          color?: string
          created_at?: string
          destino?: string
          icono?: string | null
          id?: string
          nombre?: string
          orden?: number
          sugerida?: boolean
        }
        Relationships: []
      }
      cheques: {
        Row: {
          anulado_motivo: string | null
          banco: string | null
          cobro_id: string | null
          created_at: string
          cuenta_id: string | null
          cuit_librador: string | null
          debito_fecha: string | null
          deposito_cuenta_id: string | null
          deposito_fecha: string | null
          estado: string
          fecha_cobro: string
          fecha_emision: string | null
          id: string
          importe: number
          librador: string | null
          nota: string | null
          numero: string
          pago_id: string | null
          rechazo_fecha: string | null
          rechazo_motivo: string | null
          registrado_por: string | null
          tipo: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          anulado_motivo?: string | null
          banco?: string | null
          cobro_id?: string | null
          created_at?: string
          cuenta_id?: string | null
          cuit_librador?: string | null
          debito_fecha?: string | null
          deposito_cuenta_id?: string | null
          deposito_fecha?: string | null
          estado: string
          fecha_cobro: string
          fecha_emision?: string | null
          id?: string
          importe: number
          librador?: string | null
          nota?: string | null
          numero: string
          pago_id?: string | null
          rechazo_fecha?: string | null
          rechazo_motivo?: string | null
          registrado_por?: string | null
          tipo: string
          updated_at?: string
        }
        Update: {
          anulado_motivo?: string | null
          banco?: string | null
          cobro_id?: string | null
          created_at?: string
          cuenta_id?: string | null
          cuit_librador?: string | null
          debito_fecha?: string | null
          deposito_cuenta_id?: string | null
          deposito_fecha?: string | null
          estado?: string
          fecha_cobro?: string
          fecha_emision?: string | null
          id?: string
          importe?: number
          librador?: string | null
          nota?: string | null
          numero?: string
          pago_id?: string | null
          rechazo_fecha?: string | null
          rechazo_motivo?: string | null
          registrado_por?: string | null
          tipo?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "cheques_cobro_fk"
            columns: ["cobro_id"]
            isOneToOne: false
            referencedRelation: "cobros"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cheques_cuenta_id_fkey"
            columns: ["cuenta_id"]
            isOneToOne: false
            referencedRelation: "cajas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cheques_deposito_cuenta_id_fkey"
            columns: ["deposito_cuenta_id"]
            isOneToOne: false
            referencedRelation: "cajas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cheques_pago_id_fkey"
            columns: ["pago_id"]
            isOneToOne: false
            referencedRelation: "pagos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cheques_pago_id_fkey"
            columns: ["pago_id"]
            isOneToOne: false
            referencedRelation: "v_gastos_pagos"
            referencedColumns: ["id"]
          },
        ]
      }
      clientes: {
        Row: {
          a_revisar: boolean
          activo: boolean
          codigo: string | null
          condicion_iva: string | null
          created_at: string
          credito: boolean
          cuit: string | null
          es_sucursal: boolean
          id: string
          limite_credito: number | null
          local: string | null
          nombre: string
          posberry_actualizado: string | null
          posberry_id: string | null
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          a_revisar?: boolean
          activo?: boolean
          codigo?: string | null
          condicion_iva?: string | null
          created_at?: string
          credito?: boolean
          cuit?: string | null
          es_sucursal?: boolean
          id?: string
          limite_credito?: number | null
          local?: string | null
          nombre: string
          posberry_actualizado?: string | null
          posberry_id?: string | null
          updated_at?: string
        }
        Update: {
          a_revisar?: boolean
          activo?: boolean
          codigo?: string | null
          condicion_iva?: string | null
          created_at?: string
          credito?: boolean
          cuit?: string | null
          es_sucursal?: boolean
          id?: string
          limite_credito?: number | null
          local?: string | null
          nombre?: string
          posberry_actualizado?: string | null
          posberry_id?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "clientes_local_fkey"
            columns: ["local"]
            isOneToOne: false
            referencedRelation: "locales_config"
            referencedColumns: ["sucursal"]
          },
        ]
      }
      cobros: {
        Row: {
          anulado_en: string | null
          anulado_motivo: string | null
          anulado_por: string | null
          cliente_id: string
          concepto: string | null
          created_at: string
          cuenta_id: string | null
          fecha: string
          forma_pago: string
          id: string
          importe: number
          registrado_por: string | null
          unidad: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          anulado_en?: string | null
          anulado_motivo?: string | null
          anulado_por?: string | null
          cliente_id: string
          concepto?: string | null
          created_at?: string
          cuenta_id?: string | null
          fecha: string
          forma_pago: string
          id?: string
          importe: number
          registrado_por?: string | null
          unidad: string
          updated_at?: string
        }
        Update: {
          anulado_en?: string | null
          anulado_motivo?: string | null
          anulado_por?: string | null
          cliente_id?: string
          concepto?: string | null
          created_at?: string
          cuenta_id?: string | null
          fecha?: string
          forma_pago?: string
          id?: string
          importe?: number
          registrado_por?: string | null
          unidad?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "cobros_cliente_id_fkey"
            columns: ["cliente_id"]
            isOneToOne: false
            referencedRelation: "clientes"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cobros_cuenta_id_fkey"
            columns: ["cuenta_id"]
            isOneToOne: false
            referencedRelation: "cajas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cobros_unidad_fkey"
            columns: ["unidad"]
            isOneToOne: false
            referencedRelation: "locales_config"
            referencedColumns: ["sucursal"]
          },
        ]
      }
      cobros_aplicaciones: {
        Row: {
          cobro_id: string
          creado_por: string | null
          created_at: string
          factura_id: string
          id: string
          monto: number
        }
        ComputedFields: never
        Insert: {
          cobro_id: string
          creado_por?: string | null
          created_at?: string
          factura_id: string
          id?: string
          monto: number
        }
        Update: {
          cobro_id?: string
          creado_por?: string | null
          created_at?: string
          factura_id?: string
          id?: string
          monto?: number
        }
        Relationships: [
          {
            foreignKeyName: "cobros_aplicaciones_cobro_id_fkey"
            columns: ["cobro_id"]
            isOneToOne: false
            referencedRelation: "cobros"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cobros_aplicaciones_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "facturas_venta"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cobros_aplicaciones_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_facturas_venta"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_avisos_corridas: {
        Row: {
          corrida_en: string
          error: string | null
          id: string
          origen: string
          por: string | null
          resultado: Json
        }
        Insert: {
          corrida_en?: string
          error?: string | null
          id?: string
          origen: string
          por?: string | null
          resultado?: Json
        }
        Update: {
          corrida_en?: string
          error?: string | null
          id?: string
          origen?: string
          por?: string | null
          resultado?: Json
        }
        Relationships: [
          {
            foreignKeyName: "compras_avisos_corridas_por_fkey"
            columns: ["por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_avisos_enviados: {
        Row: {
          entidad_id: string
          enviado_en: string
          envios: number
          huella: string
          id: string
          pedido_id: string | null
          primer_aviso_en: string
          tipo: string
        }
        Insert: {
          entidad_id: string
          enviado_en?: string
          envios?: number
          huella?: string
          id?: string
          pedido_id?: string | null
          primer_aviso_en?: string
          tipo: string
        }
        Update: {
          entidad_id?: string
          enviado_en?: string
          envios?: number
          huella?: string
          id?: string
          pedido_id?: string | null
          primer_aviso_en?: string
          tipo?: string
        }
        Relationships: []
      }
      compras_categorias: {
        Row: {
          id: string
          nombre: string
          orden: number
          tipo_nomenclador: string
        }
        Insert: {
          id?: string
          nombre: string
          orden?: number
          tipo_nomenclador?: string
        }
        Update: {
          id?: string
          nombre?: string
          orden?: number
          tipo_nomenclador?: string
        }
        Relationships: []
      }
      compras_config: {
        Row: {
          clave: string
          descripcion: string | null
          updated_at: string
          valor: Json
        }
        Insert: {
          clave: string
          descripcion?: string | null
          updated_at?: string
          valor: Json
        }
        Update: {
          clave?: string
          descripcion?: string | null
          updated_at?: string
          valor?: Json
        }
        Relationships: []
      }
      compras_devolucion_items: {
        Row: {
          cantidad: number
          cantidad_base: number | null
          descripcion: string
          devolucion_id: string
          factura_item_id: string | null
          id: string
          item_id: string | null
          orden: number
          pedido_item_id: string | null
          precio_correcto: number | null
          unidad: string | null
        }
        Insert: {
          cantidad: number
          cantidad_base?: number | null
          descripcion: string
          devolucion_id: string
          factura_item_id?: string | null
          id?: string
          item_id?: string | null
          orden?: number
          pedido_item_id?: string | null
          precio_correcto?: number | null
          unidad?: string | null
        }
        Update: {
          cantidad?: number
          cantidad_base?: number | null
          descripcion?: string
          devolucion_id?: string
          factura_item_id?: string | null
          id?: string
          item_id?: string | null
          orden?: number
          pedido_item_id?: string | null
          precio_correcto?: number | null
          unidad?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_devolucion_items_devolucion_id_fkey"
            columns: ["devolucion_id"]
            isOneToOne: false
            referencedRelation: "compras_devoluciones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devolucion_items_devolucion_id_fkey"
            columns: ["devolucion_id"]
            isOneToOne: false
            referencedRelation: "v_compras_devoluciones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devolucion_items_devolucion_id_fkey"
            columns: ["devolucion_id"]
            isOneToOne: false
            referencedRelation: "v_compras_facturas"
            referencedColumns: ["devolucion_id"]
          },
          {
            foreignKeyName: "compras_devolucion_items_factura_item_id_fkey"
            columns: ["factura_item_id"]
            isOneToOne: false
            referencedRelation: "compras_factura_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devolucion_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devolucion_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "compras_devolucion_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devolucion_items_pedido_item_id_fkey"
            columns: ["pedido_item_id"]
            isOneToOne: false
            referencedRelation: "compras_pedido_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devolucion_items_pedido_item_id_fkey"
            columns: ["pedido_item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_pedido_pendiente"
            referencedColumns: ["pedido_item_id"]
          },
        ]
      }
      compras_devolucion_motivos: {
        Row: {
          activo: boolean
          corrige_precio: boolean
          created_at: string
          devuelve_mercaderia: boolean
          id: string
          nombre: string
          orden: number
        }
        Insert: {
          activo?: boolean
          corrige_precio?: boolean
          created_at?: string
          devuelve_mercaderia?: boolean
          id?: string
          nombre: string
          orden?: number
        }
        Update: {
          activo?: boolean
          corrige_precio?: boolean
          created_at?: string
          devuelve_mercaderia?: boolean
          id?: string
          nombre?: string
          orden?: number
        }
        Relationships: []
      }
      compras_devoluciones: {
        Row: {
          anulada_en: string | null
          anulada_motivo: string | null
          anulada_por: string | null
          corrige_precio: boolean
          creado_por: string | null
          created_at: string
          devuelve_mercaderia: boolean
          estado: string
          factura_id: string | null
          id: string
          motivo_id: string
          motivo_nombre: string
          nota: string | null
          nota_credito_id: string | null
          pedido_id: string
          repone: boolean
          secuencia: number
        }
        Insert: {
          anulada_en?: string | null
          anulada_motivo?: string | null
          anulada_por?: string | null
          corrige_precio: boolean
          creado_por?: string | null
          created_at?: string
          devuelve_mercaderia: boolean
          estado?: string
          factura_id?: string | null
          id?: string
          motivo_id: string
          motivo_nombre: string
          nota?: string | null
          nota_credito_id?: string | null
          pedido_id: string
          repone: boolean
          secuencia: number
        }
        Update: {
          anulada_en?: string | null
          anulada_motivo?: string | null
          anulada_por?: string | null
          corrige_precio?: boolean
          creado_por?: string | null
          created_at?: string
          devuelve_mercaderia?: boolean
          estado?: string
          factura_id?: string | null
          id?: string
          motivo_id?: string
          motivo_nombre?: string
          nota?: string | null
          nota_credito_id?: string | null
          pedido_id?: string
          repone?: boolean
          secuencia?: number
        }
        Relationships: [
          {
            foreignKeyName: "compras_devoluciones_anulada_por_fkey"
            columns: ["anulada_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devoluciones_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devoluciones_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devoluciones_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devoluciones_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_gastos"
            referencedColumns: ["factura_id"]
          },
          {
            foreignKeyName: "compras_devoluciones_motivo_id_fkey"
            columns: ["motivo_id"]
            isOneToOne: false
            referencedRelation: "compras_devolucion_motivos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devoluciones_nota_credito_id_fkey"
            columns: ["nota_credito_id"]
            isOneToOne: false
            referencedRelation: "compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devoluciones_nota_credito_id_fkey"
            columns: ["nota_credito_id"]
            isOneToOne: false
            referencedRelation: "v_compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devoluciones_nota_credito_id_fkey"
            columns: ["nota_credito_id"]
            isOneToOne: false
            referencedRelation: "v_gastos"
            referencedColumns: ["factura_id"]
          },
          {
            foreignKeyName: "compras_devoluciones_pedido_id_fkey"
            columns: ["pedido_id"]
            isOneToOne: false
            referencedRelation: "compras_pedidos"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_factura_discrepancias: {
        Row: {
          cantidad_facturada: number
          cantidad_recibida: number
          clave: string
          created_at: string
          descripcion: string
          devolucion_id: string | null
          diferencia: number | null
          factura_id: string
          id: string
          item_id: string
          movimiento_id: string | null
          nota: string | null
          pedido_item_id: string | null
          resolucion: string
          resuelto_en: string | null
          resuelto_por: string | null
          unidad: string | null
          updated_at: string
        }
        Insert: {
          cantidad_facturada: number
          cantidad_recibida: number
          clave: string
          created_at?: string
          descripcion: string
          devolucion_id?: string | null
          diferencia?: number | null
          factura_id: string
          id?: string
          item_id: string
          movimiento_id?: string | null
          nota?: string | null
          pedido_item_id?: string | null
          resolucion?: string
          resuelto_en?: string | null
          resuelto_por?: string | null
          unidad?: string | null
          updated_at?: string
        }
        Update: {
          cantidad_facturada?: number
          cantidad_recibida?: number
          clave?: string
          created_at?: string
          descripcion?: string
          devolucion_id?: string | null
          diferencia?: number | null
          factura_id?: string
          id?: string
          item_id?: string
          movimiento_id?: string | null
          nota?: string | null
          pedido_item_id?: string | null
          resolucion?: string
          resuelto_en?: string | null
          resuelto_por?: string | null
          unidad?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "compras_factura_discrepancias_devolucion_id_fkey"
            columns: ["devolucion_id"]
            isOneToOne: false
            referencedRelation: "compras_devoluciones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_devolucion_id_fkey"
            columns: ["devolucion_id"]
            isOneToOne: false
            referencedRelation: "v_compras_devoluciones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_devolucion_id_fkey"
            columns: ["devolucion_id"]
            isOneToOne: false
            referencedRelation: "v_compras_facturas"
            referencedColumns: ["devolucion_id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_gastos"
            referencedColumns: ["factura_id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_movimiento_id_fkey"
            columns: ["movimiento_id"]
            isOneToOne: false
            referencedRelation: "compras_stock_movimientos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_movimiento_id_fkey"
            columns: ["movimiento_id"]
            isOneToOne: false
            referencedRelation: "v_compras_stock_movimientos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_pedido_item_id_fkey"
            columns: ["pedido_item_id"]
            isOneToOne: false
            referencedRelation: "compras_pedido_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_pedido_item_id_fkey"
            columns: ["pedido_item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_pedido_pendiente"
            referencedColumns: ["pedido_item_id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_resuelto_por_fkey"
            columns: ["resuelto_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_factura_items: {
        Row: {
          alicuota_iva: number
          cantidad: number
          cantidad_base: number | null
          descripcion: string
          factura_id: string
          id: string
          item_id: string | null
          iva: number | null
          orden: number
          pedido_item_id: string | null
          precio_por: string
          precio_unitario: number
          subtotal: number | null
          unidad: string | null
        }
        Insert: {
          alicuota_iva?: number
          cantidad: number
          cantidad_base?: number | null
          descripcion: string
          factura_id: string
          id?: string
          item_id?: string | null
          iva?: number | null
          orden?: number
          pedido_item_id?: string | null
          precio_por?: string
          precio_unitario?: number
          subtotal?: number | null
          unidad?: string | null
        }
        Update: {
          alicuota_iva?: number
          cantidad?: number
          cantidad_base?: number | null
          descripcion?: string
          factura_id?: string
          id?: string
          item_id?: string | null
          iva?: number | null
          orden?: number
          pedido_item_id?: string | null
          precio_por?: string
          precio_unitario?: number
          subtotal?: number | null
          unidad?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_factura_items_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_items_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_items_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_gastos"
            referencedColumns: ["factura_id"]
          },
          {
            foreignKeyName: "compras_factura_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "compras_factura_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_items_pedido_item_id_fkey"
            columns: ["pedido_item_id"]
            isOneToOne: false
            referencedRelation: "compras_pedido_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_items_pedido_item_id_fkey"
            columns: ["pedido_item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_pedido_pendiente"
            referencedColumns: ["pedido_item_id"]
          },
        ]
      }
      compras_facturas: {
        Row: {
          anulada_en: string | null
          anulada_motivo: string | null
          anulada_por: string | null
          confirmada_en: string | null
          confirmada_por: string | null
          creado_por: string | null
          created_at: string
          estado: string
          factura_origen_id: string | null
          fecha: string
          fecha_vencimiento: string | null
          gasto_descontado: number | null
          gasto_forma_pago_anterior: string | null
          gasto_generado: boolean
          gasto_id: string | null
          id: string
          iva: number
          mercaderia_llego: boolean | null
          nc_gasto: string | null
          numero: string
          numero_normalizado: string | null
          observaciones: string | null
          pedido_id: string
          proveedor_id: string
          subtotal: number
          tipo_comprobante: string
          total: number
          total_papel: number | null
        }
        Insert: {
          anulada_en?: string | null
          anulada_motivo?: string | null
          anulada_por?: string | null
          confirmada_en?: string | null
          confirmada_por?: string | null
          creado_por?: string | null
          created_at?: string
          estado?: string
          factura_origen_id?: string | null
          fecha: string
          fecha_vencimiento?: string | null
          gasto_descontado?: number | null
          gasto_forma_pago_anterior?: string | null
          gasto_generado?: boolean
          gasto_id?: string | null
          id?: string
          iva?: number
          mercaderia_llego?: boolean | null
          nc_gasto?: string | null
          numero: string
          numero_normalizado?: string | null
          observaciones?: string | null
          pedido_id: string
          proveedor_id: string
          subtotal?: number
          tipo_comprobante?: string
          total?: number
          total_papel?: number | null
        }
        Update: {
          anulada_en?: string | null
          anulada_motivo?: string | null
          anulada_por?: string | null
          confirmada_en?: string | null
          confirmada_por?: string | null
          creado_por?: string | null
          created_at?: string
          estado?: string
          factura_origen_id?: string | null
          fecha?: string
          fecha_vencimiento?: string | null
          gasto_descontado?: number | null
          gasto_forma_pago_anterior?: string | null
          gasto_generado?: boolean
          gasto_id?: string | null
          id?: string
          iva?: number
          mercaderia_llego?: boolean | null
          nc_gasto?: string | null
          numero?: string
          numero_normalizado?: string | null
          observaciones?: string | null
          pedido_id?: string
          proveedor_id?: string
          subtotal?: number
          tipo_comprobante?: string
          total?: number
          total_papel?: number | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_facturas_anulada_por_fkey"
            columns: ["anulada_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_facturas_confirmada_por_fkey"
            columns: ["confirmada_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_facturas_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_facturas_factura_origen_id_fkey"
            columns: ["factura_origen_id"]
            isOneToOne: false
            referencedRelation: "compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_facturas_factura_origen_id_fkey"
            columns: ["factura_origen_id"]
            isOneToOne: false
            referencedRelation: "v_compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_facturas_factura_origen_id_fkey"
            columns: ["factura_origen_id"]
            isOneToOne: false
            referencedRelation: "v_gastos"
            referencedColumns: ["factura_id"]
          },
          {
            foreignKeyName: "compras_facturas_gasto_id_fkey"
            columns: ["gasto_id"]
            isOneToOne: false
            referencedRelation: "gastos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_facturas_gasto_id_fkey"
            columns: ["gasto_id"]
            isOneToOne: false
            referencedRelation: "v_gastos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_facturas_pedido_id_fkey"
            columns: ["pedido_id"]
            isOneToOne: false
            referencedRelation: "compras_pedidos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_facturas_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_item_proveedores: {
        Row: {
          activo: boolean
          cobra_por: string
          codigo_proveedor: string | null
          created_at: string
          es_principal: boolean
          id: string
          item_id: string
          precio_ref: number | null
          proveedor_id: string
        }
        Insert: {
          activo?: boolean
          cobra_por?: string
          codigo_proveedor?: string | null
          created_at?: string
          es_principal?: boolean
          id?: string
          item_id: string
          precio_ref?: number | null
          proveedor_id: string
        }
        Update: {
          activo?: boolean
          cobra_por?: string
          codigo_proveedor?: string | null
          created_at?: string
          es_principal?: boolean
          id?: string
          item_id?: string
          precio_ref?: number | null
          proveedor_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "compras_item_proveedores_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_item_proveedores_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "compras_item_proveedores_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_item_proveedores_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_items: {
        Row: {
          a_demanda: boolean
          alicuota_iva: number
          cantidad_por_masa: number
          cantidad_por_unidad: number
          categoria_id: string | null
          cobra_por_default: string
          created_at: string | null
          estado: string
          id: string
          nombre: string
          nomenclador_item_id: string | null
          precio: number | null
          redondeo: string
          stock_maximo: number | null
          stock_minimo: number
          unidad: string | null
          unidad_base: string
        }
        Insert: {
          a_demanda?: boolean
          alicuota_iva?: number
          cantidad_por_masa?: number
          cantidad_por_unidad?: number
          categoria_id?: string | null
          cobra_por_default?: string
          created_at?: string | null
          estado?: string
          id?: string
          nombre: string
          nomenclador_item_id?: string | null
          precio?: number | null
          redondeo?: string
          stock_maximo?: number | null
          stock_minimo?: number
          unidad?: string | null
          unidad_base?: string
        }
        Update: {
          a_demanda?: boolean
          alicuota_iva?: number
          cantidad_por_masa?: number
          cantidad_por_unidad?: number
          categoria_id?: string | null
          cobra_por_default?: string
          created_at?: string | null
          estado?: string
          id?: string
          nombre?: string
          nomenclador_item_id?: string | null
          precio?: number | null
          redondeo?: string
          stock_maximo?: number | null
          stock_minimo?: number
          unidad?: string | null
          unidad_base?: string
        }
        Relationships: [
          {
            foreignKeyName: "compras_items_categoria_id_fkey"
            columns: ["categoria_id"]
            isOneToOne: false
            referencedRelation: "compras_categorias"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_items_historial: {
        Row: {
          campo: string
          creado_en: string
          creado_por: string | null
          id: string
          item_id: string
          lote: string
          origen: string
          proveedor_id: string | null
          valor_anterior: string | null
          valor_nuevo: string | null
        }
        Insert: {
          campo: string
          creado_en?: string
          creado_por?: string | null
          id?: string
          item_id: string
          lote: string
          origen?: string
          proveedor_id?: string | null
          valor_anterior?: string | null
          valor_nuevo?: string | null
        }
        Update: {
          campo?: string
          creado_en?: string
          creado_por?: string | null
          id?: string
          item_id?: string
          lote?: string
          origen?: string
          proveedor_id?: string | null
          valor_anterior?: string | null
          valor_nuevo?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_items_historial_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_items_historial_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_items_historial_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "compras_items_historial_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_items_historial_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_pedido_eventos: {
        Row: {
          creado_en: string
          creado_por: string | null
          detalle: Json
          id: string
          pedido_id: string
          tipo: string
        }
        Insert: {
          creado_en?: string
          creado_por?: string | null
          detalle?: Json
          id?: string
          pedido_id: string
          tipo: string
        }
        Update: {
          creado_en?: string
          creado_por?: string | null
          detalle?: Json
          id?: string
          pedido_id?: string
          tipo?: string
        }
        Relationships: [
          {
            foreignKeyName: "compras_pedido_eventos_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_pedido_eventos_pedido_id_fkey"
            columns: ["pedido_id"]
            isOneToOne: false
            referencedRelation: "compras_pedidos"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_pedido_items: {
        Row: {
          cantidad: number
          descripcion: string
          id: string
          item_id: string | null
          orden: number
          pedido_id: string
          solicitud_item_id: string | null
          unidad: string | null
        }
        Insert: {
          cantidad?: number
          descripcion: string
          id?: string
          item_id?: string | null
          orden?: number
          pedido_id: string
          solicitud_item_id?: string | null
          unidad?: string | null
        }
        Update: {
          cantidad?: number
          descripcion?: string
          id?: string
          item_id?: string | null
          orden?: number
          pedido_id?: string
          solicitud_item_id?: string | null
          unidad?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_pedido_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_pedido_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "compras_pedido_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_pedido_items_pedido_id_fkey"
            columns: ["pedido_id"]
            isOneToOne: false
            referencedRelation: "compras_pedidos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_pedido_items_solicitud_item_id_fkey"
            columns: ["solicitud_item_id"]
            isOneToOne: false
            referencedRelation: "compras_solicitud_items"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_pedidos: {
        Row: {
          actualizado_en: string | null
          actualizado_por: string | null
          cerrado_en: string | null
          cerrado_manual_en: string | null
          cerrado_manual_por: string | null
          cierre_motivo: string | null
          creado_por: string | null
          created_at: string | null
          enviado_en: string | null
          enviado_por: string | null
          estado: string
          estado_facturacion: string
          estado_recepcion: string
          id: string
          local_facturacion_id: string | null
          mensaje: string | null
          numero: number
          proveedor_id: string
          reabierto_en: string | null
          reabierto_por: string | null
          solicitud_id: string | null
          ultima_secuencia_devolucion: number
          ultima_secuencia_remito: number
        }
        Insert: {
          actualizado_en?: string | null
          actualizado_por?: string | null
          cerrado_en?: string | null
          cerrado_manual_en?: string | null
          cerrado_manual_por?: string | null
          cierre_motivo?: string | null
          creado_por?: string | null
          created_at?: string | null
          enviado_en?: string | null
          enviado_por?: string | null
          estado?: string
          estado_facturacion?: string
          estado_recepcion?: string
          id?: string
          local_facturacion_id?: string | null
          mensaje?: string | null
          numero?: number
          proveedor_id: string
          reabierto_en?: string | null
          reabierto_por?: string | null
          solicitud_id?: string | null
          ultima_secuencia_devolucion?: number
          ultima_secuencia_remito?: number
        }
        Update: {
          actualizado_en?: string | null
          actualizado_por?: string | null
          cerrado_en?: string | null
          cerrado_manual_en?: string | null
          cerrado_manual_por?: string | null
          cierre_motivo?: string | null
          creado_por?: string | null
          created_at?: string | null
          enviado_en?: string | null
          enviado_por?: string | null
          estado?: string
          estado_facturacion?: string
          estado_recepcion?: string
          id?: string
          local_facturacion_id?: string | null
          mensaje?: string | null
          numero?: number
          proveedor_id?: string
          reabierto_en?: string | null
          reabierto_por?: string | null
          solicitud_id?: string | null
          ultima_secuencia_devolucion?: number
          ultima_secuencia_remito?: number
        }
        Relationships: [
          {
            foreignKeyName: "compras_pedidos_actualizado_por_fkey"
            columns: ["actualizado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_pedidos_cerrado_manual_por_fkey"
            columns: ["cerrado_manual_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_pedidos_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_pedidos_enviado_por_fkey"
            columns: ["enviado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_pedidos_local_facturacion_id_fkey"
            columns: ["local_facturacion_id"]
            isOneToOne: false
            referencedRelation: "locales_facturacion"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_pedidos_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_pedidos_reabierto_por_fkey"
            columns: ["reabierto_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_pedidos_solicitud_id_fkey"
            columns: ["solicitud_id"]
            isOneToOne: false
            referencedRelation: "compras_solicitudes"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_pedidos_eliminados: {
        Row: {
          creado_en: string | null
          creado_por: string | null
          eliminado_en: string | null
          eliminado_por: string | null
          id: string
          lineas: Json
          motivo: string
          numero: number
          pedido_id: string
          proveedor_id: string | null
          proveedor_nombre: string | null
        }
        Insert: {
          creado_en?: string | null
          creado_por?: string | null
          eliminado_en?: string | null
          eliminado_por?: string | null
          id?: string
          lineas?: Json
          motivo: string
          numero: number
          pedido_id: string
          proveedor_id?: string | null
          proveedor_nombre?: string | null
        }
        Update: {
          creado_en?: string | null
          creado_por?: string | null
          eliminado_en?: string | null
          eliminado_por?: string | null
          id?: string
          lineas?: Json
          motivo?: string
          numero?: number
          pedido_id?: string
          proveedor_id?: string | null
          proveedor_nombre?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_pedidos_eliminados_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_pedidos_eliminados_eliminado_por_fkey"
            columns: ["eliminado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_plantilla_base: {
        Row: {
          activo: boolean
          cantidad: number
          descripcion: string
          id: string
          item_id: string | null
          orden: number
          proveedor_id: string
          unidad: string | null
        }
        Insert: {
          activo?: boolean
          cantidad?: number
          descripcion: string
          id?: string
          item_id?: string | null
          orden?: number
          proveedor_id: string
          unidad?: string | null
        }
        Update: {
          activo?: boolean
          cantidad?: number
          descripcion?: string
          id?: string
          item_id?: string | null
          orden?: number
          proveedor_id?: string
          unidad?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_plantilla_base_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_plantilla_base_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "compras_plantilla_base_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_plantilla_base_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_plantillas_mensaje: {
        Row: {
          activo: boolean
          created_at: string
          cuerpo: string
          es_default: boolean
          id: string
          nombre: string
          orden: number
          tipo: string
          updated_at: string
        }
        Insert: {
          activo?: boolean
          created_at?: string
          cuerpo: string
          es_default?: boolean
          id?: string
          nombre: string
          orden?: number
          tipo?: string
          updated_at?: string
        }
        Update: {
          activo?: boolean
          created_at?: string
          cuerpo?: string
          es_default?: boolean
          id?: string
          nombre?: string
          orden?: number
          tipo?: string
          updated_at?: string
        }
        Relationships: []
      }
      compras_remito_items: {
        Row: {
          cantidad: number
          cantidad_base: number | null
          descripcion: string
          id: string
          item_id: string | null
          pedido_item_id: string | null
          precio: number | null
          remito_id: string
        }
        Insert: {
          cantidad?: number
          cantidad_base?: number | null
          descripcion: string
          id?: string
          item_id?: string | null
          pedido_item_id?: string | null
          precio?: number | null
          remito_id: string
        }
        Update: {
          cantidad?: number
          cantidad_base?: number | null
          descripcion?: string
          id?: string
          item_id?: string | null
          pedido_item_id?: string | null
          precio?: number | null
          remito_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "compras_remito_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_remito_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "compras_remito_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_remito_items_pedido_item_id_fkey"
            columns: ["pedido_item_id"]
            isOneToOne: false
            referencedRelation: "compras_pedido_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_remito_items_pedido_item_id_fkey"
            columns: ["pedido_item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_pedido_pendiente"
            referencedColumns: ["pedido_item_id"]
          },
          {
            foreignKeyName: "compras_remito_items_remito_id_fkey"
            columns: ["remito_id"]
            isOneToOne: false
            referencedRelation: "compras_remitos"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_remitos: {
        Row: {
          creado_por: string | null
          created_at: string | null
          factura_id: string | null
          fecha: string
          id: string
          numero: string | null
          origen: string
          pedido_id: string
          secuencia: number
        }
        Insert: {
          creado_por?: string | null
          created_at?: string | null
          factura_id?: string | null
          fecha: string
          id?: string
          numero?: string | null
          origen?: string
          pedido_id: string
          secuencia: number
        }
        Update: {
          creado_por?: string | null
          created_at?: string | null
          factura_id?: string | null
          fecha?: string
          id?: string
          numero?: string | null
          origen?: string
          pedido_id?: string
          secuencia?: number
        }
        Relationships: [
          {
            foreignKeyName: "compras_remitos_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_remitos_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_remitos_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_remitos_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_gastos"
            referencedColumns: ["factura_id"]
          },
          {
            foreignKeyName: "compras_remitos_pedido_id_fkey"
            columns: ["pedido_id"]
            isOneToOne: false
            referencedRelation: "compras_pedidos"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_solicitud_items: {
        Row: {
          cantidad_ajustada: number
          cantidad_sugerida: number
          descripcion: string
          descuento_origen: string | null
          descuento_sugerido: number | null
          id: string
          incluir: boolean
          item_id: string | null
          orden: number
          proveedor_id: string | null
          solicitud_id: string
          stock_actual: number | null
          unidad: string | null
        }
        Insert: {
          cantidad_ajustada?: number
          cantidad_sugerida?: number
          descripcion: string
          descuento_origen?: string | null
          descuento_sugerido?: number | null
          id?: string
          incluir?: boolean
          item_id?: string | null
          orden?: number
          proveedor_id?: string | null
          solicitud_id: string
          stock_actual?: number | null
          unidad?: string | null
        }
        Update: {
          cantidad_ajustada?: number
          cantidad_sugerida?: number
          descripcion?: string
          descuento_origen?: string | null
          descuento_sugerido?: number | null
          id?: string
          incluir?: boolean
          item_id?: string | null
          orden?: number
          proveedor_id?: string | null
          solicitud_id?: string
          stock_actual?: number | null
          unidad?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_solicitud_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_solicitud_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "compras_solicitud_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_solicitud_items_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_solicitud_items_solicitud_id_fkey"
            columns: ["solicitud_id"]
            isOneToOne: false
            referencedRelation: "compras_solicitudes"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_solicitudes: {
        Row: {
          conteo_id: string | null
          convertida_en: string | null
          convertida_por: string | null
          creado_por: string | null
          created_at: string
          estado: string
          id: string
          tipo: string
        }
        Insert: {
          conteo_id?: string | null
          convertida_en?: string | null
          convertida_por?: string | null
          creado_por?: string | null
          created_at?: string
          estado?: string
          id?: string
          tipo: string
        }
        Update: {
          conteo_id?: string | null
          convertida_en?: string | null
          convertida_por?: string | null
          creado_por?: string | null
          created_at?: string
          estado?: string
          id?: string
          tipo?: string
        }
        Relationships: [
          {
            foreignKeyName: "compras_solicitudes_conteo_id_fkey"
            columns: ["conteo_id"]
            isOneToOne: false
            referencedRelation: "fabrica_conteos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_solicitudes_conteo_id_fkey"
            columns: ["conteo_id"]
            isOneToOne: false
            referencedRelation: "v_compras_conteos_historial"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_solicitudes_conteo_id_fkey"
            columns: ["conteo_id"]
            isOneToOne: false
            referencedRelation: "v_fabrica_conteo_diferencias"
            referencedColumns: ["superado_por_conteo_id"]
          },
          {
            foreignKeyName: "compras_solicitudes_convertida_por_fkey"
            columns: ["convertida_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_solicitudes_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_stock_actual: {
        Row: {
          actualizado_en: string
          actualizado_por: string | null
          cantidad: number
          item_id: string
        }
        Insert: {
          actualizado_en?: string
          actualizado_por?: string | null
          cantidad?: number
          item_id: string
        }
        Update: {
          actualizado_en?: string
          actualizado_por?: string | null
          cantidad?: number
          item_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "compras_stock_actual_actualizado_por_fkey"
            columns: ["actualizado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_actual_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: true
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_actual_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: true
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "compras_stock_actual_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: true
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
        ]
      }
      compras_stock_movimientos: {
        Row: {
          anula_movimiento_id: string | null
          cantidad_antes: number | null
          cantidad_despues: number | null
          conteo_id: string | null
          creado_por: string | null
          created_at: string
          delta: number
          devolucion_id: string | null
          discrepancia_id: string | null
          factura_id: string | null
          id: string
          item_id: string
          motivo: string | null
          remito_id: string | null
          tipo: string
        }
        Insert: {
          anula_movimiento_id?: string | null
          cantidad_antes?: number | null
          cantidad_despues?: number | null
          conteo_id?: string | null
          creado_por?: string | null
          created_at?: string
          delta: number
          devolucion_id?: string | null
          discrepancia_id?: string | null
          factura_id?: string | null
          id?: string
          item_id: string
          motivo?: string | null
          remito_id?: string | null
          tipo: string
        }
        Update: {
          anula_movimiento_id?: string | null
          cantidad_antes?: number | null
          cantidad_despues?: number | null
          conteo_id?: string | null
          creado_por?: string | null
          created_at?: string
          delta?: number
          devolucion_id?: string | null
          discrepancia_id?: string | null
          factura_id?: string | null
          id?: string
          item_id?: string
          motivo?: string | null
          remito_id?: string | null
          tipo?: string
        }
        Relationships: [
          {
            foreignKeyName: "compras_stock_movimientos_anula_movimiento_id_fkey"
            columns: ["anula_movimiento_id"]
            isOneToOne: false
            referencedRelation: "compras_stock_movimientos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_anula_movimiento_id_fkey"
            columns: ["anula_movimiento_id"]
            isOneToOne: false
            referencedRelation: "v_compras_stock_movimientos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_conteo_id_fkey"
            columns: ["conteo_id"]
            isOneToOne: false
            referencedRelation: "fabrica_conteos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_conteo_id_fkey"
            columns: ["conteo_id"]
            isOneToOne: false
            referencedRelation: "v_compras_conteos_historial"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_conteo_id_fkey"
            columns: ["conteo_id"]
            isOneToOne: false
            referencedRelation: "v_fabrica_conteo_diferencias"
            referencedColumns: ["superado_por_conteo_id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_devolucion_id_fkey"
            columns: ["devolucion_id"]
            isOneToOne: false
            referencedRelation: "compras_devoluciones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_devolucion_id_fkey"
            columns: ["devolucion_id"]
            isOneToOne: false
            referencedRelation: "v_compras_devoluciones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_devolucion_id_fkey"
            columns: ["devolucion_id"]
            isOneToOne: false
            referencedRelation: "v_compras_facturas"
            referencedColumns: ["devolucion_id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_discrepancia_id_fkey"
            columns: ["discrepancia_id"]
            isOneToOne: false
            referencedRelation: "compras_factura_discrepancias"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_discrepancia_id_fkey"
            columns: ["discrepancia_id"]
            isOneToOne: false
            referencedRelation: "v_compras_factura_diferencias"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_gastos"
            referencedColumns: ["factura_id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_remito_id_fkey"
            columns: ["remito_id"]
            isOneToOne: false
            referencedRelation: "compras_remitos"
            referencedColumns: ["id"]
          },
        ]
      }
      conciliaciones: {
        Row: {
          confirmado: boolean | null
          confirmado_at: string | null
          confirmado_por: string | null
          created_at: string | null
          diferencia: number | null
          fecha: string
          id: string
          local_id: string | null
          monto_remito: number | null
          monto_vendido: number | null
          pedido: number | null
          producto_nombre: string
          tiene_alerta: boolean | null
          vendido: number | null
        }
        Insert: {
          confirmado?: boolean | null
          confirmado_at?: string | null
          confirmado_por?: string | null
          created_at?: string | null
          diferencia?: number | null
          fecha: string
          id?: string
          local_id?: string | null
          monto_remito?: number | null
          monto_vendido?: number | null
          pedido?: number | null
          producto_nombre: string
          tiene_alerta?: boolean | null
          vendido?: number | null
        }
        Update: {
          confirmado?: boolean | null
          confirmado_at?: string | null
          confirmado_por?: string | null
          created_at?: string | null
          diferencia?: number | null
          fecha?: string
          id?: string
          local_id?: string | null
          monto_remito?: number | null
          monto_vendido?: number | null
          pedido?: number | null
          producto_nombre?: string
          tiene_alerta?: boolean | null
          vendido?: number | null
        }
        Relationships: [
          {
            foreignKeyName: "conciliaciones_local_id_fkey"
            columns: ["local_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      config: {
        Row: {
          key: string
          updated_at: string | null
          value: string
        }
        Insert: {
          key: string
          updated_at?: string | null
          value: string
        }
        Update: {
          key?: string
          updated_at?: string | null
          value?: string
        }
        Relationships: []
      }
      cuentas_medios_fudo: {
        Row: {
          created_at: string
          cuenta_id: string | null
          dias_acreditacion: number
          id: string
          local: string
          medio: string
          no_suma: boolean
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          cuenta_id?: string | null
          dias_acreditacion?: number
          id?: string
          local: string
          medio: string
          no_suma?: boolean
          updated_at?: string
        }
        Update: {
          created_at?: string
          cuenta_id?: string | null
          dias_acreditacion?: number
          id?: string
          local?: string
          medio?: string
          no_suma?: boolean
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "cuentas_medios_fudo_cuenta_id_fkey"
            columns: ["cuenta_id"]
            isOneToOne: false
            referencedRelation: "cajas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cuentas_medios_fudo_local_fkey"
            columns: ["local"]
            isOneToOne: false
            referencedRelation: "locales_config"
            referencedColumns: ["sucursal"]
          },
        ]
      }
      fabrica_conteo_definicion_items: {
        Row: {
          activo: boolean
          cantidad_fija: number
          created_at: string
          definicion_id: string
          id: string
          item_id: string
          meta: number
          modo_calculo: string
          orden: number
        }
        Insert: {
          activo?: boolean
          cantidad_fija?: number
          created_at?: string
          definicion_id: string
          id?: string
          item_id: string
          meta?: number
          modo_calculo: string
          orden?: number
        }
        Update: {
          activo?: boolean
          cantidad_fija?: number
          created_at?: string
          definicion_id?: string
          id?: string
          item_id?: string
          meta?: number
          modo_calculo?: string
          orden?: number
        }
        Relationships: [
          {
            foreignKeyName: "fabrica_conteo_definicion_items_definicion_id_fkey"
            columns: ["definicion_id"]
            isOneToOne: false
            referencedRelation: "fabrica_conteo_definiciones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_conteo_definicion_items_definicion_id_fkey"
            columns: ["definicion_id"]
            isOneToOne: false
            referencedRelation: "v_compras_conteos_historial"
            referencedColumns: ["definicion_id"]
          },
          {
            foreignKeyName: "fabrica_conteo_definicion_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_conteo_definicion_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "fabrica_conteo_definicion_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
        ]
      }
      fabrica_conteo_definiciones: {
        Row: {
          activo: boolean
          created_at: string
          dia_semana: number
          dias_ventana: number
          icono: string | null
          id: string
          modulo: string
          nombre: string
          orden: number
          periodicidad: string
          pide_masas: boolean
          turno_desde: string
          turno_hasta: string
        }
        Insert: {
          activo?: boolean
          created_at?: string
          dia_semana: number
          dias_ventana?: number
          icono?: string | null
          id?: string
          modulo?: string
          nombre: string
          orden?: number
          periodicidad?: string
          pide_masas?: boolean
          turno_desde?: string
          turno_hasta?: string
        }
        Update: {
          activo?: boolean
          created_at?: string
          dia_semana?: number
          dias_ventana?: number
          icono?: string | null
          id?: string
          modulo?: string
          nombre?: string
          orden?: number
          periodicidad?: string
          pide_masas?: boolean
          turno_desde?: string
          turno_hasta?: string
        }
        Relationships: []
      }
      fabrica_conteo_items: {
        Row: {
          cantidad: number
          cantidad_fija: number | null
          cantidad_por_masa: number | null
          cantidad_por_unidad: number | null
          contado_en: string | null
          conteo_id: string
          descuento_base_sugerido: number | null
          diferencia: number | null
          diferencia_estado: string | null
          diferencia_mov_id: string | null
          diferencia_nota: string | null
          diferencia_resuelta_en: string | null
          diferencia_resuelta_por: string | null
          exceso: number | null
          id: string
          item_id: string
          meta: number | null
          modo_calculo: string | null
          necesidad: number | null
          redondeo: string | null
          sobrestock: boolean
          stock_teorico: number | null
          sugerido: number | null
          unidad_compra: string | null
        }
        Insert: {
          cantidad?: number
          cantidad_fija?: number | null
          cantidad_por_masa?: number | null
          cantidad_por_unidad?: number | null
          contado_en?: string | null
          conteo_id: string
          descuento_base_sugerido?: number | null
          diferencia?: number | null
          diferencia_estado?: string | null
          diferencia_mov_id?: string | null
          diferencia_nota?: string | null
          diferencia_resuelta_en?: string | null
          diferencia_resuelta_por?: string | null
          exceso?: number | null
          id?: string
          item_id: string
          meta?: number | null
          modo_calculo?: string | null
          necesidad?: number | null
          redondeo?: string | null
          sobrestock?: boolean
          stock_teorico?: number | null
          sugerido?: number | null
          unidad_compra?: string | null
        }
        Update: {
          cantidad?: number
          cantidad_fija?: number | null
          cantidad_por_masa?: number | null
          cantidad_por_unidad?: number | null
          contado_en?: string | null
          conteo_id?: string
          descuento_base_sugerido?: number | null
          diferencia?: number | null
          diferencia_estado?: string | null
          diferencia_mov_id?: string | null
          diferencia_nota?: string | null
          diferencia_resuelta_en?: string | null
          diferencia_resuelta_por?: string | null
          exceso?: number | null
          id?: string
          item_id?: string
          meta?: number | null
          modo_calculo?: string | null
          necesidad?: number | null
          redondeo?: string | null
          sobrestock?: boolean
          stock_teorico?: number | null
          sugerido?: number | null
          unidad_compra?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "fabrica_conteo_items_conteo_id_fkey"
            columns: ["conteo_id"]
            isOneToOne: false
            referencedRelation: "fabrica_conteos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_conteo_items_conteo_id_fkey"
            columns: ["conteo_id"]
            isOneToOne: false
            referencedRelation: "v_compras_conteos_historial"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_conteo_items_conteo_id_fkey"
            columns: ["conteo_id"]
            isOneToOne: false
            referencedRelation: "v_fabrica_conteo_diferencias"
            referencedColumns: ["superado_por_conteo_id"]
          },
          {
            foreignKeyName: "fabrica_conteo_items_diferencia_mov_id_fkey"
            columns: ["diferencia_mov_id"]
            isOneToOne: false
            referencedRelation: "compras_stock_movimientos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_conteo_items_diferencia_mov_id_fkey"
            columns: ["diferencia_mov_id"]
            isOneToOne: false
            referencedRelation: "v_compras_stock_movimientos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_conteo_items_diferencia_resuelta_por_fkey"
            columns: ["diferencia_resuelta_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_conteo_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_conteo_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "fabrica_conteo_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
        ]
      }
      fabrica_conteos: {
        Row: {
          cerrado_en: string | null
          cerrado_por: string | null
          creado_por: string | null
          created_at: string
          definicion_id: string
          descartado_en: string | null
          descartado_por: string | null
          estado: string
          fecha: string
          fuera_de_dia: boolean
          id: string
          masas_proyectadas: number
          motivo_descarte: string | null
          motivo_fuera_de_dia: string | null
          notas: string | null
          semana_desde: string
          semana_hasta: string
        }
        Insert: {
          cerrado_en?: string | null
          cerrado_por?: string | null
          creado_por?: string | null
          created_at?: string
          definicion_id: string
          descartado_en?: string | null
          descartado_por?: string | null
          estado?: string
          fecha: string
          fuera_de_dia?: boolean
          id?: string
          masas_proyectadas?: number
          motivo_descarte?: string | null
          motivo_fuera_de_dia?: string | null
          notas?: string | null
          semana_desde: string
          semana_hasta: string
        }
        Update: {
          cerrado_en?: string | null
          cerrado_por?: string | null
          creado_por?: string | null
          created_at?: string
          definicion_id?: string
          descartado_en?: string | null
          descartado_por?: string | null
          estado?: string
          fecha?: string
          fuera_de_dia?: boolean
          id?: string
          masas_proyectadas?: number
          motivo_descarte?: string | null
          motivo_fuera_de_dia?: string | null
          notas?: string | null
          semana_desde?: string
          semana_hasta?: string
        }
        Relationships: [
          {
            foreignKeyName: "fabrica_conteos_cerrado_por_fkey"
            columns: ["cerrado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_conteos_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_conteos_definicion_id_fkey"
            columns: ["definicion_id"]
            isOneToOne: false
            referencedRelation: "fabrica_conteo_definiciones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_conteos_definicion_id_fkey"
            columns: ["definicion_id"]
            isOneToOne: false
            referencedRelation: "v_compras_conteos_historial"
            referencedColumns: ["definicion_id"]
          },
          {
            foreignKeyName: "fabrica_conteos_descartado_por_fkey"
            columns: ["descartado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      fabrica_devolucion_motivos: {
        Row: {
          activo: boolean
          destino_default: string
          id: string
          nombre: string
          orden: number
          requiere_cantidad: boolean
          requiere_detalle: boolean
        }
        Insert: {
          activo?: boolean
          destino_default?: string
          id?: string
          nombre: string
          orden?: number
          requiere_cantidad?: boolean
          requiere_detalle?: boolean
        }
        Update: {
          activo?: boolean
          destino_default?: string
          id?: string
          nombre?: string
          orden?: number
          requiere_cantidad?: boolean
          requiere_detalle?: boolean
        }
        Relationships: []
      }
      fabrica_devolucion_procedencias: {
        Row: {
          activo: boolean
          id: string
          nombre: string
          orden: number
        }
        Insert: {
          activo?: boolean
          id?: string
          nombre: string
          orden?: number
        }
        Update: {
          activo?: boolean
          id?: string
          nombre?: string
          orden?: number
        }
        Relationships: []
      }
      fabrica_devoluciones: {
        Row: {
          cantidad_kg: number | null
          cargado_por: string
          created_at: string
          destino: string
          fecha: string
          id: string
          motivo_id: string
          notas: string | null
          presentacion_id: string | null
          procedencia_id: string | null
          sabor_id: string | null
          tamanio_id: string | null
          updated_at: string
        }
        Insert: {
          cantidad_kg?: number | null
          cargado_por: string
          created_at?: string
          destino: string
          fecha?: string
          id?: string
          motivo_id: string
          notas?: string | null
          presentacion_id?: string | null
          procedencia_id?: string | null
          sabor_id?: string | null
          tamanio_id?: string | null
          updated_at?: string
        }
        Update: {
          cantidad_kg?: number | null
          cargado_por?: string
          created_at?: string
          destino?: string
          fecha?: string
          id?: string
          motivo_id?: string
          notas?: string | null
          presentacion_id?: string | null
          procedencia_id?: string | null
          sabor_id?: string | null
          tamanio_id?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "fabrica_devoluciones_cargado_por_fkey"
            columns: ["cargado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_devoluciones_motivo_id_fkey"
            columns: ["motivo_id"]
            isOneToOne: false
            referencedRelation: "fabrica_devolucion_motivos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_devoluciones_presentacion_id_fkey"
            columns: ["presentacion_id"]
            isOneToOne: false
            referencedRelation: "fabrica_presentaciones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_devoluciones_procedencia_id_fkey"
            columns: ["procedencia_id"]
            isOneToOne: false
            referencedRelation: "fabrica_devolucion_procedencias"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_devoluciones_sabor_id_fkey"
            columns: ["sabor_id"]
            isOneToOne: false
            referencedRelation: "fabrica_sabores"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_devoluciones_tamanio_id_fkey"
            columns: ["tamanio_id"]
            isOneToOne: false
            referencedRelation: "fabrica_tamanios"
            referencedColumns: ["id"]
          },
        ]
      }
      fabrica_embolsados: {
        Row: {
          cantidad_kg: number
          cargado_por: string | null
          fecha: string
          id: string
          operario_fabrica_id: string | null
          presentacion_id: string
          sabor_id: string
          tamanio_id: string
          updated_at: string | null
        }
        Insert: {
          cantidad_kg?: number
          cargado_por?: string | null
          fecha: string
          id?: string
          operario_fabrica_id?: string | null
          presentacion_id: string
          sabor_id: string
          tamanio_id: string
          updated_at?: string | null
        }
        Update: {
          cantidad_kg?: number
          cargado_por?: string | null
          fecha?: string
          id?: string
          operario_fabrica_id?: string | null
          presentacion_id?: string
          sabor_id?: string
          tamanio_id?: string
          updated_at?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "fabrica_embolsados_cargado_por_fkey"
            columns: ["cargado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_embolsados_operario_fabrica_id_fkey"
            columns: ["operario_fabrica_id"]
            isOneToOne: false
            referencedRelation: "fabrica_operarios"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_embolsados_presentacion_id_fkey"
            columns: ["presentacion_id"]
            isOneToOne: false
            referencedRelation: "fabrica_presentaciones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_embolsados_sabor_id_fkey"
            columns: ["sabor_id"]
            isOneToOne: false
            referencedRelation: "fabrica_sabores"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_embolsados_tamanio_id_fkey"
            columns: ["tamanio_id"]
            isOneToOne: false
            referencedRelation: "fabrica_tamanios"
            referencedColumns: ["id"]
          },
        ]
      }
      fabrica_operarios: {
        Row: {
          activo: boolean
          created_at: string
          id: string
          nombre: string
          orden: number
        }
        Insert: {
          activo?: boolean
          created_at?: string
          id?: string
          nombre: string
          orden?: number
        }
        Update: {
          activo?: boolean
          created_at?: string
          id?: string
          nombre?: string
          orden?: number
        }
        Relationships: []
      }
      fabrica_presentaciones: {
        Row: {
          activo: boolean
          id: string
          nombre: string
          orden: number
          peso_kg: number
        }
        Insert: {
          activo?: boolean
          id?: string
          nombre: string
          orden?: number
          peso_kg: number
        }
        Update: {
          activo?: boolean
          id?: string
          nombre?: string
          orden?: number
          peso_kg?: number
        }
        Relationships: []
      }
      fabrica_producciones: {
        Row: {
          cargado_por: string
          created_at: string
          destino: string
          fecha: string
          fecula_kg: number
          id: string
          masa_kg: number
          operario_fabrica_id: string | null
          operario_id: string
          sabor_id: string
          tamanio_id: string | null
          turno: string
          updated_at: string
        }
        Insert: {
          cargado_por: string
          created_at?: string
          destino: string
          fecha?: string
          fecula_kg?: number
          id?: string
          masa_kg?: number
          operario_fabrica_id?: string | null
          operario_id: string
          sabor_id: string
          tamanio_id?: string | null
          turno: string
          updated_at?: string
        }
        Update: {
          cargado_por?: string
          created_at?: string
          destino?: string
          fecha?: string
          fecula_kg?: number
          id?: string
          masa_kg?: number
          operario_fabrica_id?: string | null
          operario_id?: string
          sabor_id?: string
          tamanio_id?: string | null
          turno?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "fabrica_producciones_cargado_por_fkey"
            columns: ["cargado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_producciones_operario_fabrica_id_fkey"
            columns: ["operario_fabrica_id"]
            isOneToOne: false
            referencedRelation: "fabrica_operarios"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_producciones_operario_id_fkey"
            columns: ["operario_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_producciones_sabor_id_fkey"
            columns: ["sabor_id"]
            isOneToOne: false
            referencedRelation: "fabrica_sabores"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_producciones_tamanio_id_fkey"
            columns: ["tamanio_id"]
            isOneToOne: false
            referencedRelation: "fabrica_tamanios"
            referencedColumns: ["id"]
          },
        ]
      }
      fabrica_sabores: {
        Row: {
          activo: boolean
          id: string
          nombre: string
          orden: number
        }
        Insert: {
          activo?: boolean
          id?: string
          nombre: string
          orden?: number
        }
        Update: {
          activo?: boolean
          id?: string
          nombre?: string
          orden?: number
        }
        Relationships: []
      }
      fabrica_stock_terminado: {
        Row: {
          actualizado_en: string
          cantidad_kg: number
          producto_id: string
        }
        Insert: {
          actualizado_en?: string
          cantidad_kg?: number
          producto_id: string
        }
        Update: {
          actualizado_en?: string
          cantidad_kg?: number
          producto_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "fabrica_stock_terminado_producto_id_fkey"
            columns: ["producto_id"]
            isOneToOne: true
            referencedRelation: "productos"
            referencedColumns: ["id"]
          },
        ]
      }
      fabrica_stock_terminado_mov: {
        Row: {
          creado_por: string | null
          created_at: string
          delta_kg: number
          embolsado_id: string | null
          id: string
          pedido_id: string | null
          producto_id: string
          tipo: string
        }
        Insert: {
          creado_por?: string | null
          created_at?: string
          delta_kg: number
          embolsado_id?: string | null
          id?: string
          pedido_id?: string | null
          producto_id: string
          tipo: string
        }
        Update: {
          creado_por?: string | null
          created_at?: string
          delta_kg?: number
          embolsado_id?: string | null
          id?: string
          pedido_id?: string | null
          producto_id?: string
          tipo?: string
        }
        Relationships: [
          {
            foreignKeyName: "fabrica_stock_terminado_mov_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_stock_terminado_mov_embolsado_id_fkey"
            columns: ["embolsado_id"]
            isOneToOne: false
            referencedRelation: "fabrica_embolsados"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_stock_terminado_mov_pedido_id_fkey"
            columns: ["pedido_id"]
            isOneToOne: false
            referencedRelation: "pedidos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_stock_terminado_mov_producto_id_fkey"
            columns: ["producto_id"]
            isOneToOne: false
            referencedRelation: "productos"
            referencedColumns: ["id"]
          },
        ]
      }
      fabrica_tamanios: {
        Row: {
          activo: boolean
          id: string
          nombre: string
          orden: number
        }
        Insert: {
          activo?: boolean
          id?: string
          nombre: string
          orden?: number
        }
        Update: {
          activo?: boolean
          id?: string
          nombre?: string
          orden?: number
        }
        Relationships: []
      }
      facturas_venta: {
        Row: {
          anulada: boolean
          anulada_en: string | null
          aviso: string | null
          cae: string | null
          cliente_id: string
          contado: boolean
          created_at: string
          es_nc: boolean | null
          fecha: string
          fecha_hora: string | null
          id: string
          impuestos: number | null
          nc_de: string | null
          nc_ref_numero: number | null
          nc_ref_tipo: string | null
          neto: number | null
          numero: number | null
          origen: string
          posberry_actualizado: string | null
          posberry_id: string | null
          punto_venta: number | null
          saldo_posberry: number | null
          tipo: string
          total: number
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          anulada?: boolean
          anulada_en?: string | null
          aviso?: string | null
          cae?: string | null
          cliente_id: string
          contado?: boolean
          created_at?: string
          es_nc?: never
          fecha: string
          fecha_hora?: string | null
          id?: string
          impuestos?: number | null
          nc_de?: string | null
          nc_ref_numero?: number | null
          nc_ref_tipo?: string | null
          neto?: number | null
          numero?: number | null
          origen?: string
          posberry_actualizado?: string | null
          posberry_id?: string | null
          punto_venta?: number | null
          saldo_posberry?: number | null
          tipo: string
          total: number
          updated_at?: string
        }
        Update: {
          anulada?: boolean
          anulada_en?: string | null
          aviso?: string | null
          cae?: string | null
          cliente_id?: string
          contado?: boolean
          created_at?: string
          es_nc?: never
          fecha?: string
          fecha_hora?: string | null
          id?: string
          impuestos?: number | null
          nc_de?: string | null
          nc_ref_numero?: number | null
          nc_ref_tipo?: string | null
          neto?: number | null
          numero?: number | null
          origen?: string
          posberry_actualizado?: string | null
          posberry_id?: string | null
          punto_venta?: number | null
          saldo_posberry?: number | null
          tipo?: string
          total?: number
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "facturas_venta_cliente_id_fkey"
            columns: ["cliente_id"]
            isOneToOne: false
            referencedRelation: "clientes"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "facturas_venta_cliente_id_fkey"
            columns: ["cliente_id"]
            isOneToOne: false
            referencedRelation: "v_clientes_cc"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "facturas_venta_nc_de_fkey"
            columns: ["nc_de"]
            isOneToOne: false
            referencedRelation: "facturas_venta"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "facturas_venta_nc_de_fkey"
            columns: ["nc_de"]
            isOneToOne: false
            referencedRelation: "v_facturas_venta"
            referencedColumns: ["id"]
          },
        ]
      }
      formas_pago: {
        Row: {
          activo: boolean | null
          created_at: string | null
          id: string
          nombre: string
          tipo: string
        }
        ComputedFields: never
        Insert: {
          activo?: boolean | null
          created_at?: string | null
          id?: string
          nombre: string
          tipo: string
        }
        Update: {
          activo?: boolean | null
          created_at?: string | null
          id?: string
          nombre?: string
          tipo?: string
        }
        Relationships: []
      }
      fudo_catalogo: {
        Row: {
          categoria_fudo: string | null
          decidido_en: string | null
          decidido_por: string | null
          en_fudo: boolean
          estado: string
          fudo_id: string
          item_id: string | null
          local: string
          nombre: string
          nombre_anterior: string | null
          primera_vez: string
          ultima_vez: string
        }
        ComputedFields: never
        Insert: {
          categoria_fudo?: string | null
          decidido_en?: string | null
          decidido_por?: string | null
          en_fudo?: boolean
          estado?: string
          fudo_id: string
          item_id?: string | null
          local: string
          nombre: string
          nombre_anterior?: string | null
          primera_vez?: string
          ultima_vez?: string
        }
        Update: {
          categoria_fudo?: string | null
          decidido_en?: string | null
          decidido_por?: string | null
          en_fudo?: boolean
          estado?: string
          fudo_id?: string
          item_id?: string | null
          local?: string
          nombre?: string
          nombre_anterior?: string | null
          primera_vez?: string
          ultima_vez?: string
        }
        Relationships: [
          {
            foreignKeyName: "fudo_catalogo_decidido_por_fkey"
            columns: ["decidido_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fudo_catalogo_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "nomenclador_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fudo_catalogo_local_fkey"
            columns: ["local"]
            isOneToOne: false
            referencedRelation: "locales_config"
            referencedColumns: ["sucursal"]
          },
        ]
      }
      fudo_catalogo_locales: {
        Row: {
          local: string
          pendiente: boolean
          productos: number | null
          ultima_ok: string | null
          ultimo_error: string | null
          ultimo_intento: string | null
        }
        ComputedFields: never
        Insert: {
          local: string
          pendiente?: boolean
          productos?: number | null
          ultima_ok?: string | null
          ultimo_error?: string | null
          ultimo_intento?: string | null
        }
        Update: {
          local?: string
          pendiente?: boolean
          productos?: number | null
          ultima_ok?: string | null
          ultimo_error?: string | null
          ultimo_intento?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "fudo_catalogo_locales_local_fkey"
            columns: ["local"]
            isOneToOne: true
            referencedRelation: "locales_config"
            referencedColumns: ["sucursal"]
          },
        ]
      }
      fudo_categorias_gasto: {
        Row: {
          fudo_id: string
          nombre: string | null
          raw: Json | null
          synced_at: string
        }
        Insert: {
          fudo_id: string
          nombre?: string | null
          raw?: Json | null
          synced_at?: string
        }
        Update: {
          fudo_id?: string
          nombre?: string | null
          raw?: Json | null
          synced_at?: string
        }
        Relationships: []
      }
      fudo_categorias_ingrediente: {
        Row: {
          fudo_id: string
          nombre: string | null
          raw: Json | null
          synced_at: string
        }
        Insert: {
          fudo_id: string
          nombre?: string | null
          raw?: Json | null
          synced_at?: string
        }
        Update: {
          fudo_id?: string
          nombre?: string | null
          raw?: Json | null
          synced_at?: string
        }
        Relationships: []
      }
      fudo_categorias_producto: {
        Row: {
          fudo_id: string
          nombre: string | null
          raw: Json | null
          synced_at: string
        }
        Insert: {
          fudo_id: string
          nombre?: string | null
          raw?: Json | null
          synced_at?: string
        }
        Update: {
          fudo_id?: string
          nombre?: string | null
          raw?: Json | null
          synced_at?: string
        }
        Relationships: []
      }
      fudo_clientes: {
        Row: {
          activo: boolean | null
          creado_en: string | null
          email: string | null
          fudo_id: string
          nombre: string | null
          raw: Json | null
          synced_at: string
          telefono: string | null
        }
        Insert: {
          activo?: boolean | null
          creado_en?: string | null
          email?: string | null
          fudo_id: string
          nombre?: string | null
          raw?: Json | null
          synced_at?: string
          telefono?: string | null
        }
        Update: {
          activo?: boolean | null
          creado_en?: string | null
          email?: string | null
          fudo_id?: string
          nombre?: string | null
          raw?: Json | null
          synced_at?: string
          telefono?: string | null
        }
        Relationships: []
      }
      fudo_cobros_dia: {
        Row: {
          actualizado_en: string
          caja_fudo: string
          fecha: string
          id: string
          importe: number
          local: string
          medio: string
        }
        ComputedFields: never
        Insert: {
          actualizado_en?: string
          caja_fudo?: string
          fecha: string
          id?: string
          importe: number
          local: string
          medio: string
        }
        Update: {
          actualizado_en?: string
          caja_fudo?: string
          fecha?: string
          id?: string
          importe?: number
          local?: string
          medio?: string
        }
        Relationships: [
          {
            foreignKeyName: "fudo_cobros_dia_local_fkey"
            columns: ["local"]
            isOneToOne: false
            referencedRelation: "locales_config"
            referencedColumns: ["sucursal"]
          },
        ]
      }
      fudo_comprobantes: {
        Row: {
          cae: string | null
          fecha: string
          fudo_id: string
          id: string
          importado_en: string
          iva: number
          local: string
          neto: number
          numero: string | null
          punto_venta: number | null
          tipo: string
          total: number
        }
        Insert: {
          cae?: string | null
          fecha: string
          fudo_id: string
          id?: string
          importado_en?: string
          iva?: number
          local: string
          neto?: number
          numero?: string | null
          punto_venta?: number | null
          tipo: string
          total?: number
        }
        Update: {
          cae?: string | null
          fecha?: string
          fudo_id?: string
          id?: string
          importado_en?: string
          iva?: number
          local?: string
          neto?: number
          numero?: string | null
          punto_venta?: number | null
          tipo?: string
          total?: number
        }
        Relationships: []
      }
      fudo_cobros_sync: {
        Row: {
          aviso_visto_en: string | null
          aviso_visto_por: string | null
          meses_cerrados: string[] | null
          creado_en: string
          desde: string | null
          error: string | null
          filas: number | null
          hasta: string | null
          id: string
          local: string
          ok: boolean
          origen: string
          total: number | null
        }
        ComputedFields: never
        Insert: {
          aviso_visto_en?: string | null
          aviso_visto_por?: string | null
          meses_cerrados?: string[] | null
          creado_en?: string
          desde?: string | null
          error?: string | null
          filas?: number | null
          hasta?: string | null
          id?: string
          local: string
          ok: boolean
          origen: string
          total?: number | null
        }
        Update: {
          aviso_visto_en?: string | null
          aviso_visto_por?: string | null
          meses_cerrados?: string[] | null
          creado_en?: string
          desde?: string | null
          error?: string | null
          filas?: number | null
          hasta?: string | null
          id?: string
          local?: string
          ok?: boolean
          origen?: string
          total?: number | null
        }
        Relationships: [
          {
            foreignKeyName: "fudo_cobros_sync_local_fkey"
            columns: ["local"]
            isOneToOne: false
            referencedRelation: "locales_config"
            referencedColumns: ["sucursal"]
          },
        ]
      }
      fudo_conexiones: {
        Row: {
          actualizado_por: string | null
          api_key: string
          local: string
          probada_en: string | null
          probada_error: string | null
          probada_ok: boolean | null
          secret_id: string
          updated_at: string
        }
        Insert: {
          actualizado_por?: string | null
          api_key: string
          local: string
          probada_en?: string | null
          probada_error?: string | null
          probada_ok?: boolean | null
          secret_id: string
          updated_at?: string
        }
        Update: {
          actualizado_por?: string | null
          api_key?: string
          local?: string
          probada_en?: string | null
          probada_error?: string | null
          probada_ok?: boolean | null
          secret_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "fudo_conexiones_actualizado_por_fkey"
            columns: ["actualizado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fudo_conexiones_local_fkey"
            columns: ["local"]
            isOneToOne: true
            referencedRelation: "locales_config"
            referencedColumns: ["sucursal"]
          },
        ]
      }
      fudo_gastos: {
        Row: {
          cancelado: boolean | null
          categoria_id: string | null
          descripcion: string | null
          estado: string | null
          fecha: string | null
          fudo_id: string
          monto: number | null
          proveedor_id: string | null
          raw: Json | null
          synced_at: string
        }
        Insert: {
          cancelado?: boolean | null
          categoria_id?: string | null
          descripcion?: string | null
          estado?: string | null
          fecha?: string | null
          fudo_id: string
          monto?: number | null
          proveedor_id?: string | null
          raw?: Json | null
          synced_at?: string
        }
        Update: {
          cancelado?: boolean | null
          categoria_id?: string | null
          descripcion?: string | null
          estado?: string | null
          fecha?: string | null
          fudo_id?: string
          monto?: number | null
          proveedor_id?: string | null
          raw?: Json | null
          synced_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "fudo_gastos_categoria_id_fkey"
            columns: ["categoria_id"]
            isOneToOne: false
            referencedRelation: "fudo_categorias_gasto"
            referencedColumns: ["fudo_id"]
          },
          {
            foreignKeyName: "fudo_gastos_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "fudo_proveedores"
            referencedColumns: ["fudo_id"]
          },
        ]
      }
      fudo_ingredientes: {
        Row: {
          categoria_id: string | null
          costo: number | null
          fudo_id: string
          nombre: string | null
          raw: Json | null
          stock: number | null
          stock_control: boolean | null
          synced_at: string
        }
        Insert: {
          categoria_id?: string | null
          costo?: number | null
          fudo_id: string
          nombre?: string | null
          raw?: Json | null
          stock?: number | null
          stock_control?: boolean | null
          synced_at?: string
        }
        Update: {
          categoria_id?: string | null
          costo?: number | null
          fudo_id?: string
          nombre?: string | null
          raw?: Json | null
          stock?: number | null
          stock_control?: boolean | null
          synced_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "fudo_ingredientes_categoria_id_fkey"
            columns: ["categoria_id"]
            isOneToOne: false
            referencedRelation: "fudo_categorias_ingrediente"
            referencedColumns: ["fudo_id"]
          },
        ]
      }
      fudo_metodos_pago: {
        Row: {
          activo: boolean | null
          codigo: string | null
          fudo_id: string
          nombre: string | null
          posicion: number | null
          raw: Json | null
          synced_at: string
        }
        Insert: {
          activo?: boolean | null
          codigo?: string | null
          fudo_id: string
          nombre?: string | null
          posicion?: number | null
          raw?: Json | null
          synced_at?: string
        }
        Update: {
          activo?: boolean | null
          codigo?: string | null
          fudo_id?: string
          nombre?: string | null
          posicion?: number | null
          raw?: Json | null
          synced_at?: string
        }
        Relationships: []
      }
      fudo_pagos: {
        Row: {
          caja: string | null
          cancelado: boolean | null
          creado_en: string | null
          forma_pago: string | null
          fudo_id: string
          gasto_id: string | null
          metodo_pago_id: string | null
          monto: number | null
          raw: Json | null
          synced_at: string
          venta_id: string | null
        }
        Insert: {
          caja?: string | null
          cancelado?: boolean | null
          creado_en?: string | null
          forma_pago?: string | null
          fudo_id: string
          gasto_id?: string | null
          metodo_pago_id?: string | null
          monto?: number | null
          raw?: Json | null
          synced_at?: string
          venta_id?: string | null
        }
        Update: {
          caja?: string | null
          cancelado?: boolean | null
          creado_en?: string | null
          forma_pago?: string | null
          fudo_id?: string
          gasto_id?: string | null
          metodo_pago_id?: string | null
          monto?: number | null
          raw?: Json | null
          synced_at?: string
          venta_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "fudo_pagos_gasto_id_fkey"
            columns: ["gasto_id"]
            isOneToOne: false
            referencedRelation: "fudo_gastos"
            referencedColumns: ["fudo_id"]
          },
          {
            foreignKeyName: "fudo_pagos_metodo_pago_id_fkey"
            columns: ["metodo_pago_id"]
            isOneToOne: false
            referencedRelation: "fudo_metodos_pago"
            referencedColumns: ["fudo_id"]
          },
          {
            foreignKeyName: "fudo_pagos_venta_id_fkey"
            columns: ["venta_id"]
            isOneToOne: false
            referencedRelation: "fudo_ventas"
            referencedColumns: ["fudo_id"]
          },
        ]
      }
      fudo_productos: {
        Row: {
          activo: boolean | null
          categoria_id: string | null
          codigo: string | null
          costo: number | null
          descripcion: string | null
          fudo_id: string
          nombre: string | null
          precio: number | null
          raw: Json | null
          stock: number | null
          stock_control: boolean | null
          synced_at: string
        }
        Insert: {
          activo?: boolean | null
          categoria_id?: string | null
          codigo?: string | null
          costo?: number | null
          descripcion?: string | null
          fudo_id: string
          nombre?: string | null
          precio?: number | null
          raw?: Json | null
          stock?: number | null
          stock_control?: boolean | null
          synced_at?: string
        }
        Update: {
          activo?: boolean | null
          categoria_id?: string | null
          codigo?: string | null
          costo?: number | null
          descripcion?: string | null
          fudo_id?: string
          nombre?: string | null
          precio?: number | null
          raw?: Json | null
          stock?: number | null
          stock_control?: boolean | null
          synced_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "fudo_productos_categoria_id_fkey"
            columns: ["categoria_id"]
            isOneToOne: false
            referencedRelation: "fudo_categorias_producto"
            referencedColumns: ["fudo_id"]
          },
        ]
      }
      fudo_proveedores: {
        Row: {
          fudo_id: string
          nombre: string | null
          raw: Json | null
          synced_at: string
        }
        Insert: {
          fudo_id: string
          nombre?: string | null
          raw?: Json | null
          synced_at?: string
        }
        Update: {
          fudo_id?: string
          nombre?: string | null
          raw?: Json | null
          synced_at?: string
        }
        Relationships: []
      }
      fudo_sync_log: {
        Row: {
          error: string | null
          finalizado_en: string | null
          id: number
          iniciado_en: string | null
          recurso: string | null
          registros: number | null
          status: string | null
        }
        Insert: {
          error?: string | null
          finalizado_en?: string | null
          id?: number
          iniciado_en?: string | null
          recurso?: string | null
          registros?: number | null
          status?: string | null
        }
        Update: {
          error?: string | null
          finalizado_en?: string | null
          id?: number
          iniciado_en?: string | null
          recurso?: string | null
          registros?: number | null
          status?: string | null
        }
        Relationships: []
      }
      fudo_tokens: {
        Row: {
          api_key: string
          token: string
          vence: string
        }
        Insert: {
          api_key: string
          token: string
          vence: string
        }
        Update: {
          api_key?: string
          token?: string
          vence?: string
        }
        Relationships: []
      }
      fudo_venta_items: {
        Row: {
          cantidad: number | null
          fudo_id: string
          precio: number | null
          producto_id: string | null
          raw: Json | null
          synced_at: string
          venta_id: string | null
        }
        Insert: {
          cantidad?: number | null
          fudo_id: string
          precio?: number | null
          producto_id?: string | null
          raw?: Json | null
          synced_at?: string
          venta_id?: string | null
        }
        Update: {
          cantidad?: number | null
          fudo_id?: string
          precio?: number | null
          producto_id?: string | null
          raw?: Json | null
          synced_at?: string
          venta_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "fudo_venta_items_venta_id_fkey"
            columns: ["venta_id"]
            isOneToOne: false
            referencedRelation: "fudo_ventas"
            referencedColumns: ["fudo_id"]
          },
        ]
      }
      fudo_ventas: {
        Row: {
          cerrado_en: string | null
          cliente_id: string | null
          comentario: string | null
          creado_en: string | null
          estado: string | null
          fudo_id: string
          raw: Json | null
          synced_at: string
          tipo: string | null
          total: number | null
        }
        Insert: {
          cerrado_en?: string | null
          cliente_id?: string | null
          comentario?: string | null
          creado_en?: string | null
          estado?: string | null
          fudo_id: string
          raw?: Json | null
          synced_at?: string
          tipo?: string | null
          total?: number | null
        }
        Update: {
          cerrado_en?: string | null
          cliente_id?: string | null
          comentario?: string | null
          creado_en?: string | null
          estado?: string | null
          fudo_id?: string
          raw?: Json | null
          synced_at?: string
          tipo?: string | null
          total?: number | null
        }
        Relationships: [
          {
            foreignKeyName: "fudo_ventas_cliente_id_fkey"
            columns: ["cliente_id"]
            isOneToOne: false
            referencedRelation: "fudo_clientes"
            referencedColumns: ["fudo_id"]
          },
        ]
      }
      gastos: {
        Row: {
          a_confirmar: boolean
          categoria: string | null
          created_at: string | null
          created_by: string | null
          cuenta: string | null
          cuenta_automatica: boolean
          estado: string
          fecha: string
          fecha_vencimiento: string | null
          forma_pago: string
          fudo_categoria: string | null
          fudo_descripcion: string | null
          fudo_estado: string | null
          fudo_id: string | null
          fudo_proveedor: string | null
          fudo_revisar: boolean
          fudo_sincronizado_en: string | null
          id: string
          local: string
          monto: number
          observaciones: string | null
          origen: string
          periodo: string | null
          proveedor_id: string | null
          recurrente_id: string | null
          revisar_cuenta: boolean
          rubro: string | null
        }
        Insert: {
          a_confirmar?: boolean
          categoria?: string | null
          created_at?: string | null
          created_by?: string | null
          cuenta?: string | null
          cuenta_automatica?: boolean
          estado?: string
          fecha?: string
          fecha_vencimiento?: string | null
          forma_pago: string
          fudo_categoria?: string | null
          fudo_descripcion?: string | null
          fudo_estado?: string | null
          fudo_id?: string | null
          fudo_proveedor?: string | null
          fudo_revisar?: boolean
          fudo_sincronizado_en?: string | null
          id?: string
          local: string
          monto: number
          observaciones?: string | null
          origen?: string
          periodo?: string | null
          proveedor_id?: string | null
          recurrente_id?: string | null
          revisar_cuenta?: boolean
          rubro?: string | null
        }
        Update: {
          a_confirmar?: boolean
          categoria?: string | null
          created_at?: string | null
          created_by?: string | null
          cuenta?: string | null
          cuenta_automatica?: boolean
          estado?: string
          fecha?: string
          fecha_vencimiento?: string | null
          forma_pago?: string
          fudo_categoria?: string | null
          fudo_descripcion?: string | null
          fudo_estado?: string | null
          fudo_id?: string | null
          fudo_proveedor?: string | null
          fudo_revisar?: boolean
          fudo_sincronizado_en?: string | null
          id?: string
          local?: string
          monto?: number
          observaciones?: string | null
          origen?: string
          periodo?: string | null
          proveedor_id?: string | null
          recurrente_id?: string | null
          revisar_cuenta?: boolean
          rubro?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "gastos_created_by_fkey"
            columns: ["created_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_cuenta_fkey"
            columns: ["cuenta"]
            isOneToOne: false
            referencedRelation: "plan_cuentas"
            referencedColumns: ["codigo"]
          },
          {
            foreignKeyName: "gastos_local_fkey"
            columns: ["local"]
            isOneToOne: false
            referencedRelation: "locales_config"
            referencedColumns: ["sucursal"]
          },
          {
            foreignKeyName: "gastos_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_recurrente_fkey"
            columns: ["recurrente_id"]
            isOneToOne: false
            referencedRelation: "gastos_recurrentes"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_recurrente_fkey"
            columns: ["recurrente_id"]
            isOneToOne: false
            referencedRelation: "v_gastos_recurrentes"
            referencedColumns: ["id"]
          },
        ]
      }
      gastos_adjuntos: {
        Row: {
          created_at: string
          gasto_id: string
          id: string
          nombre: string
          ruta: string
          subido_por: string | null
          tamano: number | null
          tipo: string | null
        }
        Insert: {
          created_at?: string
          gasto_id: string
          id?: string
          nombre: string
          ruta: string
          subido_por?: string | null
          tamano?: number | null
          tipo?: string | null
        }
        Update: {
          created_at?: string
          gasto_id?: string
          id?: string
          nombre?: string
          ruta?: string
          subido_por?: string | null
          tamano?: number | null
          tipo?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "gastos_adjuntos_gasto_id_fkey"
            columns: ["gasto_id"]
            isOneToOne: false
            referencedRelation: "gastos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_adjuntos_gasto_id_fkey"
            columns: ["gasto_id"]
            isOneToOne: false
            referencedRelation: "v_gastos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_adjuntos_subido_por_fkey"
            columns: ["subido_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      gastos_fudo_equivalencias: {
        Row: {
          actualizado_por: string | null
          cuenta: string
          etiqueta: string
          texto: string
          updated_at: string
        }
        Insert: {
          actualizado_por?: string | null
          cuenta: string
          etiqueta: string
          texto: string
          updated_at?: string
        }
        Update: {
          actualizado_por?: string | null
          cuenta?: string
          etiqueta?: string
          texto?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "gastos_fudo_equivalencias_actualizado_por_fkey"
            columns: ["actualizado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_fudo_equivalencias_cuenta_fkey"
            columns: ["cuenta"]
            isOneToOne: false
            referencedRelation: "plan_cuentas"
            referencedColumns: ["codigo"]
          },
        ]
      }
      gastos_fudo_proveedores: {
        Row: {
          actualizado_por: string | null
          etiqueta: string
          no_es_proveedor: boolean
          proveedor_id: string | null
          texto: string
          updated_at: string
        }
        Insert: {
          actualizado_por?: string | null
          etiqueta: string
          no_es_proveedor?: boolean
          proveedor_id?: string | null
          texto: string
          updated_at?: string
        }
        Update: {
          actualizado_por?: string | null
          etiqueta?: string
          no_es_proveedor?: boolean
          proveedor_id?: string | null
          texto?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "gastos_fudo_proveedores_actualizado_por_fkey"
            columns: ["actualizado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_fudo_proveedores_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
        ]
      }
      gastos_fudo_sync: {
        Row: {
          creado_en: string
          ejecutado_por: string | null
          error: string | null
          id: string
          local: string
          ok: boolean
          origen: string
          resumen: Json | null
        }
        Insert: {
          creado_en?: string
          ejecutado_por?: string | null
          error?: string | null
          id?: string
          local: string
          ok: boolean
          origen: string
          resumen?: Json | null
        }
        Update: {
          creado_en?: string
          ejecutado_por?: string | null
          error?: string | null
          id?: string
          local?: string
          ok?: boolean
          origen?: string
          resumen?: Json | null
        }
        Relationships: [
          {
            foreignKeyName: "gastos_fudo_sync_ejecutado_por_fkey"
            columns: ["ejecutado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_fudo_sync_local_fkey"
            columns: ["local"]
            isOneToOne: false
            referencedRelation: "locales_config"
            referencedColumns: ["sucursal"]
          },
        ]
      }
      gastos_pagos: {
        Row: {
          cheque_id: string | null
          created_at: string
          gasto_id: string
          id: string
          monto: number
          pago_id: string
        }
        ComputedFields: never
        Insert: {
          cheque_id?: string | null
          created_at?: string
          gasto_id: string
          id?: string
          monto: number
          pago_id: string
        }
        Update: {
          cheque_id?: string | null
          created_at?: string
          gasto_id?: string
          id?: string
          monto?: number
          pago_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "gastos_pagos_cheque_fk"
            columns: ["cheque_id"]
            isOneToOne: false
            referencedRelation: "cheques"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_pagos_cheque_fk"
            columns: ["cheque_id"]
            isOneToOne: false
            referencedRelation: "v_cheques"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_pagos_gasto_id_fkey"
            columns: ["gasto_id"]
            isOneToOne: false
            referencedRelation: "gastos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_pagos_gasto_id_fkey"
            columns: ["gasto_id"]
            isOneToOne: false
            referencedRelation: "v_gastos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_pagos_gasto_id_fkey"
            columns: ["gasto_id"]
            isOneToOne: false
            referencedRelation: "v_gastos_costo_unidad"
            referencedColumns: ["gasto_id"]
          },
          {
            foreignKeyName: "gastos_pagos_pago_id_fkey"
            columns: ["pago_id"]
            isOneToOne: false
            referencedRelation: "pagos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_pagos_pago_id_fkey"
            columns: ["pago_id"]
            isOneToOne: false
            referencedRelation: "v_gastos_pagos"
            referencedColumns: ["id"]
          },
        ]
      }
      pagos: {
        Row: {
          anulado_en: string | null
          anulado_motivo: string | null
          anulado_por: string | null
          comprobante_url: string | null
          created_at: string
          cuenta_id: string | null
          fecha: string
          forma_pago: string | null
          fudo_payment_id: string | null
          id: string
          importe: number
          nota: string | null
          origen: string
          proveedor_id: string | null
          registrado_por: string | null
        }
        ComputedFields: never
        Insert: {
          anulado_en?: string | null
          anulado_motivo?: string | null
          anulado_por?: string | null
          comprobante_url?: string | null
          created_at?: string
          cuenta_id?: string | null
          fecha: string
          forma_pago?: string | null
          fudo_payment_id?: string | null
          id?: string
          importe: number
          nota?: string | null
          origen?: string
          proveedor_id?: string | null
          registrado_por?: string | null
        }
        Update: {
          anulado_en?: string | null
          anulado_motivo?: string | null
          anulado_por?: string | null
          comprobante_url?: string | null
          created_at?: string
          cuenta_id?: string | null
          fecha?: string
          forma_pago?: string | null
          fudo_payment_id?: string | null
          id?: string
          importe?: number
          nota?: string | null
          origen?: string
          proveedor_id?: string | null
          registrado_por?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "pagos_cuenta_id_fkey"
            columns: ["cuenta_id"]
            isOneToOne: false
            referencedRelation: "cajas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "pagos_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
        ]
      }
      gastos_recurrentes: {
        Row: {
          activo: boolean
          creado_por: string | null
          created_at: string
          cuenta: string
          cuenta_debito_id: string | null
          desde: string
          dia_del_mes: number
          dias_para_vencer: number | null
          forma_pago: string
          hasta: string | null
          id: string
          local: string
          monto: number
          monto_variable: boolean
          nombre: string
          observaciones: string | null
          proveedor_id: string | null
          updated_at: string
          vence_dia: number
          vence_mes_siguiente: boolean
        }
        ComputedFields: never
        Insert: {
          activo?: boolean
          creado_por?: string | null
          created_at?: string
          cuenta: string
          cuenta_debito_id?: string | null
          desde: string
          dia_del_mes: number
          dias_para_vencer?: number | null
          forma_pago: string
          hasta?: string | null
          id?: string
          local: string
          monto: number
          monto_variable?: boolean
          nombre: string
          observaciones?: string | null
          proveedor_id?: string | null
          updated_at?: string
          vence_dia: number
          vence_mes_siguiente?: boolean
        }
        Update: {
          activo?: boolean
          creado_por?: string | null
          created_at?: string
          cuenta?: string
          cuenta_debito_id?: string | null
          desde?: string
          dia_del_mes?: number
          dias_para_vencer?: number | null
          forma_pago?: string
          hasta?: string | null
          id?: string
          local?: string
          monto?: number
          monto_variable?: boolean
          nombre?: string
          observaciones?: string | null
          proveedor_id?: string | null
          updated_at?: string
          vence_dia?: number
          vence_mes_siguiente?: boolean
        }
        Relationships: [
          {
            foreignKeyName: "gastos_recurrentes_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_recurrentes_cuenta_debito_id_fkey"
            columns: ["cuenta_debito_id"]
            isOneToOne: false
            referencedRelation: "cajas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_recurrentes_cuenta_fkey"
            columns: ["cuenta"]
            isOneToOne: false
            referencedRelation: "plan_cuentas"
            referencedColumns: ["codigo"]
          },
          {
            foreignKeyName: "gastos_recurrentes_local_fkey"
            columns: ["local"]
            isOneToOne: false
            referencedRelation: "locales_config"
            referencedColumns: ["sucursal"]
          },
          {
            foreignKeyName: "gastos_recurrentes_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
        ]
      }
      historial_cambios: {
        Row: {
          accion: string
          antes: Json | null
          despues: Json | null
          en: string
          id: number
          motivo: string | null
          registro_id: string
          tabla: string
          usuario: string | null
        }
        ComputedFields: never
        Insert: {
          accion: string
          antes?: Json | null
          despues?: Json | null
          en?: string
          id?: never
          motivo?: string | null
          registro_id: string
          tabla: string
          usuario?: string | null
        }
        Update: {
          accion?: string
          antes?: Json | null
          despues?: Json | null
          en?: string
          id?: never
          motivo?: string | null
          registro_id?: string
          tabla?: string
          usuario?: string | null
        }
        Relationships: []
      }
      informes_diarios: {
        Row: {
          actividades: Json
          autor_id: string | null
          comentario: string | null
          created_at: string | null
          destinatarios: string[]
          fecha: string
          horario_fin: string | null
          horario_inicio: string | null
          id: string
          tareas_completadas: Json
        }
        Insert: {
          actividades?: Json
          autor_id?: string | null
          comentario?: string | null
          created_at?: string | null
          destinatarios?: string[]
          fecha: string
          horario_fin?: string | null
          horario_inicio?: string | null
          id?: string
          tareas_completadas?: Json
        }
        Update: {
          actividades?: Json
          autor_id?: string | null
          comentario?: string | null
          created_at?: string | null
          destinatarios?: string[]
          fecha?: string
          horario_fin?: string | null
          horario_inicio?: string | null
          id?: string
          tareas_completadas?: Json
        }
        Relationships: [
          {
            foreignKeyName: "informes_diarios_autor_id_fkey"
            columns: ["autor_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      locales_config: {
        Row: {
          activo: boolean | null
          caja_default: string | null
          created_at: string | null
          cuenta_local_id: string | null
          id: string
          orden: number
          razon_social_id: string | null
          sucursal: string
          tiene_fudo: boolean
          tipo: string
          updated_at: string | null
        }
        ComputedFields: never
        Insert: {
          activo?: boolean | null
          caja_default?: string | null
          created_at?: string | null
          cuenta_local_id?: string | null
          id?: string
          orden?: number
          razon_social_id?: string | null
          sucursal: string
          tiene_fudo?: boolean
          tipo?: string
          updated_at?: string | null
        }
        Update: {
          activo?: boolean | null
          caja_default?: string | null
          created_at?: string | null
          cuenta_local_id?: string | null
          id?: string
          orden?: number
          razon_social_id?: string | null
          sucursal?: string
          tiene_fudo?: boolean
          tipo?: string
          updated_at?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "locales_config_caja_default_fkey"
            columns: ["caja_default"]
            isOneToOne: false
            referencedRelation: "cajas"
            referencedColumns: ["nombre"]
          },
          {
            foreignKeyName: "locales_config_cuenta_local_id_fkey"
            columns: ["cuenta_local_id"]
            isOneToOne: true
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "locales_config_razon_social_id_fkey"
            columns: ["razon_social_id"]
            isOneToOne: false
            referencedRelation: "razones_sociales"
            referencedColumns: ["id"]
          },
        ]
      }
      locales_facturacion: {
        Row: {
          activo: boolean
          created_at: string
          cuit: string
          direccion: string
          id: string
          nombre: string
          orden: number
          razon_social: string
          slug: string
          sucursal: string
          updated_at: string
        }
        Insert: {
          activo?: boolean
          created_at?: string
          cuit: string
          direccion: string
          id?: string
          nombre: string
          orden?: number
          razon_social: string
          slug: string
          sucursal: string
          updated_at?: string
        }
        Update: {
          activo?: boolean
          created_at?: string
          cuit?: string
          direccion?: string
          id?: string
          nombre?: string
          orden?: number
          razon_social?: string
          slug?: string
          sucursal?: string
          updated_at?: string
        }
        Relationships: []
      }
      movimientos_cuentas: {
        Row: {
          anulado_en: string | null
          anulado_motivo: string | null
          anulado_por: string | null
          created_at: string
          cuenta: string | null
          cuenta_destino: string
          cuenta_origen: string | null
          deuda_anterior: number
          fecha: string
          id: string
          importe: number
          motivo: string | null
          registrado_por: string | null
          tipo: string
        }
        ComputedFields: never
        Insert: {
          anulado_en?: string | null
          anulado_motivo?: string | null
          anulado_por?: string | null
          created_at?: string
          cuenta?: string | null
          cuenta_destino: string
          cuenta_origen?: string | null
          deuda_anterior?: number
          fecha: string
          id?: string
          importe: number
          motivo?: string | null
          registrado_por?: string | null
          tipo: string
        }
        Update: {
          anulado_en?: string | null
          anulado_motivo?: string | null
          anulado_por?: string | null
          created_at?: string
          cuenta?: string | null
          cuenta_destino?: string
          cuenta_origen?: string | null
          deuda_anterior?: number
          fecha?: string
          id?: string
          importe?: number
          motivo?: string | null
          registrado_por?: string | null
          tipo?: string
        }
        Relationships: [
          {
            foreignKeyName: "movimientos_cuentas_cuenta_fkey"
            columns: ["cuenta"]
            isOneToOne: false
            referencedRelation: "plan_cuentas"
            referencedColumns: ["codigo"]
          },
          {
            foreignKeyName: "movimientos_cuentas_cuenta_destino_fkey"
            columns: ["cuenta_destino"]
            isOneToOne: false
            referencedRelation: "cajas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "movimientos_cuentas_cuenta_origen_fkey"
            columns: ["cuenta_origen"]
            isOneToOne: false
            referencedRelation: "cajas"
            referencedColumns: ["id"]
          },
        ]
      }
      nomenclador_categorias: {
        Row: {
          activo: boolean
          created_at: string
          id: string
          nombre: string
          orden: number
          tipo: string | null
        }
        Insert: {
          activo?: boolean
          created_at?: string
          id?: string
          nombre: string
          orden?: number
          tipo?: string | null
        }
        Update: {
          activo?: boolean
          created_at?: string
          id?: string
          nombre?: string
          orden?: number
          tipo?: string | null
        }
        Relationships: []
      }
      nomenclador_codigo_secuencias: {
        Row: {
          prefijo: string
          ultimo: number
        }
        Insert: {
          prefijo: string
          ultimo?: number
        }
        Update: {
          prefijo?: string
          ultimo?: number
        }
        Relationships: []
      }
      nomenclador_componentes: {
        Row: {
          cantidad: number | null
          componente_id: string
          id: string
          item_id: string
          merma_pct: number | null
          notas: string | null
          orden: number
          unidad: string | null
        }
        Insert: {
          cantidad?: number | null
          componente_id: string
          id?: string
          item_id: string
          merma_pct?: number | null
          notas?: string | null
          orden?: number
          unidad?: string | null
        }
        Update: {
          cantidad?: number | null
          componente_id?: string
          id?: string
          item_id?: string
          merma_pct?: number | null
          notas?: string | null
          orden?: number
          unidad?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "nomenclador_componentes_componente_id_fkey"
            columns: ["componente_id"]
            isOneToOne: false
            referencedRelation: "nomenclador_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "nomenclador_componentes_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "nomenclador_items"
            referencedColumns: ["id"]
          },
        ]
      }
      nomenclador_externos: {
        Row: {
          activo: boolean
          codigo: string
          created_at: string
          id: string
          item_id: string | null
          nombre: string
          notas: string | null
          origen: string
          sistema: string
          updated_at: string
        }
        Insert: {
          activo?: boolean
          codigo: string
          created_at?: string
          id?: string
          item_id?: string | null
          nombre: string
          notas?: string | null
          origen?: string
          sistema: string
          updated_at?: string
        }
        Update: {
          activo?: boolean
          codigo?: string
          created_at?: string
          id?: string
          item_id?: string | null
          nombre?: string
          notas?: string | null
          origen?: string
          sistema?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "nomenclador_externos_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "nomenclador_items"
            referencedColumns: ["id"]
          },
        ]
      }
      nomenclador_items: {
        Row: {
          a_revisar: boolean
          categoria_id: string | null
          clave_importacion: string | null
          codigo: string
          created_at: string
          created_by: string | null
          estado: string
          id: string
          nombre: string
          nombres_alternativos: string[]
          notas: string | null
          presentacion_id: string | null
          rinde_cantidad: number | null
          sabor_id: string | null
          tipo: string
          unidad_base: string | null
          updated_at: string
          updated_by: string | null
          variante_de: string | null
        }
        Insert: {
          a_revisar?: boolean
          categoria_id?: string | null
          clave_importacion?: string | null
          codigo: string
          created_at?: string
          created_by?: string | null
          estado?: string
          id?: string
          nombre: string
          nombres_alternativos?: string[]
          notas?: string | null
          presentacion_id?: string | null
          rinde_cantidad?: number | null
          sabor_id?: string | null
          tipo: string
          unidad_base?: string | null
          updated_at?: string
          updated_by?: string | null
          variante_de?: string | null
        }
        Update: {
          a_revisar?: boolean
          categoria_id?: string | null
          clave_importacion?: string | null
          codigo?: string
          created_at?: string
          created_by?: string | null
          estado?: string
          id?: string
          nombre?: string
          nombres_alternativos?: string[]
          notas?: string | null
          presentacion_id?: string | null
          rinde_cantidad?: number | null
          sabor_id?: string | null
          tipo?: string
          unidad_base?: string | null
          updated_at?: string
          updated_by?: string | null
          variante_de?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "nomenclador_items_categoria_id_fkey"
            columns: ["categoria_id"]
            isOneToOne: false
            referencedRelation: "nomenclador_categorias"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "nomenclador_items_created_by_fkey"
            columns: ["created_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "nomenclador_items_presentacion_id_fkey"
            columns: ["presentacion_id"]
            isOneToOne: false
            referencedRelation: "nomenclador_presentaciones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "nomenclador_items_sabor_id_fkey"
            columns: ["sabor_id"]
            isOneToOne: false
            referencedRelation: "nomenclador_sabores"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "nomenclador_items_updated_by_fkey"
            columns: ["updated_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "nomenclador_items_variante_de_fkey"
            columns: ["variante_de"]
            isOneToOne: false
            referencedRelation: "nomenclador_items"
            referencedColumns: ["id"]
          },
        ]
      }
      nomenclador_presentaciones: {
        Row: {
          activo: boolean
          cantidad: number | null
          created_at: string
          id: string
          nombre: string
          orden: number
          unidad: string | null
        }
        Insert: {
          activo?: boolean
          cantidad?: number | null
          created_at?: string
          id?: string
          nombre: string
          orden?: number
          unidad?: string | null
        }
        Update: {
          activo?: boolean
          cantidad?: number | null
          created_at?: string
          id?: string
          nombre?: string
          orden?: number
          unidad?: string | null
        }
        Relationships: []
      }
      nomenclador_sabores: {
        Row: {
          activo: boolean
          created_at: string
          id: string
          nombre: string
          nombres_alternativos: string[]
          orden: number
        }
        Insert: {
          activo?: boolean
          created_at?: string
          id?: string
          nombre: string
          nombres_alternativos?: string[]
          orden?: number
        }
        Update: {
          activo?: boolean
          created_at?: string
          id?: string
          nombre?: string
          nombres_alternativos?: string[]
          orden?: number
        }
        Relationships: []
      }
      notificaciones: {
        Row: {
          created_at: string | null
          cuerpo: string | null
          id: string
          leida: boolean
          tipo: string | null
          titulo: string
          url: string | null
          user_id: string
        }
        Insert: {
          created_at?: string | null
          cuerpo?: string | null
          id?: string
          leida?: boolean
          tipo?: string | null
          titulo: string
          url?: string | null
          user_id: string
        }
        Update: {
          created_at?: string | null
          cuerpo?: string | null
          id?: string
          leida?: boolean
          tipo?: string | null
          titulo?: string
          url?: string | null
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "notificaciones_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      pedido_eventos: {
        Row: {
          autor_id: string | null
          autor_nombre: string | null
          autor_rol: string | null
          created_at: string
          detalle: Json
          id: string
          pedido_id: string
          tipo: string
        }
        Insert: {
          autor_id?: string | null
          autor_nombre?: string | null
          autor_rol?: string | null
          created_at?: string
          detalle?: Json
          id?: string
          pedido_id: string
          tipo: string
        }
        Update: {
          autor_id?: string | null
          autor_nombre?: string | null
          autor_rol?: string | null
          created_at?: string
          detalle?: Json
          id?: string
          pedido_id?: string
          tipo?: string
        }
        Relationships: [
          {
            foreignKeyName: "pedido_eventos_autor_id_fkey"
            columns: ["autor_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "pedido_eventos_pedido_id_fkey"
            columns: ["pedido_id"]
            isOneToOne: false
            referencedRelation: "pedidos"
            referencedColumns: ["id"]
          },
        ]
      }
      pedido_items: {
        Row: {
          cantidad: number
          cantidad_enviada: number | null
          cantidad_recibida: number | null
          created_at: string | null
          id: string
          origen: string
          pedido_id: string | null
          producto_id: string | null
          producto_nombre: string
          valor_total: number | null
        }
        Insert: {
          cantidad: number
          cantidad_enviada?: number | null
          cantidad_recibida?: number | null
          created_at?: string | null
          id?: string
          origen?: string
          pedido_id?: string | null
          producto_id?: string | null
          producto_nombre: string
          valor_total?: number | null
        }
        Update: {
          cantidad?: number
          cantidad_enviada?: number | null
          cantidad_recibida?: number | null
          created_at?: string | null
          id?: string
          origen?: string
          pedido_id?: string | null
          producto_id?: string | null
          producto_nombre?: string
          valor_total?: number | null
        }
        Relationships: [
          {
            foreignKeyName: "pedido_items_pedido_id_fkey"
            columns: ["pedido_id"]
            isOneToOne: false
            referencedRelation: "pedidos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "pedido_items_producto_id_fkey"
            columns: ["producto_id"]
            isOneToOne: false
            referencedRelation: "productos"
            referencedColumns: ["id"]
          },
        ]
      }
      pedido_mensajes: {
        Row: {
          autor_id: string | null
          autor_nombre: string
          autor_rol: string
          created_at: string | null
          id: string
          pedido_id: string
          texto: string
        }
        Insert: {
          autor_id?: string | null
          autor_nombre: string
          autor_rol: string
          created_at?: string | null
          id?: string
          pedido_id: string
          texto: string
        }
        Update: {
          autor_id?: string | null
          autor_nombre?: string
          autor_rol?: string
          created_at?: string | null
          id?: string
          pedido_id?: string
          texto?: string
        }
        Relationships: [
          {
            foreignKeyName: "pedido_mensajes_autor_id_fkey"
            columns: ["autor_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "pedido_mensajes_pedido_id_fkey"
            columns: ["pedido_id"]
            isOneToOne: false
            referencedRelation: "pedidos"
            referencedColumns: ["id"]
          },
        ]
      }
      pedidos: {
        Row: {
          cancelado_at: string | null
          cancelado_por: string | null
          cierre_automatico: boolean
          created_at: string | null
          destino: string
          enviado_at: string | null
          estado: string | null
          grupo_id: string | null
          id: string
          local_id: string | null
          local_nombre: string
          motivo_cancelacion: string | null
          nota_recepcion: string | null
          notas: string | null
          numero: number
          preparando_at: string | null
          recepcion_con_diferencias: boolean
          recibido_at: string | null
          version_anterior: boolean
        }
        Insert: {
          cancelado_at?: string | null
          cancelado_por?: string | null
          cierre_automatico?: boolean
          created_at?: string | null
          destino: string
          enviado_at?: string | null
          estado?: string | null
          grupo_id?: string | null
          id?: string
          local_id?: string | null
          local_nombre: string
          motivo_cancelacion?: string | null
          nota_recepcion?: string | null
          notas?: string | null
          numero?: number
          preparando_at?: string | null
          recepcion_con_diferencias?: boolean
          recibido_at?: string | null
          version_anterior?: boolean
        }
        Update: {
          cancelado_at?: string | null
          cancelado_por?: string | null
          cierre_automatico?: boolean
          created_at?: string | null
          destino?: string
          enviado_at?: string | null
          estado?: string | null
          grupo_id?: string | null
          id?: string
          local_id?: string | null
          local_nombre?: string
          motivo_cancelacion?: string | null
          nota_recepcion?: string | null
          notas?: string | null
          numero?: number
          preparando_at?: string | null
          recepcion_con_diferencias?: boolean
          recibido_at?: string | null
          version_anterior?: boolean
        }
        Relationships: [
          {
            foreignKeyName: "pedidos_cancelado_por_fkey"
            columns: ["cancelado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "pedidos_local_id_fkey"
            columns: ["local_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      permisos_catalogo: {
        Row: {
          area: string | null
          clave: string
          nombre: string
          reservada: boolean
          solo_admin: boolean
          tipo: string
        }
        Insert: {
          area?: string | null
          clave: string
          nombre: string
          reservada?: boolean
          solo_admin?: boolean
          tipo: string
        }
        Update: {
          area?: string | null
          clave?: string
          nombre?: string
          reservada?: boolean
          solo_admin?: boolean
          tipo?: string
        }
        Relationships: []
      }
      permisos_historial: {
        Row: {
          cambio: Json
          created_at: string
          hecho_por: string | null
          id: string
          persona_id: string | null
          rol_key: string | null
        }
        Insert: {
          cambio: Json
          created_at?: string
          hecho_por?: string | null
          id?: string
          persona_id?: string | null
          rol_key?: string | null
        }
        Update: {
          cambio?: Json
          created_at?: string
          hecho_por?: string | null
          id?: string
          persona_id?: string | null
          rol_key?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "permisos_historial_hecho_por_fkey"
            columns: ["hecho_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "permisos_historial_persona_id_fkey"
            columns: ["persona_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "permisos_historial_rol_key_fkey"
            columns: ["rol_key"]
            isOneToOne: false
            referencedRelation: "roles"
            referencedColumns: ["key"]
          },
        ]
      }
      persona_permisos: {
        Row: {
          efecto: string
          permiso: string
          persona_id: string
        }
        Insert: {
          efecto: string
          permiso: string
          persona_id: string
        }
        Update: {
          efecto?: string
          permiso?: string
          persona_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "persona_permisos_permiso_fkey"
            columns: ["permiso"]
            isOneToOne: false
            referencedRelation: "permisos_catalogo"
            referencedColumns: ["clave"]
          },
          {
            foreignKeyName: "persona_permisos_persona_id_fkey"
            columns: ["persona_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      persona_sucursales: {
        Row: {
          local_config_id: string
          persona_id: string
        }
        Insert: {
          local_config_id: string
          persona_id: string
        }
        Update: {
          local_config_id?: string
          persona_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "persona_sucursales_local_config_id_fkey"
            columns: ["local_config_id"]
            isOneToOne: false
            referencedRelation: "locales_config"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "persona_sucursales_persona_id_fkey"
            columns: ["persona_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      periodos: {
        Row: {
          cerrado_en: string | null
          cerrado_por: string | null
          estado: string
          id: string | null
          motivo: string | null
          periodo: string
          reabierto_en: string | null
          reabierto_por: string | null
          updated_at: string
        }
        Insert: {
          cerrado_en?: string | null
          cerrado_por?: string | null
          estado?: string
          id?: never
          motivo?: string | null
          periodo: string
          reabierto_en?: string | null
          reabierto_por?: string | null
          updated_at?: string
        }
        Update: {
          cerrado_en?: string | null
          cerrado_por?: string | null
          estado?: string
          id?: never
          motivo?: string | null
          periodo?: string
          reabierto_en?: string | null
          reabierto_por?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "periodos_cerrado_por_fkey"
            columns: ["cerrado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "periodos_reabierto_por_fkey"
            columns: ["reabierto_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      periodos_pedidos: {
        Row: {
          estado: string
          id: string
          motivo: string
          pedido_en: string
          pedido_por: string | null
          periodo: string
          respondido_en: string | null
          respondido_por: string | null
          respuesta: string | null
        }
        Insert: {
          estado?: string
          id?: string
          motivo: string
          pedido_en?: string
          pedido_por?: string | null
          periodo: string
          respondido_en?: string | null
          respondido_por?: string | null
          respuesta?: string | null
        }
        Update: {
          estado?: string
          id?: string
          motivo?: string
          pedido_en?: string
          pedido_por?: string | null
          periodo?: string
          respondido_en?: string | null
          respondido_por?: string | null
          respuesta?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "periodos_pedidos_pedido_por_fkey"
            columns: ["pedido_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "periodos_pedidos_periodo_fkey"
            columns: ["periodo"]
            isOneToOne: false
            referencedRelation: "periodos"
            referencedColumns: ["periodo"]
          },
          {
            foreignKeyName: "periodos_pedidos_respondido_por_fkey"
            columns: ["respondido_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      plan_cuentas: {
        Row: {
          activa: boolean
          categoria_gasto: string | null
          codigo: string
          del_sistema: boolean
          imputable: boolean
          incluye: string | null
          incluye_propuesto: boolean
          nivel: number
          nombre: string
          orden: number
          padre: string | null
          rubro_gasto: string | null
          tablero_fabrica: string | null
          tablero_locales: string | null
          tipo: string
          uso_gastos: string | null
        }
        Insert: {
          activa?: boolean
          categoria_gasto?: string | null
          codigo: string
          del_sistema?: boolean
          imputable: boolean
          incluye?: string | null
          incluye_propuesto?: boolean
          nivel: number
          nombre: string
          orden: number
          padre?: string | null
          rubro_gasto?: string | null
          tablero_fabrica?: string | null
          tablero_locales?: string | null
          tipo: string
          uso_gastos?: string | null
        }
        Update: {
          activa?: boolean
          categoria_gasto?: string | null
          codigo?: string
          del_sistema?: boolean
          imputable?: boolean
          incluye?: string | null
          incluye_propuesto?: boolean
          nivel?: number
          nombre?: string
          orden?: number
          padre?: string | null
          rubro_gasto?: string | null
          tablero_fabrica?: string | null
          tablero_locales?: string | null
          tipo?: string
          uso_gastos?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "plan_cuentas_padre_fkey"
            columns: ["padre"]
            isOneToOne: false
            referencedRelation: "plan_cuentas"
            referencedColumns: ["codigo"]
          },
        ]
      }
      posberry_conexiones: {
        Row: {
          actualizado_por: string | null
          api_key: string
          id: string
          local: string | null
          probada_en: string | null
          probada_error: string | null
          probada_ok: boolean | null
          secret_id: string
          updated_at: string
          uso: string
        }
        ComputedFields: never
        Insert: {
          actualizado_por?: string | null
          api_key: string
          id?: string
          local?: string | null
          probada_en?: string | null
          probada_error?: string | null
          probada_ok?: boolean | null
          secret_id: string
          updated_at?: string
          uso: string
        }
        Update: {
          actualizado_por?: string | null
          api_key?: string
          id?: string
          local?: string | null
          probada_en?: string | null
          probada_error?: string | null
          probada_ok?: boolean | null
          secret_id?: string
          updated_at?: string
          uso?: string
        }
        Relationships: [
          {
            foreignKeyName: "posberry_conexiones_actualizado_por_fkey"
            columns: ["actualizado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "posberry_conexiones_local_fkey"
            columns: ["local"]
            isOneToOne: false
            referencedRelation: "locales_config"
            referencedColumns: ["sucursal"]
          },
        ]
      }
      posberry_sync: {
        Row: {
          completa_en_curso: boolean
          creado_en: string
          cursor_id: string | null
          error: string | null
          filas: number
          hasta: string | null
          id: string
          ok: boolean
          origen: string | null
          parcial: boolean
          recurso: string
        }
        ComputedFields: never
        Insert: {
          completa_en_curso?: boolean
          creado_en?: string
          cursor_id?: string | null
          error?: string | null
          filas?: number
          hasta?: string | null
          id?: string
          ok: boolean
          origen?: string | null
          parcial?: boolean
          recurso: string
        }
        Update: {
          completa_en_curso?: boolean
          creado_en?: string
          cursor_id?: string | null
          error?: string | null
          filas?: number
          hasta?: string | null
          id?: string
          ok?: boolean
          origen?: string | null
          parcial?: boolean
          recurso?: string
        }
        Relationships: []
      }
      producto_mapeos: {
        Row: {
          created_at: string | null
          id: string
          ignorado: boolean
          nombre_posberry: string
          producto_id: string | null
        }
        Insert: {
          created_at?: string | null
          id?: string
          ignorado?: boolean
          nombre_posberry: string
          producto_id?: string | null
        }
        Update: {
          created_at?: string | null
          id?: string
          ignorado?: boolean
          nombre_posberry?: string
          producto_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "producto_mapeos_producto_id_fkey"
            columns: ["producto_id"]
            isOneToOne: false
            referencedRelation: "productos"
            referencedColumns: ["id"]
          },
        ]
      }
      productos: {
        Row: {
          activo: boolean | null
          categoria: string | null
          codigo: number | null
          created_at: string | null
          descripcion: string | null
          destino: string
          icono: string | null
          id: string
          nombre: string
          precio: number | null
          presentacion_id: string | null
          sabor_id: string | null
          tamanio_id: string | null
          tipo: string
          unidad: string | null
        }
        Insert: {
          activo?: boolean | null
          categoria?: string | null
          codigo?: number | null
          created_at?: string | null
          descripcion?: string | null
          destino: string
          icono?: string | null
          id?: string
          nombre: string
          precio?: number | null
          presentacion_id?: string | null
          sabor_id?: string | null
          tamanio_id?: string | null
          tipo: string
          unidad?: string | null
        }
        Update: {
          activo?: boolean | null
          categoria?: string | null
          codigo?: number | null
          created_at?: string | null
          descripcion?: string | null
          destino?: string
          icono?: string | null
          id?: string
          nombre?: string
          precio?: number | null
          presentacion_id?: string | null
          sabor_id?: string | null
          tamanio_id?: string | null
          tipo?: string
          unidad?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "productos_categoria_fkey"
            columns: ["destino", "categoria"]
            isOneToOne: false
            referencedRelation: "catalogo_categorias"
            referencedColumns: ["destino", "nombre"]
          },
          {
            foreignKeyName: "productos_presentacion_id_fkey"
            columns: ["presentacion_id"]
            isOneToOne: false
            referencedRelation: "fabrica_presentaciones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "productos_sabor_id_fkey"
            columns: ["sabor_id"]
            isOneToOne: false
            referencedRelation: "fabrica_sabores"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "productos_tamanio_id_fkey"
            columns: ["tamanio_id"]
            isOneToOne: false
            referencedRelation: "fabrica_tamanios"
            referencedColumns: ["id"]
          },
        ]
      }
      profiles: {
        Row: {
          created_at: string | null
          estado: string
          id: string
          local_nombre: string | null
          modulos_permitidos: string[]
          nombre: string
          nombre_posberry: string | null
          rol: string
          whatsapp_apikey: string | null
          whatsapp_phone: string | null
        }
        Insert: {
          created_at?: string | null
          estado?: string
          id: string
          local_nombre?: string | null
          modulos_permitidos?: string[]
          nombre: string
          nombre_posberry?: string | null
          rol: string
          whatsapp_apikey?: string | null
          whatsapp_phone?: string | null
        }
        Update: {
          created_at?: string | null
          estado?: string
          id?: string
          local_nombre?: string | null
          modulos_permitidos?: string[]
          nombre?: string
          nombre_posberry?: string | null
          rol?: string
          whatsapp_apikey?: string | null
          whatsapp_phone?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "profiles_rol_fkey"
            columns: ["rol"]
            isOneToOne: false
            referencedRelation: "roles"
            referencedColumns: ["key"]
          },
        ]
      }
      proveedores: {
        Row: {
          a_revisar: boolean
          categoria: string | null
          condiciones_pago: string | null
          contacto_email: string | null
          contacto_nombre: string | null
          contacto_telefono: string | null
          created_at: string | null
          cuenta: string | null
          cuit: string | null
          direccion: string | null
          estado: string
          financiacion: string | null
          id: string
          local_facturacion_id: string | null
          maneja_stock: boolean
          nombre: string
          notas: string | null
          periodicidad_compra: string | null
          plazo_dias: number | null
          plazos_cuotas: number[] | null
          tiempo_entrega: string | null
          tipo: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          a_revisar?: boolean
          categoria?: string | null
          condiciones_pago?: string | null
          contacto_email?: string | null
          contacto_nombre?: string | null
          contacto_telefono?: string | null
          created_at?: string | null
          cuenta?: string | null
          cuit?: string | null
          direccion?: string | null
          estado?: string
          financiacion?: string | null
          id?: string
          local_facturacion_id?: string | null
          maneja_stock?: boolean
          nombre: string
          notas?: string | null
          periodicidad_compra?: string | null
          plazo_dias?: number | null
          plazos_cuotas?: number[] | null
          tiempo_entrega?: string | null
          tipo?: string
          updated_at?: string
        }
        Update: {
          a_revisar?: boolean
          categoria?: string | null
          condiciones_pago?: string | null
          contacto_email?: string | null
          contacto_nombre?: string | null
          contacto_telefono?: string | null
          created_at?: string | null
          cuenta?: string | null
          cuit?: string | null
          direccion?: string | null
          estado?: string
          financiacion?: string | null
          id?: string
          local_facturacion_id?: string | null
          maneja_stock?: boolean
          nombre?: string
          notas?: string | null
          periodicidad_compra?: string | null
          plazo_dias?: number | null
          plazos_cuotas?: number[] | null
          tiempo_entrega?: string | null
          tipo?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "proveedores_cuenta_fkey"
            columns: ["cuenta"]
            isOneToOne: false
            referencedRelation: "plan_cuentas"
            referencedColumns: ["codigo"]
          },
          {
            foreignKeyName: "proveedores_local_facturacion_id_fkey"
            columns: ["local_facturacion_id"]
            isOneToOne: false
            referencedRelation: "locales_facturacion"
            referencedColumns: ["id"]
          },
        ]
      }
      push_subscriptions: {
        Row: {
          auth: string
          created_at: string | null
          endpoint: string
          id: string
          p256dh: string
          user_id: string
        }
        Insert: {
          auth: string
          created_at?: string | null
          endpoint: string
          id?: string
          p256dh: string
          user_id: string
        }
        Update: {
          auth?: string
          created_at?: string | null
          endpoint?: string
          id?: string
          p256dh?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "push_subscriptions_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      razones_sociales: {
        Row: {
          activo: boolean
          condicion_iva: string
          created_at: string
          cuit: string | null
          id: string
          nombre: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          activo?: boolean
          condicion_iva?: string
          created_at?: string
          cuit?: string | null
          id?: string
          nombre: string
          updated_at?: string
        }
        Update: {
          activo?: boolean
          condicion_iva?: string
          created_at?: string
          cuit?: string | null
          id?: string
          nombre?: string
          updated_at?: string
        }
        Relationships: []
      }
      rol_areas: {
        Row: {
          area: string
          rol_key: string
        }
        Insert: {
          area: string
          rol_key: string
        }
        Update: {
          area?: string
          rol_key?: string
        }
        Relationships: [
          {
            foreignKeyName: "rol_areas_rol_key_fkey"
            columns: ["rol_key"]
            isOneToOne: false
            referencedRelation: "roles"
            referencedColumns: ["key"]
          },
        ]
      }
      rol_permisos: {
        Row: {
          permiso: string
          rol_key: string
        }
        Insert: {
          permiso: string
          rol_key: string
        }
        Update: {
          permiso?: string
          rol_key?: string
        }
        Relationships: [
          {
            foreignKeyName: "rol_permisos_permiso_fkey"
            columns: ["permiso"]
            isOneToOne: false
            referencedRelation: "permisos_catalogo"
            referencedColumns: ["clave"]
          },
          {
            foreignKeyName: "rol_permisos_rol_key_fkey"
            columns: ["rol_key"]
            isOneToOne: false
            referencedRelation: "roles"
            referencedColumns: ["key"]
          },
        ]
      }
      roles: {
        Row: {
          color: string
          created_at: string | null
          es_sistema: boolean
          key: string
          nombre: string
        }
        Insert: {
          color?: string
          created_at?: string | null
          es_sistema?: boolean
          key: string
          nombre: string
        }
        Update: {
          color?: string
          created_at?: string | null
          es_sistema?: boolean
          key?: string
          nombre?: string
        }
        Relationships: []
      }
      supervision_bloques: {
        Row: {
          activo: boolean
          id: string
          orden: number
          referencia: string
          tipos: string[]
          titulo: string
        }
        Insert: {
          activo?: boolean
          id: string
          orden?: number
          referencia?: string
          tipos?: string[]
          titulo: string
        }
        Update: {
          activo?: boolean
          id?: string
          orden?: number
          referencia?: string
          tipos?: string[]
          titulo?: string
        }
        Relationships: []
      }
      supervision_equipos: {
        Row: {
          codigo_interno: string | null
          creado_por: string | null
          created_at: string
          fecha_entrega: string | null
          id: string
          lugar_id: string | null
          marca_modelo: string
          modalidad: string
          nro_lote: string | null
          nro_serie: string | null
          observaciones: string
          situacion: string
          tipo: string
          updated_at: string
        }
        Insert: {
          codigo_interno?: string | null
          creado_por?: string | null
          created_at?: string
          fecha_entrega?: string | null
          id?: string
          lugar_id?: string | null
          marca_modelo?: string
          modalidad?: string
          nro_lote?: string | null
          nro_serie?: string | null
          observaciones?: string
          situacion?: string
          tipo: string
          updated_at?: string
        }
        Update: {
          codigo_interno?: string | null
          creado_por?: string | null
          created_at?: string
          fecha_entrega?: string | null
          id?: string
          lugar_id?: string | null
          marca_modelo?: string
          modalidad?: string
          nro_lote?: string | null
          nro_serie?: string | null
          observaciones?: string
          situacion?: string
          tipo?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "supervision_equipos_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "supervision_equipos_lugar_id_fkey"
            columns: ["lugar_id"]
            isOneToOne: false
            referencedRelation: "supervision_lugares"
            referencedColumns: ["id"]
          },
        ]
      }
      supervision_equipos_movimientos: {
        Row: {
          creado_por: string | null
          created_at: string
          equipo_id: string
          fecha: string
          id: string
          lugar_destino: string | null
          lugar_origen: string | null
          nota: string
          responsable: string | null
          tipo: string
        }
        Insert: {
          creado_por?: string | null
          created_at?: string
          equipo_id: string
          fecha?: string
          id?: string
          lugar_destino?: string | null
          lugar_origen?: string | null
          nota?: string
          responsable?: string | null
          tipo: string
        }
        Update: {
          creado_por?: string | null
          created_at?: string
          equipo_id?: string
          fecha?: string
          id?: string
          lugar_destino?: string | null
          lugar_origen?: string | null
          nota?: string
          responsable?: string | null
          tipo?: string
        }
        Relationships: [
          {
            foreignKeyName: "supervision_equipos_movimientos_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "supervision_equipos_movimientos_equipo_id_fkey"
            columns: ["equipo_id"]
            isOneToOne: false
            referencedRelation: "supervision_equipos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "supervision_equipos_movimientos_lugar_destino_fkey"
            columns: ["lugar_destino"]
            isOneToOne: false
            referencedRelation: "supervision_lugares"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "supervision_equipos_movimientos_lugar_origen_fkey"
            columns: ["lugar_origen"]
            isOneToOne: false
            referencedRelation: "supervision_lugares"
            referencedColumns: ["id"]
          },
        ]
      }
      supervision_items: {
        Row: {
          activo: boolean
          bloque_id: string
          con_monto: boolean
          condicion: string | null
          id: string
          orden: number
          parametro: string | null
          texto: string
        }
        Insert: {
          activo?: boolean
          bloque_id: string
          con_monto?: boolean
          condicion?: string | null
          id: string
          orden?: number
          parametro?: string | null
          texto: string
        }
        Update: {
          activo?: boolean
          bloque_id?: string
          con_monto?: boolean
          condicion?: string | null
          id?: string
          orden?: number
          parametro?: string | null
          texto?: string
        }
        Relationships: [
          {
            foreignKeyName: "supervision_items_bloque_id_fkey"
            columns: ["bloque_id"]
            isOneToOne: false
            referencedRelation: "supervision_bloques"
            referencedColumns: ["id"]
          },
        ]
      }
      supervision_lugares: {
        Row: {
          activo: boolean
          atributos: Json
          encargado: string | null
          id: string
          local_config_id: string | null
          nombre: string
          orden: number
          tipo: string
          zona: string | null
        }
        Insert: {
          activo?: boolean
          atributos?: Json
          encargado?: string | null
          id: string
          local_config_id?: string | null
          nombre: string
          orden?: number
          tipo?: string
          zona?: string | null
        }
        Update: {
          activo?: boolean
          atributos?: Json
          encargado?: string | null
          id?: string
          local_config_id?: string | null
          nombre?: string
          orden?: number
          tipo?: string
          zona?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "supervision_lugares_local_config_id_fkey"
            columns: ["local_config_id"]
            isOneToOne: false
            referencedRelation: "locales_config"
            referencedColumns: ["id"]
          },
        ]
      }
      supervision_parametros: {
        Row: {
          clave: string
          descripcion: string
          updated_at: string
          valor: Json
        }
        Insert: {
          clave: string
          descripcion?: string
          updated_at?: string
          valor: Json
        }
        Update: {
          clave?: string
          descripcion?: string
          updated_at?: string
          valor?: Json
        }
        Relationships: []
      }
      supervision_requerimientos: {
        Row: {
          categoria: string
          creado_por: string | null
          created_at: string
          descripcion: string
          estado: string
          id: string
          lugar_id: string
          prioridad: string
          responsable: string | null
          respuesta: string
          resuelto_at: string | null
          updated_at: string
          visita_id: string | null
        }
        Insert: {
          categoria?: string
          creado_por?: string | null
          created_at?: string
          descripcion: string
          estado?: string
          id?: string
          lugar_id: string
          prioridad?: string
          responsable?: string | null
          respuesta?: string
          resuelto_at?: string | null
          updated_at?: string
          visita_id?: string | null
        }
        Update: {
          categoria?: string
          creado_por?: string | null
          created_at?: string
          descripcion?: string
          estado?: string
          id?: string
          lugar_id?: string
          prioridad?: string
          responsable?: string | null
          respuesta?: string
          resuelto_at?: string | null
          updated_at?: string
          visita_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "supervision_requerimientos_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "supervision_requerimientos_lugar_id_fkey"
            columns: ["lugar_id"]
            isOneToOne: false
            referencedRelation: "supervision_lugares"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "supervision_requerimientos_visita_id_fkey"
            columns: ["visita_id"]
            isOneToOne: false
            referencedRelation: "supervision_visitas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "supervision_requerimientos_visita_id_fkey"
            columns: ["visita_id"]
            isOneToOne: false
            referencedRelation: "supervision_visitas_items"
            referencedColumns: ["visita_id"]
          },
        ]
      }
      supervision_visitas: {
        Row: {
          anterior_fecha: string | null
          anterior_id: string | null
          cierre: string | null
          control_equipos: Json
          creado_por: string | null
          created_at: string
          encargado: string | null
          estado: string
          fecha: string
          id: string
          items_visibles: string[] | null
          lugar_id: string
          obs_general: string
          obs_previas: Json
          pendientes_previos: string[]
          recomendaciones: string
          respuestas: Json
          resumen: Json | null
          supervisor_nombre: string
          updated_at: string
        }
        Insert: {
          anterior_fecha?: string | null
          anterior_id?: string | null
          cierre?: string | null
          control_equipos?: Json
          creado_por?: string | null
          created_at?: string
          encargado?: string | null
          estado?: string
          fecha?: string
          id?: string
          items_visibles?: string[] | null
          lugar_id: string
          obs_general?: string
          obs_previas?: Json
          pendientes_previos?: string[]
          recomendaciones?: string
          respuestas?: Json
          resumen?: Json | null
          supervisor_nombre: string
          updated_at?: string
        }
        Update: {
          anterior_fecha?: string | null
          anterior_id?: string | null
          cierre?: string | null
          control_equipos?: Json
          creado_por?: string | null
          created_at?: string
          encargado?: string | null
          estado?: string
          fecha?: string
          id?: string
          items_visibles?: string[] | null
          lugar_id?: string
          obs_general?: string
          obs_previas?: Json
          pendientes_previos?: string[]
          recomendaciones?: string
          respuestas?: Json
          resumen?: Json | null
          supervisor_nombre?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "supervision_visitas_anterior_id_fkey"
            columns: ["anterior_id"]
            isOneToOne: false
            referencedRelation: "supervision_visitas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "supervision_visitas_anterior_id_fkey"
            columns: ["anterior_id"]
            isOneToOne: false
            referencedRelation: "supervision_visitas_items"
            referencedColumns: ["visita_id"]
          },
          {
            foreignKeyName: "supervision_visitas_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "supervision_visitas_lugar_id_fkey"
            columns: ["lugar_id"]
            isOneToOne: false
            referencedRelation: "supervision_lugares"
            referencedColumns: ["id"]
          },
        ]
      }
      tablero_comportamiento: {
        Row: {
          agrupacion: string
          comportamiento: string
          orden: number
          tablero: string
        }
        Insert: {
          agrupacion: string
          comportamiento: string
          orden?: number
          tablero: string
        }
        Update: {
          agrupacion?: string
          comportamiento?: string
          orden?: number
          tablero?: string
        }
        Relationships: []
      }
      tarea_adjuntos: {
        Row: {
          autor_id: string | null
          created_at: string | null
          id: string
          nombre: string
          size_bytes: number | null
          storage_path: string
          tarea_id: string
        }
        Insert: {
          autor_id?: string | null
          created_at?: string | null
          id?: string
          nombre: string
          size_bytes?: number | null
          storage_path: string
          tarea_id: string
        }
        Update: {
          autor_id?: string | null
          created_at?: string | null
          id?: string
          nombre?: string
          size_bytes?: number | null
          storage_path?: string
          tarea_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "tarea_adjuntos_autor_id_fkey"
            columns: ["autor_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "tarea_adjuntos_tarea_id_fkey"
            columns: ["tarea_id"]
            isOneToOne: false
            referencedRelation: "tareas"
            referencedColumns: ["id"]
          },
        ]
      }
      tarea_comentarios: {
        Row: {
          autor_id: string | null
          created_at: string | null
          id: string
          tarea_id: string
          texto: string
        }
        Insert: {
          autor_id?: string | null
          created_at?: string | null
          id?: string
          tarea_id: string
          texto: string
        }
        Update: {
          autor_id?: string | null
          created_at?: string | null
          id?: string
          tarea_id?: string
          texto?: string
        }
        Relationships: [
          {
            foreignKeyName: "tarea_comentarios_autor_id_fkey"
            columns: ["autor_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "tarea_comentarios_tarea_id_fkey"
            columns: ["tarea_id"]
            isOneToOne: false
            referencedRelation: "tareas"
            referencedColumns: ["id"]
          },
        ]
      }
      tarea_historial: {
        Row: {
          autor_id: string | null
          campo: string
          created_at: string | null
          id: string
          tarea_id: string
          valor_anterior: string | null
          valor_nuevo: string | null
        }
        Insert: {
          autor_id?: string | null
          campo: string
          created_at?: string | null
          id?: string
          tarea_id: string
          valor_anterior?: string | null
          valor_nuevo?: string | null
        }
        Update: {
          autor_id?: string | null
          campo?: string
          created_at?: string | null
          id?: string
          tarea_id?: string
          valor_anterior?: string | null
          valor_nuevo?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "tarea_historial_autor_id_fkey"
            columns: ["autor_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "tarea_historial_tarea_id_fkey"
            columns: ["tarea_id"]
            isOneToOne: false
            referencedRelation: "tareas"
            referencedColumns: ["id"]
          },
        ]
      }
      tarea_subtareas: {
        Row: {
          completada: boolean | null
          created_at: string | null
          fecha: string | null
          id: string
          orden: number | null
          tarea_id: string
          texto: string
          turno: string
        }
        Insert: {
          completada?: boolean | null
          created_at?: string | null
          fecha?: string | null
          id?: string
          orden?: number | null
          tarea_id: string
          texto: string
          turno?: string
        }
        Update: {
          completada?: boolean | null
          created_at?: string | null
          fecha?: string | null
          id?: string
          orden?: number | null
          tarea_id?: string
          texto?: string
          turno?: string
        }
        Relationships: [
          {
            foreignKeyName: "tarea_subtareas_tarea_id_fkey"
            columns: ["tarea_id"]
            isOneToOne: false
            referencedRelation: "tareas"
            referencedColumns: ["id"]
          },
        ]
      }
      tareas: {
        Row: {
          asignado_a: string[] | null
          colabora_area: string | null
          colabora_persona_id: string | null
          colabora_tipo: string | null
          creado_por: string | null
          created_at: string | null
          descripcion: string | null
          estado: string | null
          fecha_limite: string | null
          id: string
          prioridad: string | null
          recordatorio_enviado_at: string | null
          titulo: string
          turno: string
          updated_at: string | null
        }
        Insert: {
          asignado_a?: string[] | null
          colabora_area?: string | null
          colabora_persona_id?: string | null
          colabora_tipo?: string | null
          creado_por?: string | null
          created_at?: string | null
          descripcion?: string | null
          estado?: string | null
          fecha_limite?: string | null
          id?: string
          prioridad?: string | null
          recordatorio_enviado_at?: string | null
          titulo: string
          turno?: string
          updated_at?: string | null
        }
        Update: {
          asignado_a?: string[] | null
          colabora_area?: string | null
          colabora_persona_id?: string | null
          colabora_tipo?: string | null
          creado_por?: string | null
          created_at?: string | null
          descripcion?: string | null
          estado?: string | null
          fecha_limite?: string | null
          id?: string
          prioridad?: string | null
          recordatorio_enviado_at?: string | null
          titulo?: string
          turno?: string
          updated_at?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "tareas_colabora_persona_id_fkey"
            columns: ["colabora_persona_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "tareas_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      tarjeta_cuotas: {
        Row: {
          created_at: string
          id: string
          importe: number
          mes: string
          movimiento_id: string | null
          nro: number
          pago_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          importe: number
          mes: string
          movimiento_id?: string | null
          nro: number
          pago_id: string
        }
        Update: {
          created_at?: string
          id?: string
          importe?: number
          mes?: string
          movimiento_id?: string | null
          nro?: number
          pago_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "tarjeta_cuotas_movimiento_id_fkey"
            columns: ["movimiento_id"]
            isOneToOne: false
            referencedRelation: "movimientos_cuentas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "tarjeta_cuotas_pago_id_fkey"
            columns: ["pago_id"]
            isOneToOne: false
            referencedRelation: "pagos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "tarjeta_cuotas_pago_id_fkey"
            columns: ["pago_id"]
            isOneToOne: false
            referencedRelation: "v_gastos_pagos"
            referencedColumns: ["id"]
          },
        ]
      }
      ventas_posberry: {
        Row: {
          archivo_origen: string | null
          cantidad: number
          created_at: string | null
          fecha: string
          id: string
          id_externo: string | null
          importe: number | null
          local_id: string | null
          local_nombre: string | null
          producto_nombre: string
        }
        Insert: {
          archivo_origen?: string | null
          cantidad: number
          created_at?: string | null
          fecha: string
          id?: string
          id_externo?: string | null
          importe?: number | null
          local_id?: string | null
          local_nombre?: string | null
          producto_nombre: string
        }
        Update: {
          archivo_origen?: string | null
          cantidad?: number
          created_at?: string | null
          fecha?: string
          id?: string
          id_externo?: string | null
          importe?: number | null
          local_id?: string | null
          local_nombre?: string | null
          producto_nombre?: string
        }
        Relationships: [
          {
            foreignKeyName: "ventas_posberry_local_id_fkey"
            columns: ["local_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
    }
    Views: {
      supervision_visitas_items: {
        Row: {
          bloque: string | null
          cumplimiento_pct: number | null
          encargado: string | null
          estado: string | null
          fecha: string | null
          item: string | null
          item_id: string | null
          lugar: string | null
          lugar_id: string | null
          monto: number | null
          observacion: string | null
          resultado: string | null
          supervisor: string | null
          tipo: string | null
          visita_id: string | null
        }
        Relationships: [
          {
            foreignKeyName: "supervision_visitas_lugar_id_fkey"
            columns: ["lugar_id"]
            isOneToOne: false
            referencedRelation: "supervision_lugares"
            referencedColumns: ["id"]
          },
        ]
      }
      v_cheques: {
        Row: {
          anulado_motivo: string | null
          banco: string | null
          cliente_nombre: string | null
          cobro_fecha: string | null
          cobro_id: string | null
          created_at: string | null
          cuenta_id: string | null
          cuenta_nombre: string | null
          cuit_librador: string | null
          debito_fecha: string | null
          deposito_cuenta_id: string | null
          deposito_cuenta_nombre: string | null
          deposito_fecha: string | null
          estado: string | null
          fecha_cobro: string | null
          fecha_emision: string | null
          id: string | null
          importe: number | null
          librador: string | null
          nota: string | null
          numero: string | null
          pago_anulado_en: string | null
          pago_fecha: string | null
          pago_id: string | null
          proveedor_id: string | null
          proveedor_nombre: string | null
          rechazo_fecha: string | null
          rechazo_motivo: string | null
          registrado_por: string | null
          registrado_por_nombre: string | null
          revertido: number | null
          tipo: string | null
          updated_at: string | null
        }
        ComputedFields: never
        Relationships: [
          {
            foreignKeyName: "cheques_cobro_fk"
            columns: ["cobro_id"]
            isOneToOne: false
            referencedRelation: "cobros"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cheques_cuenta_id_fkey"
            columns: ["cuenta_id"]
            isOneToOne: false
            referencedRelation: "cajas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cheques_deposito_cuenta_id_fkey"
            columns: ["deposito_cuenta_id"]
            isOneToOne: false
            referencedRelation: "cajas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cheques_pago_id_fkey"
            columns: ["pago_id"]
            isOneToOne: false
            referencedRelation: "pagos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cheques_pago_id_fkey"
            columns: ["pago_id"]
            isOneToOne: false
            referencedRelation: "v_gastos_pagos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "pagos_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
        ]
      }
      v_clientes_cc: {
        Row: {
          a_cuenta: number | null
          activo: boolean | null
          codigo: string | null
          con_aviso: number | null
          condicion_iva: string | null
          credito: boolean | null
          cuit: string | null
          d0_15: number | null
          d16_30: number | null
          d31_60: number | null
          d61: number | null
          de_posberry: boolean | null
          es_sucursal: boolean | null
          facturas_pendientes: number | null
          id: string | null
          limite_credito: number | null
          mas_vieja: string | null
          nombre: string | null
          pendiente: number | null
          saldo: number | null
          ultima_factura: string | null
          ultimo_cobro: string | null
        }
        ComputedFields: never
        Relationships: []
      }
      v_compras_conteos_historial: {
        Row: {
          cerrado_en: string | null
          cerrado_por_nombre: string | null
          definicion_dia_semana: number | null
          definicion_icono: string | null
          definicion_id: string | null
          definicion_nombre: string | null
          diferencias_pendientes: number | null
          diferencias_resueltas: number | null
          estado: string | null
          fecha: string | null
          fuera_de_dia: boolean | null
          id: string | null
          masas_proyectadas: number | null
          motivo_fuera_de_dia: string | null
          semana_desde: string | null
          semana_hasta: string | null
          solicitud_estado: string | null
          solicitud_id: string | null
        }
        Relationships: []
      }
      v_compras_devoluciones: {
        Row: {
          anulada_en: string | null
          anulada_motivo: string | null
          anulada_por_nombre: string | null
          codigo: string | null
          corrige_precio: boolean | null
          creado_por_nombre: string | null
          created_at: string | null
          devuelve_mercaderia: boolean | null
          espera_nota_credito: boolean | null
          estado: string | null
          factura_id: string | null
          factura_numero: string | null
          id: string | null
          lineas: Json | null
          motivo_id: string | null
          motivo_nombre: string | null
          nc_estado: string | null
          nc_fecha: string | null
          nc_gasto: string | null
          nc_gasto_descontado: number | null
          nc_numero: string | null
          nc_total: number | null
          nota: string | null
          nota_credito_id: string | null
          pedido_id: string | null
          pedido_numero: number | null
          proveedor_id: string | null
          proveedor_nombre: string | null
          repone: boolean | null
          secuencia: number | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_devoluciones_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devoluciones_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devoluciones_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_gastos"
            referencedColumns: ["factura_id"]
          },
          {
            foreignKeyName: "compras_devoluciones_motivo_id_fkey"
            columns: ["motivo_id"]
            isOneToOne: false
            referencedRelation: "compras_devolucion_motivos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devoluciones_nota_credito_id_fkey"
            columns: ["nota_credito_id"]
            isOneToOne: false
            referencedRelation: "compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devoluciones_nota_credito_id_fkey"
            columns: ["nota_credito_id"]
            isOneToOne: false
            referencedRelation: "v_compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_devoluciones_nota_credito_id_fkey"
            columns: ["nota_credito_id"]
            isOneToOne: false
            referencedRelation: "v_gastos"
            referencedColumns: ["factura_id"]
          },
          {
            foreignKeyName: "compras_devoluciones_pedido_id_fkey"
            columns: ["pedido_id"]
            isOneToOne: false
            referencedRelation: "compras_pedidos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_pedidos_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
        ]
      }
      v_compras_factura_diferencias: {
        Row: {
          acreditada: number | null
          cantidad_facturada: number | null
          cantidad_recibida: number | null
          clave: string | null
          contenido: number | null
          descripcion: string | null
          devolucion_codigo: string | null
          devolucion_id: string | null
          devuelta: number | null
          diferencia: number | null
          factura_id: string | null
          facturada_base: number | null
          facturada_base_real: boolean | null
          id: string | null
          item_id: string | null
          movimiento_id: string | null
          nota: string | null
          pedido_id: string | null
          pedido_item_id: string | null
          recibida_base: number | null
          recibida_base_real: boolean | null
          resolucion: string | null
          resuelto_en: string | null
          resuelto_por_nombre: string | null
          unidad: string | null
          unidad_base: string | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_factura_discrepancias_devolucion_id_fkey"
            columns: ["devolucion_id"]
            isOneToOne: false
            referencedRelation: "compras_devoluciones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_devolucion_id_fkey"
            columns: ["devolucion_id"]
            isOneToOne: false
            referencedRelation: "v_compras_devoluciones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_devolucion_id_fkey"
            columns: ["devolucion_id"]
            isOneToOne: false
            referencedRelation: "v_compras_facturas"
            referencedColumns: ["devolucion_id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_gastos"
            referencedColumns: ["factura_id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_movimiento_id_fkey"
            columns: ["movimiento_id"]
            isOneToOne: false
            referencedRelation: "compras_stock_movimientos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_movimiento_id_fkey"
            columns: ["movimiento_id"]
            isOneToOne: false
            referencedRelation: "v_compras_stock_movimientos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_pedido_item_id_fkey"
            columns: ["pedido_item_id"]
            isOneToOne: false
            referencedRelation: "compras_pedido_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_factura_discrepancias_pedido_item_id_fkey"
            columns: ["pedido_item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_pedido_pendiente"
            referencedColumns: ["pedido_item_id"]
          },
          {
            foreignKeyName: "compras_facturas_pedido_id_fkey"
            columns: ["pedido_id"]
            isOneToOne: false
            referencedRelation: "compras_pedidos"
            referencedColumns: ["id"]
          },
        ]
      }
      v_compras_facturas: {
        Row: {
          anulada_en: string | null
          anulada_motivo: string | null
          anulada_por_nombre: string | null
          confirmada_en: string | null
          confirmada_por_nombre: string | null
          creado_por_nombre: string | null
          created_at: string | null
          devolucion_codigo: string | null
          devolucion_id: string | null
          diferencias_pendientes: number | null
          estado: string | null
          factura_origen_id: string | null
          factura_origen_numero: string | null
          fecha: string | null
          fecha_vencimiento: string | null
          gasto_descontado: number | null
          gasto_estado: string | null
          gasto_generado: boolean | null
          gasto_id: string | null
          gasto_local: string | null
          gasto_monto: number | null
          id: string | null
          iva: number | null
          mercaderia_llego: boolean | null
          nc_gasto: string | null
          notas_credito_total: number | null
          numero: string | null
          numero_normalizado: string | null
          observaciones: string | null
          pedido_estado_recepcion: string | null
          pedido_id: string | null
          pedido_numero: number | null
          proveedor_id: string | null
          proveedor_nombre: string | null
          subtotal: number | null
          tipo_comprobante: string | null
          total: number | null
          total_papel: number | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_facturas_factura_origen_id_fkey"
            columns: ["factura_origen_id"]
            isOneToOne: false
            referencedRelation: "compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_facturas_factura_origen_id_fkey"
            columns: ["factura_origen_id"]
            isOneToOne: false
            referencedRelation: "v_compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_facturas_factura_origen_id_fkey"
            columns: ["factura_origen_id"]
            isOneToOne: false
            referencedRelation: "v_gastos"
            referencedColumns: ["factura_id"]
          },
          {
            foreignKeyName: "compras_facturas_pedido_id_fkey"
            columns: ["pedido_id"]
            isOneToOne: false
            referencedRelation: "compras_pedidos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_facturas_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
        ]
      }
      v_compras_insumo_documentos: {
        Row: {
          cantidad: number | null
          cantidad_base: number | null
          cargado_en: string | null
          codigo: string | null
          documento_id: string | null
          fecha: string | null
          item_id: string | null
          linea_id: string | null
          origen: string | null
          pedido_id: string | null
          pedido_numero: number | null
          precio_por: string | null
          precio_unitario: number | null
          proveedor_id: string | null
          proveedor_nombre: string | null
          subtotal: number | null
          tipo: string | null
          tipo_comprobante: string | null
        }
        Relationships: []
      }
      v_compras_insumos_resumen: {
        Row: {
          cobra_por_principal: string | null
          contenido: number | null
          conteos: number | null
          facturas: number | null
          item_id: string | null
          movimientos: number | null
          pedidos: number | null
          pedidos_abiertos: Json | null
          precio_ref_principal: number | null
          proveedor_principal_id: string | null
          puede_eliminar: boolean | null
          remitos: number | null
          solicitudes: number | null
          stock: number | null
          ultimo_precio: number | null
          ultimo_precio_factura_id: string | null
          ultimo_precio_fecha: string | null
          ultimo_precio_por: string | null
          ultimo_precio_proveedor_id: string | null
          ultimo_precio_unidad: string | null
          unidad_base: string | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_item_proveedores_proveedor_id_fkey"
            columns: ["proveedor_principal_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
        ]
      }
      v_compras_items: {
        Row: {
          cantidad_por_masa: number | null
          cantidad_por_unidad: number | null
          categoria_id: string | null
          created_at: string | null
          estado: string | null
          id: string | null
          nombre: string | null
          precio: number | null
          proveedor_principal_id: string | null
          proveedor_principal_nombre: string | null
          redondeo: string | null
          stock_minimo: number | null
          unidad: string | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_item_proveedores_proveedor_id_fkey"
            columns: ["proveedor_principal_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_items_categoria_id_fkey"
            columns: ["categoria_id"]
            isOneToOne: false
            referencedRelation: "compras_categorias"
            referencedColumns: ["id"]
          },
        ]
      }
      v_compras_pedido_eventos: {
        Row: {
          detalle: Json | null
          fecha: string | null
          id: string | null
          pedido_id: string | null
          persona: string | null
          persona_id: string | null
          tipo: string | null
        }
        Relationships: []
      }
      v_compras_pedido_pendiente: {
        Row: {
          cantidad: number | null
          cobra_por: string | null
          contenido: number | null
          descripcion: string | null
          devuelto: number | null
          devuelto_base: number | null
          devuelto_sin_repone: number | null
          excedente: number | null
          item_id: string | null
          orden: number | null
          pedido_id: string | null
          pedido_item_id: string | null
          pendiente: number | null
          recibido: number | null
          recibido_base: number | null
          recibido_base_completo: boolean | null
          remitos: number | null
          unidad: string | null
          unidad_base: string | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_pedido_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_pedido_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "compras_pedido_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_pedido_items_pedido_id_fkey"
            columns: ["pedido_id"]
            isOneToOne: false
            referencedRelation: "compras_pedidos"
            referencedColumns: ["id"]
          },
        ]
      }
      v_compras_pedidos_eliminados: {
        Row: {
          creado_en: string | null
          creado_por_nombre: string | null
          eliminado_en: string | null
          eliminado_por_nombre: string | null
          id: string | null
          lineas: Json | null
          motivo: string | null
          numero: number | null
          pedido_id: string | null
          proveedor_id: string | null
          proveedor_nombre: string | null
        }
        Relationships: []
      }
      v_compras_proveedor_insumos: {
        Row: {
          activo: boolean | null
          cobra_por: string | null
          codigo_proveedor: string | null
          contenido: number | null
          es_principal: boolean | null
          item_estado: string | null
          item_id: string | null
          item_nombre: string | null
          precio_ref: number | null
          proveedor_id: string | null
          ultima_factura_fecha: string | null
          ultima_factura_id: string | null
          ultimo_precio: number | null
          ultimo_precio_por: string | null
          unidad: string | null
          unidad_base: string | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_item_proveedores_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_item_proveedores_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "compras_item_proveedores_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_item_proveedores_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
        ]
      }
      v_compras_stock_actual: {
        Row: {
          actualizado_en: string | null
          actualizado_por: string | null
          actualizado_por_nombre: string | null
          cantidad: number | null
          item_id: string | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_stock_actual_actualizado_por_fkey"
            columns: ["actualizado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_actual_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: true
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_actual_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: true
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "compras_stock_actual_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: true
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
        ]
      }
      v_compras_stock_movimientos: {
        Row: {
          anula_movimiento_id: string | null
          cantidad_antes: number | null
          cantidad_despues: number | null
          conteo_id: string | null
          creado_por_nombre: string | null
          created_at: string | null
          delta: number | null
          discrepancia_id: string | null
          factura_id: string | null
          id: string | null
          item_id: string | null
          item_nombre: string | null
          motivo: string | null
          remito_codigo: string | null
          remito_id: string | null
          revertido: boolean | null
          tipo: string | null
        }
        Relationships: [
          {
            foreignKeyName: "compras_stock_movimientos_anula_movimiento_id_fkey"
            columns: ["anula_movimiento_id"]
            isOneToOne: false
            referencedRelation: "compras_stock_movimientos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_anula_movimiento_id_fkey"
            columns: ["anula_movimiento_id"]
            isOneToOne: false
            referencedRelation: "v_compras_stock_movimientos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_conteo_id_fkey"
            columns: ["conteo_id"]
            isOneToOne: false
            referencedRelation: "fabrica_conteos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_conteo_id_fkey"
            columns: ["conteo_id"]
            isOneToOne: false
            referencedRelation: "v_compras_conteos_historial"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_conteo_id_fkey"
            columns: ["conteo_id"]
            isOneToOne: false
            referencedRelation: "v_fabrica_conteo_diferencias"
            referencedColumns: ["superado_por_conteo_id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_discrepancia_id_fkey"
            columns: ["discrepancia_id"]
            isOneToOne: false
            referencedRelation: "compras_factura_discrepancias"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_discrepancia_id_fkey"
            columns: ["discrepancia_id"]
            isOneToOne: false
            referencedRelation: "v_compras_factura_diferencias"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_compras_facturas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_factura_id_fkey"
            columns: ["factura_id"]
            isOneToOne: false
            referencedRelation: "v_gastos"
            referencedColumns: ["factura_id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "compras_stock_movimientos_remito_id_fkey"
            columns: ["remito_id"]
            isOneToOne: false
            referencedRelation: "compras_remitos"
            referencedColumns: ["id"]
          },
        ]
      }
      v_cuentas_movimientos: {
        Row: {
          creado: string | null
          cuenta_id: string | null
          descripcion: string | null
          documento: string | null
          documento_id: string | null
          fecha: string | null
          importe: number | null
          orden_dia: number | null
          tipo: string | null
        }
        ComputedFields: never
        Relationships: []
      }
      v_fabrica_conteo_diferencias: {
        Row: {
          contado: number | null
          contado_en: string | null
          conteo_cerrado_en: string | null
          conteo_estado: string | null
          conteo_fecha: string | null
          conteo_id: string | null
          definicion_nombre: string | null
          diferencia: number | null
          diferencia_estado: string | null
          diferencia_mov_id: string | null
          diferencia_nota: string | null
          diferencia_resuelta_en: string | null
          diferencia_resuelta_por_nombre: string | null
          id: string | null
          item_id: string | null
          item_nombre: string | null
          movido_desde_cierre: number | null
          movido_mientras_contaba: number | null
          stock_hoy: number | null
          stock_teorico: number | null
          superado_por: string | null
          superado_por_conteo_id: string | null
          unidad: string | null
        }
        Relationships: [
          {
            foreignKeyName: "fabrica_conteo_items_conteo_id_fkey"
            columns: ["conteo_id"]
            isOneToOne: false
            referencedRelation: "fabrica_conteos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_conteo_items_conteo_id_fkey"
            columns: ["conteo_id"]
            isOneToOne: false
            referencedRelation: "v_compras_conteos_historial"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_conteo_items_conteo_id_fkey"
            columns: ["conteo_id"]
            isOneToOne: false
            referencedRelation: "v_fabrica_conteo_diferencias"
            referencedColumns: ["superado_por_conteo_id"]
          },
          {
            foreignKeyName: "fabrica_conteo_items_diferencia_mov_id_fkey"
            columns: ["diferencia_mov_id"]
            isOneToOne: false
            referencedRelation: "compras_stock_movimientos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_conteo_items_diferencia_mov_id_fkey"
            columns: ["diferencia_mov_id"]
            isOneToOne: false
            referencedRelation: "v_compras_stock_movimientos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_conteo_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "compras_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fabrica_conteo_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_insumos_resumen"
            referencedColumns: ["item_id"]
          },
          {
            foreignKeyName: "fabrica_conteo_items_item_id_fkey"
            columns: ["item_id"]
            isOneToOne: false
            referencedRelation: "v_compras_items"
            referencedColumns: ["id"]
          },
        ]
      }
      v_facturas_venta: {
        Row: {
          anulada: boolean | null
          anulada_en: string | null
          aplicado: number | null
          aviso: string | null
          cae: string | null
          cliente: string | null
          cliente_id: string | null
          cobrado_posberry: number | null
          contado: boolean | null
          dias: number | null
          es_nc: boolean | null
          fecha: string | null
          fecha_hora: string | null
          id: string | null
          impuestos: number | null
          nc_de: string | null
          nc_ref_numero: number | null
          nc_ref_tipo: string | null
          neto: number | null
          numero: number | null
          origen: string | null
          pendiente: number | null
          posberry_id: string | null
          punto_venta: number | null
          saldo_posberry: number | null
          tipo: string | null
          total: number | null
        }
        ComputedFields: never
        Relationships: [
          {
            foreignKeyName: "facturas_venta_cliente_id_fkey"
            columns: ["cliente_id"]
            isOneToOne: false
            referencedRelation: "clientes"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "facturas_venta_cliente_id_fkey"
            columns: ["cliente_id"]
            isOneToOne: false
            referencedRelation: "v_clientes_cc"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "facturas_venta_nc_de_fkey"
            columns: ["nc_de"]
            isOneToOne: false
            referencedRelation: "facturas_venta"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "facturas_venta_nc_de_fkey"
            columns: ["nc_de"]
            isOneToOne: false
            referencedRelation: "v_facturas_venta"
            referencedColumns: ["id"]
          },
        ]
      }
      v_gastos: {
        Row: {
          a_confirmar: boolean | null
          adjuntos: number | null
          caja: string | null
          categoria: string | null
          comprobante_url: string | null
          creado_por_nombre: string | null
          created_at: string | null
          cuenta: string | null
          cuenta_automatica: boolean | null
          cuenta_nombre: string | null
          estado: string | null
          factura_id: string | null
          factura_numero: string | null
          factura_pedido_numero: number | null
          fecha: string | null
          fecha_pago: string | null
          fecha_vencimiento: string | null
          forma_pago: string | null
          fudo_categoria: string | null
          fudo_descripcion: string | null
          fudo_estado: string | null
          fudo_id: string | null
          fudo_proveedor: string | null
          fudo_revisar: boolean | null
          fudo_sincronizado_en: string | null
          id: string | null
          local: string | null
          monto: number | null
          observaciones: string | null
          origen: string | null
          pagado: number | null
          pagado_por_nombre: string | null
          pagos: number | null
          periodo: string | null
          proveedor_id: string | null
          proveedor_nombre: string | null
          recurrente_id: string | null
          rubro: string | null
          saldo: number | null
          ultimo_pago_forma: string | null
          uso_gastos: string | null
          vencido: boolean | null
          anulado_en: string | null
          anulado_motivo: string | null
          anulado_por_nombre: string | null
          comprobante_motivo: string | null
          comprobante_numero: string | null
          comprobante_tipo: string | null
          costo: number | null
          en_espera: boolean | null
          fudo_espera: Json | null
          iva_10_5: number | null
          iva_21: number | null
          iva_27: number | null
          neto: number | null
          otros_impuestos: number | null
          percep_iibb: number | null
          percep_iva: number | null
          reparto: Json | null
          revisar_cuenta: boolean | null
          signo: number | null
          sin_proveedor_motivo: string | null
          vencimientos: Json | null
        }
        Relationships: [
          {
            foreignKeyName: "gastos_cuenta_fkey"
            columns: ["cuenta"]
            isOneToOne: false
            referencedRelation: "plan_cuentas"
            referencedColumns: ["codigo"]
          },
          {
            foreignKeyName: "gastos_local_fkey"
            columns: ["local"]
            isOneToOne: false
            referencedRelation: "locales_config"
            referencedColumns: ["sucursal"]
          },
          {
            foreignKeyName: "gastos_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_recurrente_fkey"
            columns: ["recurrente_id"]
            isOneToOne: false
            referencedRelation: "gastos_recurrentes"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_recurrente_fkey"
            columns: ["recurrente_id"]
            isOneToOne: false
            referencedRelation: "v_gastos_recurrentes"
            referencedColumns: ["id"]
          },
        ]
      }
      v_gastos_todos: {
        Row: {
          a_confirmar: boolean | null
          adjuntos: number | null
          anulado_en: string | null
          anulado_motivo: string | null
          anulado_por_nombre: string | null
          caja: string | null
          categoria: string | null
          comprobante_motivo: string | null
          comprobante_numero: string | null
          comprobante_tipo: string | null
          comprobante_url: string | null
          costo: number | null
          creado_por_nombre: string | null
          created_at: string | null
          cuenta: string | null
          cuenta_automatica: boolean | null
          cuenta_nombre: string | null
          en_espera: boolean | null
          estado: string | null
          factura_id: string | null
          factura_numero: string | null
          factura_pedido_numero: number | null
          fecha: string | null
          fecha_pago: string | null
          fecha_vencimiento: string | null
          forma_pago: string | null
          fudo_categoria: string | null
          fudo_descripcion: string | null
          fudo_espera: Json | null
          fudo_estado: string | null
          fudo_id: string | null
          fudo_proveedor: string | null
          fudo_revisar: boolean | null
          fudo_sincronizado_en: string | null
          id: string | null
          iva_10_5: number | null
          iva_21: number | null
          iva_27: number | null
          local: string | null
          monto: number | null
          neto: number | null
          observaciones: string | null
          origen: string | null
          otros_impuestos: number | null
          pagado: number | null
          pagado_por_nombre: string | null
          pagos: number | null
          percep_iibb: number | null
          percep_iva: number | null
          periodo: string | null
          proveedor_id: string | null
          proveedor_nombre: string | null
          recurrente_id: string | null
          reparto: Json | null
          revisar_cuenta: boolean | null
          rubro: string | null
          saldo: number | null
          signo: number | null
          sin_proveedor_motivo: string | null
          ultimo_pago_forma: string | null
          uso_gastos: string | null
          vencido: boolean | null
          vencimientos: Json | null
        }
        Relationships: [
          {
            foreignKeyName: "gastos_cuenta_fkey"
            columns: ["cuenta"]
            isOneToOne: false
            referencedRelation: "plan_cuentas"
            referencedColumns: ["codigo"]
          },
          {
            foreignKeyName: "gastos_local_fkey"
            columns: ["local"]
            isOneToOne: false
            referencedRelation: "locales_config"
            referencedColumns: ["sucursal"]
          },
          {
            foreignKeyName: "gastos_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_recurrente_fkey"
            columns: ["recurrente_id"]
            isOneToOne: false
            referencedRelation: "gastos_recurrentes"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_recurrente_fkey"
            columns: ["recurrente_id"]
            isOneToOne: false
            referencedRelation: "v_gastos_recurrentes"
            referencedColumns: ["id"]
          },
        ]
      }
      v_gastos_costo_unidad: {
        Row: {
          categoria: string | null
          costo: number | null
          cuenta: string | null
          fecha: string | null
          gasto_id: string | null
          periodo: string | null
          unidad: string | null
          uso_gastos: string | null
        }
        Relationships: []
      }
      v_gastos_pagos: {
        Row: {
          anulado_en: string | null
          anulado_motivo: string | null
          anulado_por: string | null
          anulado_por_nombre: string | null
          aplicacion_id: string | null
          caja: string | null
          cheque_id: string | null
          cheque_numero: string | null
          cheque_rechazo_fecha: string | null
          cheque_rechazo_motivo: string | null
          comprobante_url: string | null
          created_at: string | null
          cuenta_id: string | null
          fecha: string | null
          forma_pago: string | null
          fudo_payment_id: string | null
          gasto_id: string | null
          id: string | null
          monto: number | null
          nota: string | null
          origen: string | null
          pago_cheques: string | null
          pago_cuotas: Json | null
          pago_gastos: number | null
          pago_importe: number | null
          registrado_por: string | null
          registrado_por_nombre: string | null
        }
        ComputedFields: never
        Relationships: [
          {
            foreignKeyName: "gastos_pagos_cheque_fk"
            columns: ["cheque_id"]
            isOneToOne: false
            referencedRelation: "cheques"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_pagos_cheque_fk"
            columns: ["cheque_id"]
            isOneToOne: false
            referencedRelation: "v_cheques"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_pagos_gasto_id_fkey"
            columns: ["gasto_id"]
            isOneToOne: false
            referencedRelation: "gastos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_pagos_gasto_id_fkey"
            columns: ["gasto_id"]
            isOneToOne: false
            referencedRelation: "v_gastos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_pagos_gasto_id_fkey"
            columns: ["gasto_id"]
            isOneToOne: false
            referencedRelation: "v_gastos_costo_unidad"
            referencedColumns: ["gasto_id"]
          },
          {
            foreignKeyName: "pagos_cuenta_id_fkey"
            columns: ["cuenta_id"]
            isOneToOne: false
            referencedRelation: "cajas"
            referencedColumns: ["id"]
          },
        ]
      }
      v_gastos_recurrentes: {
        Row: {
          activo: boolean | null
          creado_por: string | null
          created_at: string | null
          cuenta: string | null
          cuenta_nombre: string | null
          desde: string | null
          dia_del_mes: number | null
          dias_para_vencer: number | null
          forma_pago: string | null
          generados: number | null
          hasta: string | null
          id: string | null
          local: string | null
          monto: number | null
          monto_variable: boolean | null
          nombre: string | null
          observaciones: string | null
          proveedor_id: string | null
          proveedor_nombre: string | null
          proximo: string | null
          ultimo_monto: number | null
          ultimo_periodo: string | null
          updated_at: string | null
          vence_dia: number | null
          vence_mes_siguiente: boolean | null
        }
        Relationships: [
          {
            foreignKeyName: "gastos_recurrentes_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gastos_recurrentes_cuenta_fkey"
            columns: ["cuenta"]
            isOneToOne: false
            referencedRelation: "plan_cuentas"
            referencedColumns: ["codigo"]
          },
          {
            foreignKeyName: "gastos_recurrentes_local_fkey"
            columns: ["local"]
            isOneToOne: false
            referencedRelation: "locales_config"
            referencedColumns: ["sucursal"]
          },
          {
            foreignKeyName: "gastos_recurrentes_proveedor_id_fkey"
            columns: ["proveedor_id"]
            isOneToOne: false
            referencedRelation: "proveedores"
            referencedColumns: ["id"]
          },
        ]
      }
    }
    Functions: {
      _acceso_json: { Args: { p_persona: string }; Returns: Json }
      _clientes_cc_ver: { Args: Record<PropertyKey, never>; Returns: boolean }
      _gastos_fudo_pagado_a_otro: {
        Args: { p_gasto_id: string; p_proveedor_id: string }
        Returns: boolean
      }
      _gastos_fudo_proveedores_aplicar: {
        Args: { p_etiqueta?: string }
        Returns: number
      }
      _tesoreria_ver: { Args: Record<PropertyKey, never>; Returns: boolean }
      _cliente_local_sugerido: { Args: { p_nombre: string }; Returns: string }
      _cobros_aplicar: {
        Args: { p_aplicaciones: Json; p_cobro: string }
        Returns: undefined
      }
      _compras_anular_nc_de_devolucion: {
        Args: {
          p_dev: Database["public"]["Tables"]["compras_devoluciones"]["Row"]
          p_motivo: string
        }
        Returns: Json
      }
      _compras_avisos_candidatos: {
        Args: { p_pedido_id: string; p_tipos: string[] }
        Returns: {
          cantidad: number
          codigo: string
          dias: number
          entidad_id: string
          huella: string
          insumo_nombre: string
          minimo: number
          numero: number
          pedido_id: string
          pendientes: number
          proveedor_nombre: string
          tipo: string
          unidad: string
        }[]
      }
      _compras_cant_txt: { Args: { p: number }; Returns: string }
      _compras_cobra_por: {
        Args: { p_item: string; p_prov: string }
        Returns: string
      }
      _compras_codigo_devolucion: {
        Args: { p_numero: number; p_secuencia: number }
        Returns: string
      }
      _compras_config_bool: {
        Args: { p_clave: string; p_default: boolean }
        Returns: boolean
      }
      _compras_config_num: {
        Args: { p_clave: string; p_default: number }
        Returns: number
      }
      _compras_crear_nota_credito: {
        Args: {
          p_devolucion: Database["public"]["Tables"]["compras_devoluciones"]["Row"]
          p_factura: Database["public"]["Tables"]["compras_facturas"]["Row"]
          p_fecha: string
          p_lineas: Json
          p_numero: string
          p_total_papel: number
        }
        Returns: {
          anulada_en: string | null
          anulada_motivo: string | null
          anulada_por: string | null
          confirmada_en: string | null
          confirmada_por: string | null
          creado_por: string | null
          created_at: string
          estado: string
          factura_origen_id: string | null
          fecha: string
          fecha_vencimiento: string | null
          gasto_descontado: number | null
          gasto_forma_pago_anterior: string | null
          gasto_generado: boolean
          gasto_id: string | null
          id: string
          iva: number
          mercaderia_llego: boolean | null
          nc_gasto: string | null
          numero: string
          numero_normalizado: string | null
          observaciones: string | null
          pedido_id: string
          proveedor_id: string
          subtotal: number
          tipo_comprobante: string
          total: number
          total_papel: number | null
        }
        SetofOptions: {
          from: "*"
          to: "compras_facturas"
          isOneToOne: true
          isSetofReturn: false
        }
      }
      _compras_devoluciones_esperan_nc: {
        Args: never
        Returns: {
          codigo: string
          desde: string
          devolucion_id: string
          numero: number
          pedido_id: string
          proveedor_nombre: string
          secuencia: number
        }[]
      }
      _compras_devuelto: {
        Args: { p_pedido_id: string }
        Returns: {
          devuelto: number
          devuelto_base: number
          devuelto_base_real: boolean
          devuelto_sin_repone: number
          item_id: string
          pedido_item_id: string
        }[]
      }
      _compras_exigir_proveedor_activo: {
        Args: { p_para: string; p_proveedor_id: string }
        Returns: undefined
      }
      _compras_exigir_sin_ajuste_factura: {
        Args: { p_accion: string; p_item_ids: string[]; p_pedido_id: string }
        Returns: undefined
      }
      _compras_insumos_bajo_minimo: {
        Args: never
        Returns: {
          cantidad: number
          en_pedido: boolean
          item_id: string
          minimo: number
          nombre: string
          unidad: string
        }[]
      }
      _compras_item_hist: {
        Args: {
          p_ant: string
          p_campo: string
          p_item: string
          p_lote: string
          p_nue: string
          p_prov: string
        }
        Returns: undefined
      }
      _compras_marcar_esperando_nc: {
        Args: { p_devolucion_id: string }
        Returns: undefined
      }
      _compras_nc_aplicar_gasto: { Args: { p_nc_id: string }; Returns: Json }
      _compras_nc_revertir_gasto: { Args: { p_nc_id: string }; Returns: Json }
      _compras_num_txt: { Args: { p: number }; Returns: string }
      _compras_par_tiene_historia: {
        Args: { p_item: string; p_prov: string }
        Returns: boolean
      }
      _compras_pedidos_abiertos_de: {
        Args: { p_proveedor_id: string }
        Returns: {
          id: string
          numero: number
        }[]
      }
      _compras_pedidos_con_diferencias: {
        Args: never
        Returns: {
          desde: string
          factura_id: string
          numero: number
          pedido_id: string
          pendientes: number
          proveedor_nombre: string
        }[]
      }
      _compras_pedidos_demorados: {
        Args: { p_dias: number }
        Returns: {
          dias: number
          enviado_en: string
          numero: number
          pedido_id: string
          proveedor_nombre: string
        }[]
      }
      _compras_pedidos_por_facturar: {
        Args: never
        Returns: {
          desde: string
          numero: number
          pedido_id: string
          proveedor_id: string
          proveedor_nombre: string
        }[]
      }
      _compras_pedidos_por_recibir: {
        Args: never
        Returns: {
          enviado_en: string
          numero: number
          pedido_id: string
          proveedor_nombre: string
        }[]
      }
      _compras_pesos_txt: { Args: { p: number }; Returns: string }
      _cuit_normalizar: { Args: { p: string }; Returns: string }
      _cuit_valido: { Args: { p: string }; Returns: boolean }
      _factura_venta_pendiente: { Args: { p_id: string }; Returns: number }
      _fudo_nombre_base: { Args: { p: string }; Returns: string }
      _fudo_normalizar: { Args: { p: string }; Returns: string }
      _gastos_cuenta_valida: { Args: { p_cuenta: string }; Returns: boolean }
      _gastos_dia_del_periodo: {
        Args: { p_dia: number; p_mes: string }
        Returns: string
      }
      _gastos_fudo_etiqueta: {
        Args: { p_categoria: string; p_proveedor: string }
        Returns: string
      }
      _gastos_fudo_puede: { Args: never; Returns: boolean }
      _gastos_norm: { Args: { p: string }; Returns: string }
      _gastos_puede_sistema: { Args: never; Returns: boolean }
      _puede_cerrar_mes: { Args: never; Returns: boolean }
      _puede_reabrir_mes: { Args: never; Returns: boolean }
      _motivo: { Args: { p: string }; Returns: undefined }
      _nomenclador_mensaje_constraint: {
        Args: { p_constraint: string }
        Returns: string
      }
      _nomenclador_prefijo: { Args: { p_tipo: string }; Returns: string }
      _nomenclador_siguiente_codigo: {
        Args: { p_tipo: string }
        Returns: string
      }
      _norm_sucursal: { Args: { p: string }; Returns: string }
      _pedido_estado_label: { Args: { p_estado: string }; Returns: string }
      _pedido_evento: {
        Args: { p_detalle?: Json; p_pedido_id: string; p_tipo: string }
        Returns: undefined
      }
      _permisos_actuales: { Args: { p_persona: string }; Returns: string[] }
      _permisos_exigir_areas: {
        Args: { p_areas: string[] }
        Returns: undefined
      }
      _permisos_exigir_facturas_con_plata: {
        Args: { p_efectivos: string[] }
        Returns: undefined
      }
      _permisos_exigir_gestion: { Args: never; Returns: undefined }
      _permisos_exigir_que_tenga: {
        Args: { p_claves: string[] }
        Returns: undefined
      }
      _permisos_resolver: {
        Args: {
          p_agregar: string[]
          p_areas: string[]
          p_es_admin: boolean
          p_quitar: string[]
          p_rol_permisos: string[]
        }
        Returns: string[]
      }
      _permisos_validar: { Args: { p_claves: string[] }; Returns: undefined }
      _permisos_vincular_cuenta_local: {
        Args: { p_persona: string }
        Returns: undefined
      }
      _proveedores_referencias: {
        Args: { p_proveedor_id: string }
        Returns: Json
      }
      _resta: { Args: { a: string[]; b: string[] }; Returns: string[] }
      _rol_diferencias: {
        Args: { p_areas: string[]; p_permisos: string[]; p_rol: string }
        Returns: {
          ajustes: string[]
          gana: string[]
          nombre: string
          persona_id: string
          pierde: string[]
          sin_sucursal: boolean
        }[]
      }
      _rol_normalizar: {
        Args: { p_areas: string[]; p_permisos: string[] }
        Returns: string[]
      }
      acceso_de: { Args: { p_persona: string }; Returns: Json }
      ajustar_stock_terminado_manual: {
        Args: { p_delta_kg: number; p_producto_id: string }
        Returns: undefined
      }
      ajustes_anular: {
        Args: { p_id: string; p_motivo: string }
        Returns: undefined
      }
      cerrar_conteo_fabrica: { Args: { p_conteo_id: string }; Returns: string }
      cheques_marcar: {
        Args: {
          p_accion: string
          p_datos?: Json
          p_id: string
          p_motivo?: string
        }
        Returns: Json
      }
      clientes_alta_rapida: {
        Args: { p_cuit?: string; p_nombre?: string }
        Returns: string
      }
      cobros_anular: {
        Args: { p_id: string; p_motivo: string }
        Returns: undefined
      }
      cobros_aplicar: {
        Args: { p_aplicaciones: Json; p_cobro: string }
        Returns: undefined
      }
      cobros_quitar_aplicacion: { Args: { p_id: string }; Returns: undefined }
      cobros_registrar: {
        Args: { p_cheques?: Json; p_cobro: Json }
        Returns: string
      }
      cobros_registrar_y_aplicar: {
        Args: { p_aplicaciones?: Json; p_cheques?: Json; p_cobro: Json }
        Returns: string
      }
      compras_ajustar_stock: {
        Args: {
          p_cantidad_objetivo?: number
          p_item_id?: string
          p_motivo?: string
        }
        Returns: Json
      }
      compras_anular_devolucion: {
        Args: { p_devolucion_id?: string; p_motivo?: string }
        Returns: Json
      }
      compras_anular_factura: {
        Args: { p_factura_id?: string; p_motivo?: string }
        Returns: Json
      }
      compras_anular_nota_credito: {
        Args: { p_devolucion_id?: string; p_motivo?: string }
        Returns: Json
      }
      compras_archivar_insumo: {
        Args: { p_archivar?: boolean; p_item_id?: string }
        Returns: Json
      }
      compras_avisos_tomar: {
        Args: { p_pedido_id?: string; p_tipos?: string[] }
        Returns: {
          cantidad: number
          codigo: string
          dias: number
          entidad_id: string
          insumo_nombre: string
          minimo: number
          numero: number
          pedido_id: string
          pendientes: number
          proveedor_nombre: string
          repetido: boolean
          tipo: string
          unidad: string
        }[]
      }
      compras_buscar_gasto_candidato: {
        Args: { p_fecha?: string; p_monto?: number; p_proveedor_id?: string }
        Returns: {
          categoria: string
          estado: string
          fecha: string
          id: string
          local: string
          monto: number
          observaciones: string
        }[]
      }
      compras_cargar_nota_credito: {
        Args: {
          p_devolucion_id?: string
          p_fecha?: string
          p_lineas?: Json
          p_numero?: string
          p_total_papel?: number
        }
        Returns: Json
      }
      compras_cerrar_pedido_manual: {
        Args: { p_motivo: string; p_pedido_id: string }
        Returns: undefined
      }
      compras_confirmar_factura: {
        Args: {
          p_actualizar_precios?: boolean
          p_factura_id?: string
          p_gasto_existente_id?: string
          p_gasto_local?: string
          p_mercaderia_llego?: boolean
        }
        Returns: Json
      }
      compras_descartar_factura: {
        Args: { p_factura_id?: string }
        Returns: undefined
      }
      compras_diferencias_calculadas: {
        Args: { p_factura_id: string }
        Returns: {
          acreditada: number
          clave: string
          contenido: number
          descripcion: string
          devuelta: number
          facturada: number
          facturada_base: number
          facturada_base_real: boolean
          item_id: string
          pedido_item_id: string
          recibida: number
          recibida_base: number
          recibida_base_real: boolean
          unidad: string
          unidad_base: string
        }[]
      }
      compras_diff_lineas: {
        Args: { p_antes: Json; p_despues: Json }
        Returns: Json
      }
      compras_diff_lineas_remito: {
        Args: { p_antes: Json; p_despues: Json }
        Returns: Json
      }
      compras_eliminar_insumo: { Args: { p_item_id?: string }; Returns: Json }
      compras_eliminar_pedido: {
        Args: { p_motivo?: string; p_pedido_id?: string }
        Returns: undefined
      }
      compras_eliminar_remito: { Args: { p_remito_id: string }; Returns: Json }
      compras_guardar_factura: {
        Args: {
          p_factura_id?: string
          p_fecha?: string
          p_ids_conocidos?: string[]
          p_items?: Json
          p_numero?: string
          p_observaciones?: string
          p_pedido_id?: string
          p_total_papel?: number
          p_vencimiento?: string
        }
        Returns: Json
      }
      compras_guardar_insumo: {
        Args: { p_datos?: Json; p_item_id?: string; p_proveedores?: Json }
        Returns: Json
      }
      compras_guardar_mensaje_pedido: {
        Args: {
          p_local_facturacion_id?: string
          p_mensaje: string
          p_pedido_id: string
        }
        Returns: undefined
      }
      compras_guardar_pedido: {
        Args: {
          p_items?: Json
          p_local_facturacion_id?: string
          p_pedido_id?: string
          p_proveedor_id?: string
        }
        Returns: Json
      }
      compras_guardar_remito: {
        Args: {
          p_fecha?: string
          p_items?: Json
          p_numero?: string
          p_pedido_id?: string
          p_remito_id?: string
        }
        Returns: Json
      }
      compras_lineas_devolucion_snapshot: {
        Args: { p_devolucion_id: string }
        Returns: Json
      }
      compras_lineas_pedido_snapshot: {
        Args: { p_pedido_id: string }
        Returns: Json
      }
      compras_lineas_remito_snapshot: {
        Args: { p_remito_id: string }
        Returns: Json
      }
      compras_marcar_pedido_enviado: {
        Args: { p_pedido_id: string; p_reenvio?: boolean }
        Returns: undefined
      }
      compras_marcar_plantilla_default: {
        Args: { p_plantilla_id: string }
        Returns: undefined
      }
      compras_mover_stock: {
        Args: {
          p_anula_movimiento_id?: string
          p_conteo_id?: string
          p_delta: number
          p_devolucion_id?: string
          p_discrepancia_id?: string
          p_factura_id?: string
          p_item_id: string
          p_motivo?: string
          p_remito_id?: string
          p_tipo: string
        }
        Returns: string
      }
      compras_opciones_nomenclador: {
        Args: never
        Returns: {
          a_revisar: boolean
          codigo: string
          id: string
          nombre: string
          nombres_alternativos: string[]
          tipo: string
          unidad_base: string
        }[]
      }
      compras_reabrir_pedido: {
        Args: { p_pedido_id: string }
        Returns: undefined
      }
      compras_recalcular_diferencias_factura: {
        Args: { p_factura_id: string }
        Returns: undefined
      }
      compras_recalcular_estado_pedido: {
        Args: { p_pedido_id: string }
        Returns: undefined
      }
      compras_registrar_devolucion: {
        Args: {
          p_diferencia_id?: string
          p_items?: Json
          p_motivo_id?: string
          p_nota?: string
          p_nota_credito?: Json
          p_pedido_id?: string
          p_repone?: boolean
        }
        Returns: Json
      }
      compras_registrar_evento_pedido: {
        Args: { p_detalle?: Json; p_pedido_id: string; p_tipo: string }
        Returns: string
      }
      compras_resolver_diferencia: {
        Args: {
          p_diferencia_id?: string
          p_nota?: string
          p_resolucion?: string
        }
        Returns: Json
      }
      compras_resolver_diferencias_conteo: {
        Args: {
          p_accion?: string
          p_conteo_id?: string
          p_item_ids?: string[]
          p_nota?: string
        }
        Returns: Json
      }
      compras_revertir_diferencia: {
        Args: { p_diferencia_id?: string }
        Returns: Json
      }
      compras_revertir_movimiento: {
        Args: { p_motivo?: string; p_movimiento_id?: string }
        Returns: Json
      }
      compras_sugerencias_sobrestock: {
        Args: { p_excluir_solicitud?: string }
        Returns: {
          cerrado_en: string
          conteo_id: string
          descuento: number
          exceso: number
          item_id: string
          nombre: string
          origen: string
          unidad: string
        }[]
      }
      compras_tablero_resumen: { Args: never; Returns: Json }
      compras_trazabilidad_insumo: {
        Args: { p_desde: string; p_hasta: string; p_item_id?: string }
        Returns: {
          categoria_nombre: string
          consumido_produccion: number
          contenido: number
          facturado_base: number
          facturado_cantidad: number
          facturado_neto: number
          facturado_total: number
          facturas: number
          item_estado: string
          item_id: string
          item_nombre: string
          mov_conteo: number
          mov_devolucion: number
          mov_factura: number
          mov_manual: number
          mov_otros: number
          mov_remitos: number
          pedido_cantidad: number
          pedidos: number
          pendiente_recibir: number
          precio_prom_base: number
          precio_prom_unidad: number
          proveedores_facturados: number
          recibido_base_real: number
          recibido_cantidad: number
          recibido_sin_pesar: number
          remitos: number
          stock_actual: number
          stock_fin: number
          stock_inicio: number
          ultimo_precio: number
          ultimo_precio_factura_id: string
          ultimo_precio_fecha: string
          ultimo_precio_por: string
          ultimo_precio_proveedor: string
          unidad: string
          unidad_base: string
        }[]
      }
      convertir_solicitud_a_pedidos: {
        Args: { p_solicitud_id: string }
        Returns: number
      }
      cuentas_fudo_sin_mapear: {
        Args: Record<PropertyKey, never>
        Returns: {
          id: string
          importe: number
          local: string
          medio: string
          ultimo: string
        }[]
      }
      cuentas_guardar: {
        Args: { p_datos?: Json; p_id?: string }
        Returns: string
      }
      cuentas_ajustar_saldo: {
        Args: {
          p_cuenta: string
          p_fecha: string
          p_motivo: string
          p_saldo_real: number
        }
        Returns: string
      }
      cuentas_medios_fudo_guardar: {
        Args: {
          p_cuenta_id: string
          p_dias_acreditacion?: number
          p_id: string
          p_no_suma: boolean
        }
        Returns: undefined
      }
      cuentas_movimientos: {
        Args: { p_cuenta: string; p_desde?: string; p_hasta?: string }
        Returns: {
          acumulado: number
          anulado: boolean
          anulado_motivo: string
          descripcion: string
          documento: string
          documento_id: string
          fecha: string
          importe: number
          orden: number
          tipo: string
        }[]
      }
      cuentas_para_pagar: {
        Args: Record<PropertyKey, never>
        Returns: {
          dia_cierre: number
          id: string
          nombre: string
          tipo: string
          ultimo_ajuste: string
          unidad: string
        }[]
      }
      fudo_cobros_aplicar: {
        Args: {
          p_desde: string
          p_filas: Json
          p_hasta: string
          p_local: string
          p_origen: string
        }
        Returns: Json
      }
      fudo_cobros_aviso_visto: { Args: { p_ids: string[] }; Returns: undefined }
      fudo_cobros_registrar_error: {
        Args: {
          p_desde: string
          p_error: string
          p_hasta: string
          p_local: string
          p_origen: string
        }
        Returns: undefined
      }
      gastos_agenda: {
        Args: Record<PropertyKey, never>
        Returns: {
          comprobante: string
          debito_cuenta: string
          debito_cuenta_id: string
          es_nc: boolean
          estado: string
          fecha: string
          forma_pago: string
          gasto_id: string
          importe: number
          local: string
          nro: number
          origen: string
          proveedor: string
          proveedor_id: string
          saldo_gasto: number
          titulo: string
          vence: string
          vencido: boolean
        }[]
      }
      gastos_fudo_proveedor_guardar: {
        Args: {
          p_no_es_proveedor?: boolean
          p_proveedor_id?: string
          p_texto?: string
        }
        Returns: number
      }
      gastos_fudo_proveedores_lista: {
        Args: Record<PropertyKey, never>
        Returns: {
          etiqueta: string
          gastos: number
          impagos: number
          locales: string[]
          monto: number
          no_es_proveedor: boolean
          proveedor_id: string
          proveedor_nombre: string
          sugerido_id: string
          sugerido_nombre: string
          texto: string
        }[]
      }
      gastos_posicion_iva: {
        Args: { p_mes: string; p_unidad_mayorista: string }
        Returns: {
          condicion_iva: string
          contraparte: string
          documento_id: string
          fecha: string
          iva: number
          lado: string
          neto: number
          numero: string
          percepcion: number
          razon_social: string
          razon_social_id: string
          tipo: string
          cantidad: number
          total: number
          unidad: string
        }[]
      }
      gastos_recurrente_cuenta_debito: {
        Args: { p_cuenta_id: string; p_id: string }
        Returns: undefined
      }
      gastos_vencimientos_saldo: {
        Args: { p_gasto: string }
        Returns: {
          fecha: string
          importe: number
          nro: number
          pagado: number
          saldo: number
        }[]
      }
      ingresos_registrar: {
        Args: {
          p_cuenta: string
          p_destino: string
          p_fecha: string
          p_importe: number
          p_motivo?: string
        }
        Returns: string
      }
      pagos_anular: {
        Args: { p_id: string; p_motivo: string }
        Returns: undefined
      }
      pagos_registrar: {
        Args: { p_aplicaciones: Json; p_pago: Json }
        Returns: string
      }
      proveedores_saldo_favor: {
        Args: { p_proveedor: string }
        Returns: number
      }
      cuentas_pagos_sin_cuenta: {
        Args: Record<PropertyKey, never>
        Returns: {
          cuenta: string
          cuenta_id: string
          fecha: string
          forma_pago: string
          gasto_id: string
          local: string
          monto: number
          motivo: string
          pago_id: string
          proveedor: string
        }[]
      }
      cuentas_resumen: {
        Args: Record<PropertyKey, never>
        Returns: {
          activo: boolean
          alias_cbu: string
          banco: string
          id: string
          nombre: string
          razon_social_id: string
          saldo: number
          saldo_inicial: number
          saldo_inicial_fecha: string
          tipo: string
          ultimo_ajuste: string
          unidad: string
        }[]
      }
      cuentas_saldo: {
        Args: { p_cuenta: string; p_hasta?: string }
        Returns: number
      }
      descartar_solicitud: {
        Args: { p_motivo?: string; p_solicitud_id: string }
        Returns: undefined
      }
      dia_fabrica: { Args: never; Returns: string }
      eliminar_congelado_fabrica: { Args: { p_id: string }; Returns: undefined }
      eliminar_conteo_fabrica: { Args: { p_id: string }; Returns: undefined }
      eliminar_devolucion_fabrica: {
        Args: { p_id: string }
        Returns: undefined
      }
      eliminar_produccion_fabrica: {
        Args: { p_id: string }
        Returns: undefined
      }
      es_admin: { Args: never; Returns: boolean }
      fabrica_confirmar_recepcion_pedido: {
        Args: {
          p_items?: Json
          p_items_nuevos?: Json
          p_nota?: string
          p_pedido_id: string
        }
        Returns: Json
      }
      fabrica_guardar_cantidad_conteo: {
        Args: { p_cantidad?: number; p_conteo_item_id?: string }
        Returns: undefined
      }
      fabrica_marcar_pedido_enviado: {
        Args: { p_pedido_id: string }
        Returns: undefined
      }
      fabrica_puede_editar_fecha: {
        Args: { p_fecha: string }
        Returns: boolean
      }
      fudo_conexion_desconectar: {
        Args: { p_local?: string }
        Returns: undefined
      }
      fudo_conexion_guardar: {
        Args: {
          p_api_key?: string
          p_api_secret?: string
          p_local?: string
          p_probada_error?: string
          p_probada_ok?: boolean
        }
        Returns: undefined
      }
      fudo_conexion_leer: {
        Args: { p_local?: string }
        Returns: {
          api_key: string
          api_secret: string
        }[]
      }
      fudo_conexiones_estado: {
        Args: never
        Returns: {
          activo: boolean
          api_key_fin: string
          caja: string
          con_claves: boolean
          gastos: number
          orden: number
          probada_en: string
          probada_error: string
          probada_ok: boolean
          sucursal: string
          tiene_fudo: boolean
          ultimo_error: string
          ultimo_error_en: string
          ultimo_ok: string
        }[]
      }
      gastos_agregar_adjunto: {
        Args: {
          p_gasto_id?: string
          p_nombre?: string
          p_ruta?: string
          p_tamano?: number
          p_tipo?: string
        }
        Returns: string
      }
      gastos_anular_pago: {
        Args: { p_motivo?: string; p_pago_id?: string }
        Returns: undefined
      }
      gastos_anular: {
        Args: { p_id?: string; p_motivo?: string }
        Returns: undefined
      }
      gastos_fudo_aplicar: {
        Args: {
          p_completo?: boolean
          p_items?: Json
          p_local?: string
          p_origen?: string
        }
        Returns: Json
      }
      gastos_fudo_equivalencia_guardar: {
        Args: { p_cuenta?: string; p_texto?: string }
        Returns: number
      }
      gastos_fudo_estado: {
        Args: never
        Returns: {
          local: string
          ultimo_error: string
          ultimo_intento: string
          ultimo_ok: string
        }[]
      }
      gastos_fudo_etiquetas: {
        Args: never
        Returns: {
          a_mano: number
          cuenta: string
          cuenta_nombre: string
          etiqueta: string
          gastos: number
          locales: string[]
          monto: number
          sin_clasificar: number
          texto: string
        }[]
      }
      gastos_fudo_registrar_error: {
        Args: { p_error?: string; p_local?: string; p_origen?: string }
        Returns: undefined
      }
      gastos_generar_recurrentes: { Args: { p_hasta?: string }; Returns: Json }
      gastos_posibles_duplicados: {
        Args: {
          p_excluir?: string
          p_fecha?: string
          p_monto?: number
          p_numero?: string
          p_proveedor_id?: string
        }
        Returns: {
          comprobante_numero: string
          fecha: string
          id: string
          local: string
          monto: number
          motivo: string
        }[]
      }
      gastos_guardar: {
        Args: {
          p_comprobante?: Json
          p_cuenta?: string
          p_fecha?: string
          p_fecha_vencimiento?: string
          p_forma_pago?: string
          p_id?: string
          p_local?: string
          p_monto?: number
          p_motivo?: string
          p_observaciones?: string
          p_pago?: Json
          p_periodo?: string
          p_proveedor_id?: string
          p_reparto?: Json
          p_sin_proveedor_motivo?: string
          p_vencimientos?: Json
        }
        Returns: string
      }
      gastos_espera_meses: { Args: { p_id: string }; Returns: string[] }
      gastos_espera_resolver: {
        Args: { p_id: string; p_periodo: string }
        Returns: Json
      }
      gastos_listar: {
        Args: {
          p_cuenta?: string
          p_desde?: string
          p_estado?: string
          p_hasta?: string
          p_local?: string
          p_orden?: string
          p_origen?: string
          p_q?: string
        }
        Returns: {
          a_confirmar: boolean | null
          adjuntos: number | null
          caja: string | null
          categoria: string | null
          comprobante_url: string | null
          creado_por_nombre: string | null
          created_at: string | null
          cuenta: string | null
          cuenta_automatica: boolean | null
          cuenta_nombre: string | null
          estado: string | null
          factura_id: string | null
          factura_numero: string | null
          factura_pedido_numero: number | null
          fecha: string | null
          fecha_pago: string | null
          fecha_vencimiento: string | null
          forma_pago: string | null
          fudo_categoria: string | null
          fudo_descripcion: string | null
          fudo_estado: string | null
          fudo_id: string | null
          fudo_proveedor: string | null
          fudo_revisar: boolean | null
          fudo_sincronizado_en: string | null
          id: string | null
          local: string | null
          monto: number | null
          observaciones: string | null
          origen: string | null
          pagado: number | null
          pagado_por_nombre: string | null
          pagos: number | null
          periodo: string | null
          proveedor_id: string | null
          proveedor_nombre: string | null
          recurrente_id: string | null
          rubro: string | null
          saldo: number | null
          ultimo_pago_forma: string | null
          uso_gastos: string | null
          vencido: boolean | null
          anulado_en: string | null
          anulado_motivo: string | null
          anulado_por_nombre: string | null
          comprobante_motivo: string | null
          comprobante_numero: string | null
          comprobante_tipo: string | null
          costo: number | null
          en_espera: boolean | null
          fudo_espera: Json | null
          iva_10_5: number | null
          iva_21: number | null
          iva_27: number | null
          neto: number | null
          otros_impuestos: number | null
          percep_iibb: number | null
          percep_iva: number | null
          reparto: Json | null
          revisar_cuenta: boolean | null
          signo: number | null
          sin_proveedor_motivo: string | null
          vencimientos: Json | null
        }[]
        SetofOptions: {
          from: "*"
          to: "v_gastos"
          isOneToOne: false
          isSetofReturn: true
        }
      }
      gastos_pendientes_resumen: {
        Args: {
          p_desde?: string
          p_hasta?: string
          p_local?: string
          p_q?: string
        }
        Returns: {
          cantidad: number
          filas: number
          local: string
          total: number
          vencidos: number
        }[]
      }
      gastos_quitar_adjunto: { Args: { p_id?: string }; Returns: string }
      gastos_recalcular_estado: { Args: { p_id: string }; Returns: string }
      gastos_recurrente_activar: {
        Args: { p_activo?: boolean; p_id?: string }
        Returns: undefined
      }
      gastos_recurrente_eliminar: {
        Args: { p_id?: string }
        Returns: undefined
      }
      gastos_recurrente_guardar: {
        Args: {
          p_cuenta?: string
          p_desde?: string
          p_forma_pago?: string
          p_hasta?: string
          p_id?: string
          p_local?: string
          p_monto?: number
          p_monto_variable?: boolean
          p_nombre?: string
          p_observaciones?: string
          p_proveedor_id?: string
          p_vence_dia?: number
          p_vence_mes_siguiente?: boolean
        }
        Returns: string
      }
      gastos_registrar_pago: {
        Args: {
          p_caja?: string
          p_comprobante_url?: string
          p_fecha_pago?: string
          p_forma_pago?: string
          p_id?: string
          p_monto?: number
        }
        Returns: string
      }
      gastos_resumen: {
        Args: {
          p_cuenta?: string
          p_desde?: string
          p_estado?: string
          p_hasta?: string
          p_local?: string
          p_origen?: string
          p_q?: string
        }
        Returns: Json
      }
      gastos_revisar_confirmar: { Args: { p_id: string }; Returns: undefined }
      generar_solicitud_base: { Args: never; Returns: string }
      get_user_rol: { Args: never; Returns: string }
      guardar_congelado_fabrica: {
        Args: {
          p_cantidad_kg: number
          p_fecha: string
          p_id: string
          p_operario_fabrica_id: string
          p_presentacion_id: string
          p_sabor_id: string
          p_tamanio_id: string
        }
        Returns: string
      }
      guardar_devolucion_fabrica: {
        Args: {
          p_cantidad_kg: number
          p_destino: string
          p_fecha: string
          p_id: string
          p_motivo_id: string
          p_notas: string
          p_presentacion_id: string
          p_procedencia_id?: string
          p_sabor_id: string
          p_tamanio_id: string
        }
        Returns: string
      }
      guardar_produccion_fabrica: {
        Args: {
          p_destino: string
          p_fecha: string
          p_fecula_kg: number
          p_id: string
          p_masa_kg: number
          p_operario_fabrica_id: string
          p_sabor_id: string
          p_tamanio_id: string
          p_turno: string
        }
        Returns: string
      }
      locales_agregar: {
        Args: { p_caja?: string; p_sucursal?: string }
        Returns: string
      }
      mi_acceso: { Args: never; Returns: Json }
      mis_cuentas_local: { Args: never; Returns: string[] }
      mis_sucursales: { Args: never; Returns: string[] }
      mover_stock_terminado: {
        Args: {
          p_delta_kg: number
          p_embolsado_id?: string
          p_pedido_id?: string
          p_producto_id: string
          p_tipo: string
        }
        Returns: undefined
      }
      movimientos_anular: {
        Args: { p_id: string; p_motivo: string }
        Returns: undefined
      }
      fudo_comprobantes_aplicar: { Args: { p_local: string; p_filas: Json }; Returns: number }
      gastos_local_anular: { Args: { p_id: string; p_motivo: string }; Returns: undefined }
      gastos_local_cargar: { Args: { p: Json }; Returns: string }
      gastos_local_listar: {
        Args: { p_local: string; p_mes: string }
        Returns: {
          cargado_por: string | null
          clasificado: boolean
          con_ticket: boolean
          detalle: string
          estado: string
          fecha: string
          id: string
          mio: boolean
          monto: number
          origen: string
        }[]
      }
      liquidacion_anular: { Args: { p_id: string; p_motivo: string }; Returns: undefined }
      liquidacion_apertura: { Args: { p_hasta: string; p_nota?: string }; Returns: Json }
      liquidacion_pendientes: {
        Args: { p_desde: string; p_local: string }
        Returns: {
          comprobante: string | null
          detalle: string | null
          fecha: string
          gasto_id: string
          monto: number
          saldo: number
        }[]
      }
      liquidacion_registrar: { Args: { p: Json }; Returns: Json }
      liquidacion_posberry: {
        Args: { p_desde: string }
        Returns: {
          cliente: string
          es_nc: boolean
          factura_id: string
          fecha: string
          local: string
          numero: number
          punto_venta: number
          tipo: string
          total: number
        }[]
      }
      liquidacion_semana: {
        Args: { p_desde: string }
        Returns: {
          a_favor: number
          a_pagar: number
          cuenta_efectivo: string | null
          cuenta_transferencia: string | null
          debia: number
          liquidado: number
          local: string
          semana: number
        }[]
      }
      liquidaciones_listar: {
        Args: { p_desde?: string }
        Returns: {
          anulado_en: string | null
          anulado_motivo: string | null
          aplicado: number
          apertura: boolean
          created_at: string
          desde: string
          efectivo: number
          fecha: string
          hasta: string
          id: string
          local: string
          nota: string | null
          registrado_por_nombre: string | null
          transferencia: number
          ultima: boolean
        }[]
      }
      movimientos_registrar: {
        Args: {
          p_cuotas?: string[]
          p_destino: string
          p_deuda_anterior?: number
          p_fecha: string
          p_importe: number
          p_motivo?: string
          p_origen: string
          p_tipo: string
        }
        Returns: string
      }
      nomenclador_archivar_item: {
        Args: { p_archivar?: boolean; p_item_id: string }
        Returns: undefined
      }
      nomenclador_asignar_externo: {
        Args: { p_externo_id: string; p_item_id: string }
        Returns: undefined
      }
      nomenclador_fudo_decidir: {
        Args: { p_estado: string; p_filas: Json; p_item_id?: string }
        Returns: number
      }
      nomenclador_fudo_sugerencias: {
        Args: Record<PropertyKey, never>
        Returns: {
          estado: string
          fudo_id: string
          item_id: string | null
          local: string
          motivo: string
        }[]
      }
      nomenclador_generar_variantes: {
        Args: {
          p_base: Json
          p_presentaciones: string[]
          p_sabores: string[]
          p_simular?: boolean
        }
        Returns: Json
      }
      nomenclador_guardar_componentes: {
        Args: {
          p_componentes?: Json
          p_item_id: string
          p_rinde_cantidad?: number
        }
        Returns: undefined
      }
      nomenclador_guardar_externo: {
        Args: { p_datos?: Json; p_externo_id?: string }
        Returns: string
      }
      nomenclador_guardar_item: {
        Args: { p_datos?: Json; p_item_id?: string }
        Returns: Json
      }
      nomenclador_guardar_parametro: {
        Args: { p_datos?: Json; p_id?: string; p_tabla: string }
        Returns: string
      }
      nomenclador_marcar_revisado: {
        Args: { p_ids: string[]; p_revisado?: boolean }
        Returns: number
      }
      pedido_cancelar: {
        Args: { p_motivo?: string; p_pedido_id: string }
        Returns: undefined
      }
      pedido_editar_items: {
        Args: { p_items: Json; p_pedido_id: string }
        Returns: number
      }
      pedido_empezar_preparacion: {
        Args: { p_pedido_id: string }
        Returns: undefined
      }
      pedidos_crear: {
        Args: { p_items: Json; p_notas?: string; p_sucursal?: string }
        Returns: Json
      }
      pedidos_inicio_version: { Args: never; Returns: string }
      periodos_cerrar: { Args: { p_periodo: string }; Returns: Json }
      periodos_pedido_cancelar: { Args: { p_id: string }; Returns: undefined }
      periodos_pedido_responder: {
        Args: { p_id: string; p_motivo: string; p_reabrir: boolean }
        Returns: Json
      }
      periodos_pedir_reabrir: {
        Args: { p_motivo: string; p_periodo: string }
        Returns: Json
      }
      periodos_historial: {
        Args: Record<PropertyKey, never>
        Returns: {
          a_pedido_de: string | null
          en: string
          evento: string
          motivo: string | null
          periodo: string
          quien: string | null
        }[]
      }
      periodos_listar: {
        Args: Record<PropertyKey, never>
        Returns: {
          cambios_fudo: number
          cerrado_en: string
          cerrado_por_nombre: string
          en_espera: number
          estado: string
          gastos: number
          motivo: string
          pedido_en: string
          pedido_estado: string
          pedido_id: string
          pedido_mio: boolean
          pedido_motivo: string
          pedido_por_nombre: string
          pedido_respondido_en: string
          pedido_respondido_por_nombre: string
          pedido_respuesta: string
          periodo: string
          reabierto_en: string
          reabierto_por_nombre: string
          sin_cuenta: number
        }[]
      }
      periodos_reabrir: {
        Args: { p_motivo: string; p_periodo: string }
        Returns: Json
      }
      persona_guardar_acceso: {
        Args: {
          p_ajustes: Json
          p_pasar_a?: string[]
          p_persona: string
          p_rol: string
          p_sucursales: string[]
        }
        Returns: undefined
      }
      persona_tiene_permiso: {
        Args: { p_clave: string; p_persona: string }
        Returns: boolean
      }
      personas_con_alguno: { Args: { p_claves: string[] }; Returns: string[] }
      plan_cuenta_apagar: { Args: { p_codigo: string; p_pasa_a?: string; p_visto?: Json }; Returns: undefined }
      plan_cuenta_borrar: { Args: { p_codigo: string; p_visto?: Json }; Returns: undefined }
      plan_cuenta_encender: { Args: { p_codigo: string; p_visto?: Json }; Returns: undefined }
      plan_cuenta_guardar: {
        // null = agregar
        Args: { p_codigo: string | null; p_datos: Json; p_visto?: Json }
        Returns: string
      }
      plan_cuenta_mover: { Args: { p_codigo: string; p_padre: string; p_visto?: Json }; Returns: string }
      plan_cuenta_uso: { Args: { p_codigo: string }; Returns: Json }
      plan_cuentas_cambios: {
        Args: { p_codigo?: string; p_limite?: number }
        Returns: {
          accion: string
          antes: Json | null
          despues: Json | null
          en: string
          id: number
          nombre: string | null
          persona: string | null
          registro: string
          se_deshace: boolean
          tabla: string
        }[]
      }
      plan_cuentas_deshacer: { Args: { p_cambio: number }; Returns: undefined }
      posberry_clientes_aplicar: { Args: { p_filas: Json }; Returns: Json }
      posberry_conexion_desconectar: {
        Args: { p_id: string }
        Returns: undefined
      }
      posberry_conexion_guardar: {
        Args: {
          p_api_key?: string
          p_api_secret?: string
          p_local?: string
          p_probada_error?: string
          p_probada_ok?: boolean
          p_uso?: string
        }
        Returns: string
      }
      posberry_conexion_leer: {
        Args: { p_local?: string; p_uso?: string }
        Returns: {
          api_key: string
          api_secret: string
        }[]
      }
      posberry_conexiones_estado: {
        Args: Record<PropertyKey, never>
        Returns: {
          api_key_fin: string
          id: string
          local: string
          probada_en: string
          probada_error: string
          probada_ok: boolean
          ultimo_error: string
          ultimo_ok: string
          updated_at: string
          uso: string
        }[]
      }
      posberry_sync_registrar: {
        Args: {
          p_completa_en_curso?: boolean
          p_cursor_id?: string
          p_error: string
          p_filas: number
          p_hasta: string
          p_ok: boolean
          p_origen: string
          p_parcial?: boolean
          p_recurso: string
        }
        Returns: undefined
      }
      posberry_ventas_aplicar: { Args: { p_filas: Json }; Returns: Json }
      proveedores_alta_rapida: {
        Args: { p_cuenta?: string; p_cuit?: string; p_nombre?: string; p_tipo?: string }
        Returns: string
      }
      proveedores_archivar: {
        Args: { p_archivar: boolean; p_id: string }
        Returns: Json
      }
      proveedores_eliminar: { Args: { p_id: string }; Returns: undefined }
      proveedores_guardar: {
        Args: { p_datos?: Json; p_id?: string }
        Returns: Json
      }
      proveedores_impacto: { Args: { p_id: string }; Returns: Json }
      puede_operar_destino: { Args: { p_destino: string }; Returns: boolean }
      puede_supervisar: { Args: never; Returns: boolean }
      puede_ver_pedido: { Args: { p_pedido_id: string }; Returns: boolean }
      recalcular_conciliacion: {
        Args: { p_fecha: string; p_local_id: string }
        Returns: undefined
      }
      reordenar_plantilla_base: {
        Args: { p_ids: string[] }
        Returns: undefined
      }
      rol_puedo_asignar: { Args: { p_rol: string }; Returns: boolean }
      roles_guardar: {
        Args: { p_areas: string[]; p_permisos: string[]; p_rol: string }
        Returns: Json
      }
      roles_vista_previa: {
        Args: { p_areas: string[]; p_permisos: string[]; p_rol: string }
        Returns: Json
      }
      rpc_de_lectura: { Args: never; Returns: string[] }
      supervision_checklist_activar: {
        Args: { p_activo: boolean; p_clase: string; p_id: string }
        Returns: undefined
      }
      supervision_checklist_guardar_bloque: {
        Args: { p_id: string | null; p_referencia: string; p_tipos: string[]; p_titulo: string }
        Returns: string
      }
      supervision_checklist_guardar_item: {
        Args: {
          p_bloque_id: string
          p_con_monto: boolean
          p_condicion: string | null
          p_id: string | null
          p_nueva?: boolean
          p_texto: string
        }
        Returns: string
      }
      supervision_checklist_ordenar: {
        Args: { p_clase: string; p_ids: string[] }
        Returns: undefined
      }
      supervision_mover_equipo: {
        Args: {
          p_destino: string
          p_equipo: string
          p_fecha: string
          p_nota: string
          p_responsable: string
          p_tipo: string
        }
        Returns: {
          codigo_interno: string | null
          creado_por: string | null
          created_at: string
          fecha_entrega: string | null
          id: string
          lugar_id: string | null
          marca_modelo: string
          modalidad: string
          nro_lote: string | null
          nro_serie: string | null
          observaciones: string
          situacion: string
          tipo: string
          updated_at: string
        }
        SetofOptions: {
          from: "*"
          to: "supervision_equipos"
          isOneToOne: true
          isSetofReturn: false
        }
      }
      tablero_comportamiento_guardar: {
        Args: { p_agrupacion: string; p_comportamiento: string; p_tablero: string; p_visto?: string }
        Returns: undefined
      }
      tarjeta_cuotas_pendientes: {
        Args: { p_cuenta: string }
        Returns: {
          de: number
          detalle: string
          fecha_compra: string
          id: string
          importe: number
          mes: string
          nro: number
          pago_id: string
          proveedor: string
        }[]
      }
      tarjeta_deuda_anterior: { Args: { p_cuenta: string }; Returns: number }
      tarjeta_resumenes: {
        Args: Record<PropertyKey, never>
        Returns: {
          cuenta_id: string
          cuotas: number
          importe: number
          mes: string
          tarjeta: string
        }[]
      }
      tesoreria_proyeccion: { Args: { p_hasta: string }; Returns: Json }
      tesoreria_proyeccion_fuentes: {
        Args: { p_hasta: string }
        Returns: {
          descripcion: string
          detalle: string
          fecha: string
          importe: number
          ref_id: string
          tipo: string
          unidad: string
        }[]
      }
      tiene_acceso_compras: { Args: never; Returns: boolean }
      tiene_acceso_fabrica: { Args: never; Returns: boolean }
      tiene_acceso_nomenclador: { Args: never; Returns: boolean }
      tiene_area: { Args: { p_area: string }; Returns: boolean }
      tiene_lectura_conteos: { Args: never; Returns: boolean }
      tiene_permiso: { Args: { p_clave: string }; Returns: boolean }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {},
  },
} as const
