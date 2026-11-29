
CREATE TYPE public.workspace_role AS ENUM ('owner','manager','staff');
CREATE TYPE public.movement_type AS ENUM ('purchase_receipt','sale','return','adjustment','damage','discrepancy_correction');
CREATE TYPE public.po_status AS ENUM ('draft','ordered','partially_received','received','cancelled');
CREATE TYPE public.handover_status AS ENUM ('awaiting_dispatch','dispatched','awaiting_confirmation','confirmed','discrepancy_detected','resolved');
CREATE TYPE public.discrepancy_type AS ENUM ('missing','excess','damaged','incorrect_product','other');
CREATE TYPE public.discrepancy_status AS ENUM ('open','under_review','resolved','closed');

-- profiles
CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name text,
  email text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE ON public.profiles TO authenticated;
GRANT ALL ON public.profiles TO service_role;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.handle_new_user() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  INSERT INTO public.profiles (id, full_name, email)
  VALUES (NEW.id, coalesce(NEW.raw_user_meta_data->>'full_name', NEW.raw_user_meta_data->>'name', split_part(NEW.email,'@',1)), NEW.email)
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END $$;
CREATE TRIGGER on_auth_user_created AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- workspaces
CREATE TABLE public.workspaces (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL CHECK (length(trim(name)) > 0),
  business_type text NOT NULL DEFAULT 'Retail',
  owner_name text NOT NULL DEFAULT '',
  email text NOT NULL DEFAULT '',
  phone text,
  address text,
  currency text NOT NULL DEFAULT 'INR',
  timezone text NOT NULL DEFAULT 'Asia/Kolkata',
  created_by uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, UPDATE ON public.workspaces TO authenticated;
GRANT ALL ON public.workspaces TO service_role;
ALTER TABLE public.workspaces ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.workspace_members (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role public.workspace_role NOT NULL DEFAULT 'staff',
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (workspace_id, user_id)
);
CREATE INDEX workspace_members_user_idx ON public.workspace_members (user_id, workspace_id);
GRANT SELECT, UPDATE, DELETE ON public.workspace_members TO authenticated;
GRANT ALL ON public.workspace_members TO service_role;
ALTER TABLE public.workspace_members ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.user_workspace_ids() RETURNS SETOF uuid
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT workspace_id FROM public.workspace_members WHERE user_id = auth.uid()
$$;
CREATE OR REPLACE FUNCTION public.has_ws_role(_ws uuid, _roles public.workspace_role[]) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.workspace_members WHERE workspace_id = _ws AND user_id = auth.uid() AND role = ANY(_roles))
$$;
REVOKE EXECUTE ON FUNCTION public.user_workspace_ids() FROM public, anon;
REVOKE EXECUTE ON FUNCTION public.has_ws_role(uuid, public.workspace_role[]) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.user_workspace_ids() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.has_ws_role(uuid, public.workspace_role[]) TO authenticated, service_role;

CREATE POLICY "Own profile or co-members read" ON public.profiles FOR SELECT TO authenticated
  USING (id = (select auth.uid()) OR id IN (SELECT user_id FROM public.workspace_members WHERE workspace_id IN (SELECT public.user_workspace_ids())));
CREATE POLICY "Insert own profile" ON public.profiles FOR INSERT TO authenticated WITH CHECK (id = (select auth.uid()));
CREATE POLICY "Update own profile" ON public.profiles FOR UPDATE TO authenticated USING (id = (select auth.uid())) WITH CHECK (id = (select auth.uid()));

CREATE POLICY "Members read workspace" ON public.workspaces FOR SELECT TO authenticated USING (id IN (SELECT public.user_workspace_ids()));
CREATE POLICY "Owners update workspace" ON public.workspaces FOR UPDATE TO authenticated
  USING (public.has_ws_role(id, ARRAY['owner']::public.workspace_role[])) WITH CHECK (public.has_ws_role(id, ARRAY['owner']::public.workspace_role[]));

