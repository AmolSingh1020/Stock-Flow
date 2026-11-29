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
    PostgrestVersion: "17.1"
  }
  public: {
    Tables: {
      audit_logs: {
        Row: {
          action: string
          changes: Json | null
          created_at: string
          entity: string
          entity_id: string | null
          id: string
          user_id: string | null
          workspace_id: string
        }
        Insert: {
          action: string
          changes?: Json | null
          created_at?: string
          entity: string
          entity_id?: string | null
          id?: string
          user_id?: string | null
          workspace_id: string
        }
        Update: {
          action?: string
          changes?: Json | null
          created_at?: string
          entity?: string
          entity_id?: string | null
          id?: string
          user_id?: string | null
          workspace_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "audit_logs_workspace_id_fkey"
            columns: ["workspace_id"]
            isOneToOne: false
            referencedRelation: "workspaces"
            referencedColumns: ["id"]
          },
        ]
      }
      categories: {
        Row: {
          created_at: string
          id: string
          name: string
          workspace_id: string
        }
        Insert: {
          created_at?: string
          id?: string
          name: string
          workspace_id: string
        }
        Update: {
          created_at?: string
          id?: string
          name?: string
          workspace_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "categories_workspace_id_fkey"
            columns: ["workspace_id"]
            isOneToOne: false
            referencedRelation: "workspaces"
            referencedColumns: ["id"]
          },
        ]
      }
      discrepancies: {
        Row: {
          adjustment_movement_id: string | null
          code: string
          created_at: string
          created_by: string | null
          declared_qty: number
          description: string | null
          difference: number
          discrepancy_type: Database["public"]["Enums"]["discrepancy_type"]
          handover_id: string
          handover_item_id: string | null
          id: string
          product_id: string
          purchase_order_id: string
          received_qty: number
          resolution_notes: string | null
          resolved_at: string | null
          resolved_by: string | null
          status: Database["public"]["Enums"]["discrepancy_status"]
          supplier_id: string
          updated_at: string
          value: number
          workspace_id: string
        }
        Insert: {
          adjustment_movement_id?: string | null
          code?: string
          created_at?: string
          created_by?: string | null
          declared_qty: number
          description?: string | null
          difference: number
          discrepancy_type: Database["public"]["Enums"]["discrepancy_type"]
          handover_id: string
          handover_item_id?: string | null
          id?: string
          product_id: string
          purchase_order_id: string
          received_qty: number
          resolution_notes?: string | null
          resolved_at?: string | null
          resolved_by?: string | null
          status?: Database["public"]["Enums"]["discrepancy_status"]
          supplier_id: string
          updated_at?: string
          value?: number
          workspace_id: string
        }
        Update: {
          adjustment_movement_id?: string | null
          code?: string
          created_at?: string
          created_by?: string | null
          declared_qty?: number
          description?: string | null
          difference?: number
          discrepancy_type?: Database["public"]["Enums"]["discrepancy_type"]
          handover_id?: string
          handover_item_id?: string | null
          id?: string
          product_id?: string
          purchase_order_id?: string
          received_qty?: number
          resolution_notes?: string | null
          resolved_at?: string | null
          resolved_by?: string | null
          status?: Database["public"]["Enums"]["discrepancy_status"]
          supplier_id?: string
          updated_at?: string
          value?: number
          workspace_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "discrepancies_adjustment_movement_id_fkey"
            columns: ["adjustment_movement_id"]
            isOneToOne: false
            referencedRelation: "stock_movements"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "discrepancies_handover_id_fkey"
            columns: ["handover_id"]
            isOneToOne: false
            referencedRelation: "handovers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "discrepancies_handover_item_id_fkey"
            columns: ["handover_item_id"]
            isOneToOne: false
            referencedRelation: "handover_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "discrepancies_product_id_fkey"
            columns: ["product_id"]
            isOneToOne: false
            referencedRelation: "products"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "discrepancies_purchase_order_id_fkey"
            columns: ["purchase_order_id"]
            isOneToOne: false
            referencedRelation: "purchase_orders"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "discrepancies_supplier_id_fkey"
            columns: ["supplier_id"]
            isOneToOne: false
            referencedRelation: "suppliers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "discrepancies_workspace_id_fkey"
            columns: ["workspace_id"]
            isOneToOne: false
            referencedRelation: "workspaces"
            referencedColumns: ["id"]
          },
        ]
      }
      discrepancy_events: {
        Row: {
          created_at: string
          discrepancy_id: string
          from_status: Database["public"]["Enums"]["discrepancy_status"] | null
          id: string
          note: string | null
          to_status: Database["public"]["Enums"]["discrepancy_status"]
          user_id: string | null
          workspace_id: string
        }
        Insert: {
          created_at?: string
          discrepancy_id: string
          from_status?: Database["public"]["Enums"]["discrepancy_status"] | null
          id?: string
          note?: string | null
          to_status: Database["public"]["Enums"]["discrepancy_status"]
          user_id?: string | null
          workspace_id: string
        }
        Update: {
          created_at?: string
          discrepancy_id?: string
          from_status?: Database["public"]["Enums"]["discrepancy_status"] | null
          id?: string
          note?: string | null
          to_status?: Database["public"]["Enums"]["discrepancy_status"]
          user_id?: string | null
          workspace_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "discrepancy_events_discrepancy_id_fkey"
            columns: ["discrepancy_id"]
            isOneToOne: false
            referencedRelation: "discrepancies"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "discrepancy_events_workspace_id_fkey"
            columns: ["workspace_id"]
            isOneToOne: false
            referencedRelation: "workspaces"
            referencedColumns: ["id"]
          },
        ]
      }
      handover_events: {
        Row: {
          created_at: string
          detail: string | null
          event: string
          handover_id: string
          id: string
          user_id: string | null
          workspace_id: string
        }
        Insert: {
          created_at?: string
          detail?: string | null
          event: string
          handover_id: string
          id?: string
          user_id?: string | null
          workspace_id: string
        }
        Update: {
          created_at?: string
          detail?: string | null
          event?: string
          handover_id?: string
          id?: string
          user_id?: string | null
          workspace_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "handover_events_handover_id_fkey"
            columns: ["handover_id"]
            isOneToOne: false
            referencedRelation: "handovers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "handover_events_workspace_id_fkey"
            columns: ["workspace_id"]
            isOneToOne: false
            referencedRelation: "workspaces"
            referencedColumns: ["id"]
          },
        ]
      }
      handover_items: {
        Row: {
          condition: string | null
          damaged_qty: number | null
          declared_qty: number
          handover_id: string
          id: string
          notes: string | null
          product_id: string
          purchase_order_item_id: string
          received_qty: number | null
          workspace_id: string
        }
        Insert: {
          condition?: string | null
          damaged_qty?: number | null
          declared_qty: number
          handover_id: string
          id?: string
          notes?: string | null
          product_id: string
          purchase_order_item_id: string
          received_qty?: number | null
          workspace_id: string
        }
        Update: {
          condition?: string | null
          damaged_qty?: number | null
          declared_qty?: number
          handover_id?: string
          id?: string
          notes?: string | null
          product_id?: string
          purchase_order_item_id?: string
          received_qty?: number | null
          workspace_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "handover_items_handover_id_fkey"
            columns: ["handover_id"]
            isOneToOne: false
            referencedRelation: "handovers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "handover_items_product_id_fkey"
            columns: ["product_id"]
            isOneToOne: false
            referencedRelation: "products"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "handover_items_purchase_order_item_id_fkey"
            columns: ["purchase_order_item_id"]
            isOneToOne: false
            referencedRelation: "purchase_order_items"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "handover_items_workspace_id_fkey"
            columns: ["workspace_id"]
            isOneToOne: false
            referencedRelation: "workspaces"
            referencedColumns: ["id"]
          },
        ]
      }
      handovers: {
        Row: {
          arrived_at: string | null
          code: string
          created_at: string
          created_by: string | null
          dispatch_confirmed_at: string | null
          dispatch_date: string | null
          dispatch_reference: string | null
          id: string
          notes: string | null
          purchase_order_id: string
          received_at: string | null
          received_by: string | null
          receiving_notes: string | null
          status: Database["public"]["Enums"]["handover_status"]
          supplier_id: string
          updated_at: string
          workspace_id: string
        }
        Insert: {
          arrived_at?: string | null
          code?: string
          created_at?: string
          created_by?: string | null
          dispatch_confirmed_at?: string | null
          dispatch_date?: string | null
          dispatch_reference?: string | null
          id?: string
          notes?: string | null
          purchase_order_id: string
          received_at?: string | null
          received_by?: string | null
          receiving_notes?: string | null
          status?: Database["public"]["Enums"]["handover_status"]
          supplier_id: string
          updated_at?: string
          workspace_id: string
        }
        Update: {
          arrived_at?: string | null
          code?: string
          created_at?: string
          created_by?: string | null
          dispatch_confirmed_at?: string | null
          dispatch_date?: string | null
          dispatch_reference?: string | null
          id?: string
          notes?: string | null
          purchase_order_id?: string
          received_at?: string | null
          received_by?: string | null
          receiving_notes?: string | null
          status?: Database["public"]["Enums"]["handover_status"]
          supplier_id?: string
          updated_at?: string
          workspace_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "handovers_purchase_order_id_fkey"
            columns: ["purchase_order_id"]
            isOneToOne: false
            referencedRelation: "purchase_orders"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "handovers_supplier_id_fkey"
            columns: ["supplier_id"]
            isOneToOne: false
            referencedRelation: "suppliers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "handovers_workspace_id_fkey"
            columns: ["workspace_id"]
            isOneToOne: false
            referencedRelation: "workspaces"
            referencedColumns: ["id"]
          },
        ]
      }
      import_history: {
        Row: {
          created_at: string
          errors: Json
          filename: string
          id: string
          rows_imported: number
          rows_skipped: number
          rows_total: number
          user_id: string | null
          workspace_id: string
        }
        Insert: {
          created_at?: string
          errors?: Json
          filename: string
          id?: string
          rows_imported?: number
          rows_skipped?: number
          rows_total?: number
          user_id?: string | null
          workspace_id: string
        }
        Update: {
          created_at?: string
          errors?: Json
          filename?: string
          id?: string
          rows_imported?: number
          rows_skipped?: number
          rows_total?: number
          user_id?: string | null
          workspace_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "import_history_workspace_id_fkey"
            columns: ["workspace_id"]
            isOneToOne: false
            referencedRelation: "workspaces"
            referencedColumns: ["id"]
          },
        ]
      }
      notifications: {
        Row: {
          body: string | null
          created_at: string
          dedupe_key: string
          id: string
          kind: string
          link: string | null
          read_at: string | null
          title: string
          workspace_id: string
        }
        Insert: {
          body?: string | null
          created_at?: string
          dedupe_key: string
          id?: string
          kind: string
          link?: string | null
          read_at?: string | null
          title: string
          workspace_id: string
        }
        Update: {
          body?: string | null
          created_at?: string
          dedupe_key?: string
          id?: string
          kind?: string
          link?: string | null
          read_at?: string | null
          title?: string
          workspace_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "notifications_workspace_id_fkey"
            columns: ["workspace_id"]
            isOneToOne: false
            referencedRelation: "workspaces"
            referencedColumns: ["id"]
          },
        ]
      }
      products: {
        Row: {
          archived: boolean
          barcode: string | null
          category_id: string | null
          cost_price: number
          created_at: string
          description: string | null
          expiry_date: string | null
          id: string
          lead_time_days: number | null
          name: string
          quantity: number
          reorder_level: number
          safety_stock: number
          selling_price: number
          sku: string
          storage_notes: string | null
          supplier_id: string | null
          unit: string
          updated_at: string
          workspace_id: string
        }
        Insert: {
          archived?: boolean
          barcode?: string | null
          category_id?: string | null
          cost_price?: number
          created_at?: string
          description?: string | null
          expiry_date?: string | null
          id?: string
          lead_time_days?: number | null
          name: string
          quantity?: number
          reorder_level?: number
          safety_stock?: number
          selling_price?: number
          sku: string
          storage_notes?: string | null
          supplier_id?: string | null
          unit?: string
          updated_at?: string
          workspace_id: string
        }
        Update: {
          archived?: boolean
          barcode?: string | null
          category_id?: string | null
          cost_price?: number
          created_at?: string
          description?: string | null
          expiry_date?: string | null
          id?: string
          lead_time_days?: number | null
          name?: string
          quantity?: number
          reorder_level?: number
          safety_stock?: number
          selling_price?: number
          sku?: string
          storage_notes?: string | null
          supplier_id?: string | null
          unit?: string
          updated_at?: string
          workspace_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "products_category_id_fkey"
            columns: ["category_id"]
            isOneToOne: false
            referencedRelation: "categories"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "products_supplier_id_fkey"
            columns: ["supplier_id"]
            isOneToOne: false
            referencedRelation: "suppliers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "products_workspace_id_fkey"
            columns: ["workspace_id"]
            isOneToOne: false
            referencedRelation: "workspaces"
            referencedColumns: ["id"]
          },
        ]
      }
      profiles: {
        Row: {
          created_at: string
          email: string | null
          full_name: string | null
          id: string
          updated_at: string
        }
        Insert: {
          created_at?: string
          email?: string | null
          full_name?: string | null
          id: string
          updated_at?: string
        }
        Update: {
          created_at?: string
          email?: string | null
          full_name?: string | null
          id?: string
          updated_at?: string
        }
        Relationships: []
      }
      purchase_order_items: {
        Row: {
          id: string
          product_id: string
          purchase_order_id: string
          quantity_ordered: number
          quantity_received: number
          unit_cost: number
          workspace_id: string
        }
        Insert: {
          id?: string
          product_id: string
          purchase_order_id: string
          quantity_ordered: number
          quantity_received?: number
          unit_cost?: number
          workspace_id: string
        }
        Update: {
          id?: string
          product_id?: string
          purchase_order_id?: string
          quantity_ordered?: number
          quantity_received?: number
          unit_cost?: number
          workspace_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "purchase_order_items_product_id_fkey"
            columns: ["product_id"]
            isOneToOne: false
            referencedRelation: "products"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "purchase_order_items_purchase_order_id_fkey"
            columns: ["purchase_order_id"]
            isOneToOne: false
            referencedRelation: "purchase_orders"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "purchase_order_items_workspace_id_fkey"
            columns: ["workspace_id"]
            isOneToOne: false
            referencedRelation: "workspaces"
            referencedColumns: ["id"]
          },
        ]
      }
      purchase_orders: {
        Row: {
          created_at: string
          created_by: string | null
          expected_date: string | null
          id: string
          notes: string | null
          ordered_at: string | null
          po_number: string
          status: Database["public"]["Enums"]["po_status"]
          supplier_id: string
          updated_at: string
          workspace_id: string
        }
        Insert: {
          created_at?: string
          created_by?: string | null
          expected_date?: string | null
          id?: string
          notes?: string | null
          ordered_at?: string | null
          po_number: string
          status?: Database["public"]["Enums"]["po_status"]
          supplier_id: string
          updated_at?: string
          workspace_id: string
        }
        Update: {
          created_at?: string
          created_by?: string | null
          expected_date?: string | null
          id?: string
          notes?: string | null
          ordered_at?: string | null
          po_number?: string
          status?: Database["public"]["Enums"]["po_status"]
          supplier_id?: string
          updated_at?: string
          workspace_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "purchase_orders_supplier_id_fkey"
            columns: ["supplier_id"]
            isOneToOne: false
            referencedRelation: "suppliers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "purchase_orders_workspace_id_fkey"
            columns: ["workspace_id"]
            isOneToOne: false
            referencedRelation: "workspaces"
            referencedColumns: ["id"]
          },
        ]
      }
      stock_movements: {
        Row: {
          created_at: string
          discrepancy_id: string | null
          handover_id: string | null
          id: string
          movement_type: Database["public"]["Enums"]["movement_type"]
          notes: string | null
          previous_quantity: number
          product_id: string
          purchase_order_id: string | null
          quantity_change: number
          reason: string | null
          resulting_quantity: number
          unit_value: number | null
          user_id: string | null
          workspace_id: string
        }
        Insert: {
          created_at?: string
          discrepancy_id?: string | null
          handover_id?: string | null
          id?: string
          movement_type: Database["public"]["Enums"]["movement_type"]
          notes?: string | null
          previous_quantity: number
          product_id: string
          purchase_order_id?: string | null
          quantity_change: number
          reason?: string | null
          resulting_quantity: number
          unit_value?: number | null
          user_id?: string | null
          workspace_id: string
        }
        Update: {
          created_at?: string
          discrepancy_id?: string | null
          handover_id?: string | null
          id?: string
          movement_type?: Database["public"]["Enums"]["movement_type"]
          notes?: string | null
          previous_quantity?: number
          product_id?: string
          purchase_order_id?: string | null
          quantity_change?: number
          reason?: string | null
          resulting_quantity?: number
          unit_value?: number | null
          user_id?: string | null
          workspace_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "stock_movements_handover_id_fkey"
            columns: ["handover_id"]
            isOneToOne: false
            referencedRelation: "handovers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "stock_movements_product_id_fkey"
            columns: ["product_id"]
            isOneToOne: false
            referencedRelation: "products"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "stock_movements_purchase_order_id_fkey"
            columns: ["purchase_order_id"]
            isOneToOne: false
            referencedRelation: "purchase_orders"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "stock_movements_workspace_id_fkey"
            columns: ["workspace_id"]
            isOneToOne: false
            referencedRelation: "workspaces"
            referencedColumns: ["id"]
          },
        ]
      }
      suppliers: {
        Row: {
          address: string | null
          categories_supplied: string[]
          contact_person: string | null
          created_at: string
          email: string | null
          id: string
          lead_time_days: number
          name: string
          notes: string | null
          phone: string | null
          status: string
          updated_at: string
          workspace_id: string
        }
        Insert: {
          address?: string | null
          categories_supplied?: string[]
          contact_person?: string | null
          created_at?: string
          email?: string | null
          id?: string
          lead_time_days?: number
          name: string
          notes?: string | null
          phone?: string | null
          status?: string
          updated_at?: string
          workspace_id: string
        }
        Update: {
          address?: string | null
          categories_supplied?: string[]
          contact_person?: string | null
          created_at?: string
          email?: string | null
          id?: string
          lead_time_days?: number
          name?: string
          notes?: string | null
          phone?: string | null
          status?: string
          updated_at?: string
          workspace_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "suppliers_workspace_id_fkey"
            columns: ["workspace_id"]
            isOneToOne: false
            referencedRelation: "workspaces"
            referencedColumns: ["id"]
          },
        ]
      }
      workspace_members: {
        Row: {
          created_at: string
          id: string
          role: Database["public"]["Enums"]["workspace_role"]
          user_id: string
          workspace_id: string
        }
        Insert: {
          created_at?: string
          id?: string
          role?: Database["public"]["Enums"]["workspace_role"]
          user_id: string
          workspace_id: string
        }
        Update: {
          created_at?: string
          id?: string
          role?: Database["public"]["Enums"]["workspace_role"]
          user_id?: string
          workspace_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "workspace_members_workspace_id_fkey"
            columns: ["workspace_id"]
            isOneToOne: false
            referencedRelation: "workspaces"
            referencedColumns: ["id"]
          },
        ]
      }
      workspaces: {
        Row: {
          address: string | null
          business_type: string
          created_at: string
          created_by: string
          currency: string
          email: string
          id: string
          name: string
          owner_name: string
          phone: string | null
          timezone: string
          updated_at: string
        }
        Insert: {
          address?: string | null
          business_type?: string
          created_at?: string
          created_by: string
          currency?: string
          email?: string
          id?: string
          name: string
          owner_name?: string
          phone?: string | null
          timezone?: string
          updated_at?: string
        }
        Update: {
          address?: string | null
          business_type?: string
          created_at?: string
          created_by?: string
          currency?: string
          email?: string
          id?: string
          name?: string
          owner_name?: string
          phone?: string | null
          timezone?: string
          updated_at?: string
        }
        Relationships: []
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      _advance_handover: {
        Args: {
          p_at: string
          p_handover: string
          p_to: Database["public"]["Enums"]["handover_status"]
          p_user: string
        }
        Returns: undefined
      }
      _apply_movement: {
        Args: {
          p_at: string
          p_change: number
          p_disc: string
          p_handover: string
          p_notes: string
          p_po: string
          p_product: string
          p_reason: string
          p_type: Database["public"]["Enums"]["movement_type"]
          p_unit_value?: number
          p_user: string
          p_ws: string
        }
        Returns: string
      }
      _confirm_receipt: {
        Args: {
          p_at: string
          p_handover: string
          p_items: Json
          p_notes: string
          p_user: string
        }
        Returns: number
      }
      _create_handover: {
        Args: {
          p_at: string
          p_confirm: boolean
          p_date: string
          p_items: Json
          p_notes: string
          p_po: string
          p_ref: string
          p_user: string
        }
        Returns: string
      }
      _next_po_number: { Args: { p_ws: string }; Returns: string }
      _seed_demo: { Args: { p_user: string; p_ws: string }; Returns: undefined }
      _update_discrepancy: {
        Args: {
          p_adjust: number
          p_at: string
          p_id: string
          p_note: string
          p_status: Database["public"]["Enums"]["discrepancy_status"]
          p_user: string
        }
        Returns: undefined
      }
      add_member_by_email: {
        Args: {
          p_email: string
          p_role: Database["public"]["Enums"]["workspace_role"]
          p_ws: string
        }
        Returns: undefined
      }
      confirm_dispatch: { Args: { p_handover: string }; Returns: undefined }
      confirm_receipt: {
        Args: { p_handover: string; p_items: Json; p_notes: string }
        Returns: number
      }
      create_handover: {
        Args: {
          p_confirm: boolean
          p_date: string
          p_items: Json
          p_notes: string
          p_po: string
          p_ref: string
        }
        Returns: string
      }
      create_purchase_order: {
        Args: {
          p_expected: string
          p_items: Json
          p_notes: string
          p_status: Database["public"]["Enums"]["po_status"]
          p_supplier: string
          p_ws: string
        }
        Returns: string
      }
      create_workspace: { Args: { p: Json }; Returns: string }
      has_ws_role: {
        Args: {
          _roles: Database["public"]["Enums"]["workspace_role"][]
          _ws: string
        }
        Returns: boolean
      }
      mark_handover_arrived: {
        Args: { p_handover: string }
        Returns: undefined
      }
      record_stock_movement: {
        Args: {
          p_change: number
          p_notes?: string
          p_product: string
          p_reason: string
          p_type: Database["public"]["Enums"]["movement_type"]
        }
        Returns: string
      }
      refresh_notifications: { Args: { p_ws: string }; Returns: number }
      set_po_status: {
        Args: {
          p_po: string
          p_status: Database["public"]["Enums"]["po_status"]
        }
        Returns: undefined
      }
      update_discrepancy: {
        Args: {
          p_adjust?: number
          p_id: string
          p_note: string
          p_status: Database["public"]["Enums"]["discrepancy_status"]
        }
        Returns: undefined
      }
      user_workspace_ids: { Args: never; Returns: string[] }
    }
    Enums: {
      discrepancy_status: "open" | "under_review" | "resolved" | "closed"
      discrepancy_type:
        | "missing"
        | "excess"
        | "damaged"
        | "incorrect_product"
        | "other"
      handover_status:
        | "awaiting_dispatch"
        | "dispatched"
        | "awaiting_confirmation"
        | "confirmed"
        | "discrepancy_detected"
        | "resolved"
      movement_type:
        | "purchase_receipt"
        | "sale"
        | "return"
        | "adjustment"
        | "damage"
        | "discrepancy_correction"
      po_status:
        | "draft"
        | "ordered"
        | "partially_received"
        | "received"
        | "cancelled"
      workspace_role: "owner" | "manager" | "staff"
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
    Enums: {
      discrepancy_status: ["open", "under_review", "resolved", "closed"],
      discrepancy_type: [
        "missing",
        "excess",
        "damaged",
        "incorrect_product",
        "other",
      ],
      handover_status: [
        "awaiting_dispatch",
        "dispatched",
        "awaiting_confirmation",
        "confirmed",
        "discrepancy_detected",
        "resolved",
      ],
      movement_type: [
        "purchase_receipt",
        "sale",
        "return",
        "adjustment",
        "damage",
        "discrepancy_correction",
      ],
      po_status: [
        "draft",
        "ordered",
        "partially_received",
        "received",
        "cancelled",
      ],
      workspace_role: ["owner", "manager", "staff"],
    },
  },
} as const