CREATE POLICY "Members read memberships" ON public.workspace_members FOR SELECT TO authenticated USING (workspace_id IN (SELECT public.user_workspace_ids()));
CREATE POLICY "Owners update memberships" ON public.workspace_members FOR UPDATE TO authenticated
  USING (public.has_ws_role(workspace_id, ARRAY['owner']::public.workspace_role[]) AND user_id <> (select auth.uid()))
  WITH CHECK (public.has_ws_role(workspace_id, ARRAY['owner']::public.workspace_role[]));
CREATE POLICY "Owners remove members" ON public.workspace_members FOR DELETE TO authenticated
  USING (public.has_ws_role(workspace_id, ARRAY['owner']::public.workspace_role[]) AND user_id <> (select auth.uid()));

-- categories
CREATE TABLE public.categories (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  name text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (workspace_id, name)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.categories TO authenticated;
GRANT ALL ON public.categories TO service_role;
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Members read categories" ON public.categories FOR SELECT TO authenticated USING (workspace_id IN (SELECT public.user_workspace_ids()));
CREATE POLICY "Managers insert categories" ON public.categories FOR INSERT TO authenticated WITH CHECK (public.has_ws_role(workspace_id, ARRAY['owner','manager']::public.workspace_role[]));
CREATE POLICY "Managers update categories" ON public.categories FOR UPDATE TO authenticated USING (public.has_ws_role(workspace_id, ARRAY['owner','manager']::public.workspace_role[])) WITH CHECK (public.has_ws_role(workspace_id, ARRAY['owner','manager']::public.workspace_role[]));
CREATE POLICY "Managers delete categories" ON public.categories FOR DELETE TO authenticated USING (public.has_ws_role(workspace_id, ARRAY['owner','manager']::public.workspace_role[]));

-- suppliers
CREATE TABLE public.suppliers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  name text NOT NULL CHECK (length(trim(name)) > 0),
  contact_person text,
  email text,
  phone text,
  address text,
  notes text,
  categories_supplied text[] NOT NULL DEFAULT '{}',
  lead_time_days integer NOT NULL DEFAULT 7 CHECK (lead_time_days >= 0),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','archived')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX suppliers_ws_idx ON public.suppliers (workspace_id);
GRANT SELECT, INSERT, UPDATE ON public.suppliers TO authenticated;
GRANT ALL ON public.suppliers TO service_role;
ALTER TABLE public.suppliers ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Members read suppliers" ON public.suppliers FOR SELECT TO authenticated USING (workspace_id IN (SELECT public.user_workspace_ids()));
CREATE POLICY "Managers insert suppliers" ON public.suppliers FOR INSERT TO authenticated WITH CHECK (public.has_ws_role(workspace_id, ARRAY['owner','manager']::public.workspace_role[]));
CREATE POLICY "Managers update suppliers" ON public.suppliers FOR UPDATE TO authenticated USING (public.has_ws_role(workspace_id, ARRAY['owner','manager']::public.workspace_role[])) WITH CHECK (public.has_ws_role(workspace_id, ARRAY['owner','manager']::public.workspace_role[]));

-- products
CREATE TABLE public.products (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  name text NOT NULL CHECK (length(trim(name)) > 0),
  sku text NOT NULL,
  barcode text,
  description text,
  category_id uuid REFERENCES public.categories(id) ON DELETE SET NULL,
  supplier_id uuid REFERENCES public.suppliers(id) ON DELETE SET NULL,
  unit text NOT NULL DEFAULT 'pcs',
  cost_price numeric(12,2) NOT NULL DEFAULT 0 CHECK (cost_price >= 0),
  selling_price numeric(12,2) NOT NULL DEFAULT 0 CHECK (selling_price >= 0),
  quantity numeric(12,2) NOT NULL DEFAULT 0 CHECK (quantity >= 0),
  reorder_level numeric(12,2) NOT NULL DEFAULT 0 CHECK (reorder_level >= 0),
  safety_stock numeric(12,2) NOT NULL DEFAULT 0 CHECK (safety_stock >= 0),
  lead_time_days integer CHECK (lead_time_days >= 0),
  expiry_date date,
  storage_notes text,
  archived boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (workspace_id, sku)
);
CREATE INDEX products_category_idx ON public.products (category_id);
CREATE INDEX products_supplier_idx ON public.products (supplier_id);
GRANT SELECT, INSERT, UPDATE ON public.products TO authenticated;
GRANT ALL ON public.products TO service_role;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Members read products" ON public.products FOR SELECT TO authenticated USING (workspace_id IN (SELECT public.user_workspace_ids()));
CREATE POLICY "Managers insert products" ON public.products FOR INSERT TO authenticated WITH CHECK (public.has_ws_role(workspace_id, ARRAY['owner','manager']::public.workspace_role[]) AND quantity = 0);
CREATE POLICY "Managers update products" ON public.products FOR UPDATE TO authenticated USING (public.has_ws_role(workspace_id, ARRAY['owner','manager']::public.workspace_role[])) WITH CHECK (public.has_ws_role(workspace_id, ARRAY['owner','manager']::public.workspace_role[]));

-- quantity may only change through the ledger function
CREATE OR REPLACE FUNCTION public.guard_product_quantity() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.quantity IS DISTINCT FROM OLD.quantity AND coalesce(current_setting('stockflow.ledger', true),'') <> 'on' THEN
    RAISE EXCEPTION 'Stock quantity can only change through a recorded stock movement';
  END IF;
  NEW.updated_at := coalesce(nullif(current_setting('stockflow.at', true),'')::timestamptz, now());
  RETURN NEW;
END $$;
CREATE TRIGGER products_guard_qty BEFORE UPDATE ON public.products FOR EACH ROW EXECUTE FUNCTION public.guard_product_quantity();

-- purchase orders
CREATE TABLE public.purchase_orders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  po_number text NOT NULL,
  supplier_id uuid NOT NULL REFERENCES public.suppliers(id),
  status public.po_status NOT NULL DEFAULT 'draft',
  expected_date date,
  notes text,
  created_by uuid,
  ordered_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (workspace_id, po_number)
);
CREATE INDEX purchase_orders_supplier_idx ON public.purchase_orders (supplier_id);
CREATE INDEX purchase_orders_ws_idx ON public.purchase_orders (workspace_id, created_at DESC);
GRANT SELECT, UPDATE ON public.purchase_orders TO authenticated;
GRANT ALL ON public.purchase_orders TO service_role;
ALTER TABLE public.purchase_orders ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Members read POs" ON public.purchase_orders FOR SELECT TO authenticated USING (workspace_id IN (SELECT public.user_workspace_ids()));
CREATE POLICY "Managers update POs" ON public.purchase_orders FOR UPDATE TO authenticated USING (public.has_ws_role(workspace_id, ARRAY['owner','manager']::public.workspace_role[])) WITH CHECK (public.has_ws_role(workspace_id, ARRAY['owner','manager']::public.workspace_role[]));

CREATE TABLE public.purchase_order_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  purchase_order_id uuid NOT NULL REFERENCES public.purchase_orders(id) ON DELETE CASCADE,
  product_id uuid NOT NULL REFERENCES public.products(id),
  quantity_ordered numeric(12,2) NOT NULL CHECK (quantity_ordered > 0),
  quantity_received numeric(12,2) NOT NULL DEFAULT 0 CHECK (quantity_received >= 0),
  unit_cost numeric(12,2) NOT NULL DEFAULT 0 CHECK (unit_cost >= 0),
  UNIQUE (purchase_order_id, product_id)
);
CREATE INDEX poi_product_idx ON public.purchase_order_items (product_id);
GRANT SELECT ON public.purchase_order_items TO authenticated;
GRANT ALL ON public.purchase_order_items TO service_role;
ALTER TABLE public.purchase_order_items ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Members read PO items" ON public.purchase_order_items FOR SELECT TO authenticated USING (workspace_id IN (SELECT public.user_workspace_ids()));

-- handovers
CREATE SEQUENCE public.handover_code_seq START 2001;
CREATE TABLE public.handovers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  code text NOT NULL DEFAULT ('HO-' || nextval('public.handover_code_seq')),
  purchase_order_id uuid NOT NULL REFERENCES public.purchase_orders(id),
  supplier_id uuid NOT NULL REFERENCES public.suppliers(id),
  dispatch_reference text,
  dispatch_date date,
  status public.handover_status NOT NULL DEFAULT 'awaiting_dispatch',
  notes text,
  dispatch_confirmed_at timestamptz,
  arrived_at timestamptz,
  received_at timestamptz,
  received_by uuid,
  receiving_notes text,
  created_by uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (code)
);
CREATE INDEX handovers_po_idx ON public.handovers (purchase_order_id);
CREATE INDEX handovers_supplier_idx ON public.handovers (supplier_id);
CREATE INDEX handovers_ws_idx ON public.handovers (workspace_id, created_at DESC);
GRANT SELECT ON public.handovers TO authenticated;
GRANT ALL ON public.handovers TO service_role;
ALTER TABLE public.handovers ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Members read handovers" ON public.handovers FOR SELECT TO authenticated USING (workspace_id IN (SELECT public.user_workspace_ids()));

CREATE TABLE public.handover_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  handover_id uuid NOT NULL REFERENCES public.handovers(id) ON DELETE CASCADE,
  purchase_order_item_id uuid NOT NULL REFERENCES public.purchase_order_items(id),
  product_id uuid NOT NULL REFERENCES public.products(id),
  declared_qty numeric(12,2) NOT NULL CHECK (declared_qty >= 0),
  received_qty numeric(12,2) CHECK (received_qty >= 0),
  damaged_qty numeric(12,2) CHECK (damaged_qty >= 0),
  condition text,
  notes text
);
CREATE INDEX hi_handover_idx ON public.handover_items (handover_id);
CREATE INDEX hi_poi_idx ON public.handover_items (purchase_order_item_id);
CREATE INDEX hi_product_idx ON public.handover_items (product_id);
GRANT SELECT ON public.handover_items TO authenticated;
GRANT ALL ON public.handover_items TO service_role;
ALTER TABLE public.handover_items ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Members read handover items" ON public.handover_items FOR SELECT TO authenticated USING (workspace_id IN (SELECT public.user_workspace_ids()));

CREATE TABLE public.handover_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  handover_id uuid NOT NULL REFERENCES public.handovers(id) ON DELETE CASCADE,
  event text NOT NULL,
  detail text,
  user_id uuid,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX he_handover_idx ON public.handover_events (handover_id, created_at);
GRANT SELECT ON public.handover_events TO authenticated;
GRANT ALL ON public.handover_events TO service_role;
ALTER TABLE public.handover_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Members read handover events" ON public.handover_events FOR SELECT TO authenticated USING (workspace_id IN (SELECT public.user_workspace_ids()));

-- stock movements (append-only: no update/delete grants)
CREATE TABLE public.stock_movements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  product_id uuid NOT NULL REFERENCES public.products(id),
  movement_type public.movement_type NOT NULL,
  quantity_change numeric(12,2) NOT NULL CHECK (quantity_change <> 0),
  previous_quantity numeric(12,2) NOT NULL,
  resulting_quantity numeric(12,2) NOT NULL CHECK (resulting_quantity >= 0),
  unit_value numeric(12,2),
  purchase_order_id uuid REFERENCES public.purchase_orders(id),
  handover_id uuid REFERENCES public.handovers(id),
  discrepancy_id uuid,
  reason text,
  notes text,
  user_id uuid,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX sm_ws_created_idx ON public.stock_movements (workspace_id, created_at DESC);
CREATE INDEX sm_product_idx ON public.stock_movements (product_id, created_at DESC);
CREATE INDEX sm_po_idx ON public.stock_movements (purchase_order_id);
CREATE INDEX sm_handover_idx ON public.stock_movements (handover_id);
GRANT SELECT ON public.stock_movements TO authenticated;
GRANT ALL ON public.stock_movements TO service_role;
ALTER TABLE public.stock_movements ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Members read movements" ON public.stock_movements FOR SELECT TO authenticated USING (workspace_id IN (SELECT public.user_workspace_ids()));

-- discrepancies
CREATE SEQUENCE public.discrepancy_code_seq START 501;
CREATE TABLE public.discrepancies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  code text NOT NULL DEFAULT ('DSC-' || nextval('public.discrepancy_code_seq')) UNIQUE,
  handover_id uuid NOT NULL REFERENCES public.handovers(id),
  handover_item_id uuid REFERENCES public.handover_items(id),
  supplier_id uuid NOT NULL REFERENCES public.suppliers(id),
  purchase_order_id uuid NOT NULL REFERENCES public.purchase_orders(id),
  product_id uuid NOT NULL REFERENCES public.products(id),
  declared_qty numeric(12,2) NOT NULL,
  received_qty numeric(12,2) NOT NULL,
  difference numeric(12,2) NOT NULL,
  discrepancy_type public.discrepancy_type NOT NULL,
  description text,
  value numeric(12,2) NOT NULL DEFAULT 0,
  status public.discrepancy_status NOT NULL DEFAULT 'open',
  resolution_notes text,
  adjustment_movement_id uuid REFERENCES public.stock_movements(id),
  created_by uuid,
  resolved_by uuid,
  resolved_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX disc_ws_idx ON public.discrepancies (workspace_id, created_at DESC);
CREATE INDEX disc_handover_idx ON public.discrepancies (handover_id);
CREATE INDEX disc_hi_idx ON public.discrepancies (handover_item_id);
CREATE INDEX disc_supplier_idx ON public.discrepancies (supplier_id);
CREATE INDEX disc_po_idx ON public.discrepancies (purchase_order_id);
CREATE INDEX disc_product_idx ON public.discrepancies (product_id);
CREATE INDEX disc_adj_idx ON public.discrepancies (adjustment_movement_id);
GRANT SELECT ON public.discrepancies TO authenticated;
GRANT ALL ON public.discrepancies TO service_role;
ALTER TABLE public.discrepancies ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Members read discrepancies" ON public.discrepancies FOR SELECT TO authenticated USING (workspace_id IN (SELECT public.user_workspace_ids()));

CREATE TABLE public.discrepancy_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  discrepancy_id uuid NOT NULL REFERENCES public.discrepancies(id) ON DELETE CASCADE,
  from_status public.discrepancy_status,
  to_status public.discrepancy_status NOT NULL,
  note text,
  user_id uuid,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX de_disc_idx ON public.discrepancy_events (discrepancy_id, created_at);
GRANT SELECT ON public.discrepancy_events TO authenticated;
GRANT ALL ON public.discrepancy_events TO service_role;
ALTER TABLE public.discrepancy_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Members read discrepancy events" ON public.discrepancy_events FOR SELECT TO authenticated USING (workspace_id IN (SELECT public.user_workspace_ids()));

-- notifications
CREATE TABLE public.notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  kind text NOT NULL,
  title text NOT NULL,
  body text,
  link text,
  dedupe_key text NOT NULL,
  read_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (workspace_id, dedupe_key)
);
CREATE INDEX notif_ws_idx ON public.notifications (workspace_id, created_at DESC);
GRANT SELECT, UPDATE ON public.notifications TO authenticated;
GRANT ALL ON public.notifications TO service_role;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Members read notifications" ON public.notifications FOR SELECT TO authenticated USING (workspace_id IN (SELECT public.user_workspace_ids()));
CREATE POLICY "Members mark notifications" ON public.notifications FOR UPDATE TO authenticated USING (workspace_id IN (SELECT public.user_workspace_ids())) WITH CHECK (workspace_id IN (SELECT public.user_workspace_ids()));

-- audit logs
CREATE TABLE public.audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  user_id uuid,
  action text NOT NULL,
  entity text NOT NULL,
  entity_id uuid,
  changes jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX audit_ws_idx ON public.audit_logs (workspace_id, created_at DESC);
GRANT SELECT ON public.audit_logs TO authenticated;
GRANT ALL ON public.audit_logs TO service_role;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Owners and managers read audit" ON public.audit_logs FOR SELECT TO authenticated USING (public.has_ws_role(workspace_id, ARRAY['owner','manager']::public.workspace_role[]));

-- import history
CREATE TABLE public.import_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  filename text NOT NULL,
  rows_total integer NOT NULL DEFAULT 0,
  rows_imported integer NOT NULL DEFAULT 0,
  rows_skipped integer NOT NULL DEFAULT 0,
  errors jsonb NOT NULL DEFAULT '[]',
  user_id uuid,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX import_ws_idx ON public.import_history (workspace_id, created_at DESC);
GRANT SELECT, INSERT ON public.import_history TO authenticated;
GRANT ALL ON public.import_history TO service_role;
ALTER TABLE public.import_history ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Members read imports" ON public.import_history FOR SELECT TO authenticated USING (workspace_id IN (SELECT public.user_workspace_ids()));
CREATE POLICY "Managers log imports" ON public.import_history FOR INSERT TO authenticated WITH CHECK (public.has_ws_role(workspace_id, ARRAY['owner','manager']::public.workspace_role[]) AND user_id = (select auth.uid()));

-- generic audit trigger
CREATE OR REPLACE FUNCTION public.audit_row() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_new jsonb; v_old jsonb; v_diff jsonb; v_ws uuid;
BEGIN
  v_new := to_jsonb(NEW);
  v_ws := CASE WHEN TG_TABLE_NAME = 'workspaces' THEN NEW.id ELSE (v_new->>'workspace_id')::uuid END;
  IF TG_OP = 'INSERT' THEN
    v_diff := v_new - 'workspace_id' - 'created_at' - 'updated_at';
  ELSE
    v_old := to_jsonb(OLD);
    SELECT jsonb_object_agg(key, jsonb_build_object('from', v_old->key, 'to', value)) INTO v_diff
      FROM jsonb_each(v_new) WHERE (v_old->key) IS DISTINCT FROM value AND key NOT IN ('updated_at','quantity');
    IF v_diff IS NULL THEN RETURN NEW; END IF;
  END IF;
  INSERT INTO public.audit_logs (workspace_id, user_id, action, entity, entity_id, changes, created_at)
  VALUES (v_ws, auth.uid(), lower(TG_OP), TG_TABLE_NAME, NEW.id, v_diff, coalesce(nullif(current_setting('stockflow.at', true),'')::timestamptz, now()));
  RETURN NEW;
END $$;
CREATE TRIGGER audit_products AFTER INSERT OR UPDATE ON public.products FOR EACH ROW EXECUTE FUNCTION public.audit_row();
CREATE TRIGGER audit_suppliers AFTER INSERT OR UPDATE ON public.suppliers FOR EACH ROW EXECUTE FUNCTION public.audit_row();
CREATE TRIGGER audit_pos AFTER INSERT OR UPDATE ON public.purchase_orders FOR EACH ROW EXECUTE FUNCTION public.audit_row();
CREATE TRIGGER audit_handovers AFTER INSERT OR UPDATE ON public.handovers FOR EACH ROW EXECUTE FUNCTION public.audit_row();
CREATE TRIGGER audit_discrepancies AFTER INSERT OR UPDATE ON public.discrepancies FOR EACH ROW EXECUTE FUNCTION public.audit_row();
CREATE TRIGGER audit_workspaces AFTER UPDATE ON public.workspaces FOR EACH ROW EXECUTE FUNCTION public.audit_row();
