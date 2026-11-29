
CREATE INDEX discrepancy_events_ws_idx ON public.discrepancy_events (workspace_id);
CREATE INDEX handover_events_ws_idx ON public.handover_events (workspace_id);
CREATE INDEX handover_items_ws_idx ON public.handover_items (workspace_id);
CREATE INDEX poi_ws_idx ON public.purchase_order_items (workspace_id);

-- internal: the only path that changes product quantity
CREATE OR REPLACE FUNCTION public._apply_movement(
  p_ws uuid, p_product uuid, p_type public.movement_type, p_change numeric,
  p_reason text, p_notes text, p_user uuid, p_po uuid, p_handover uuid, p_disc uuid, p_at timestamptz, p_unit_value numeric DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_prev numeric; v_new numeric; v_id uuid; v_cost numeric; v_price numeric;
BEGIN
  IF p_change = 0 THEN RAISE EXCEPTION 'Quantity change cannot be zero'; END IF;
  SELECT quantity, cost_price, selling_price INTO v_prev, v_cost, v_price FROM public.products WHERE id = p_product AND workspace_id = p_ws FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Product not found in this workspace'; END IF;
  v_new := v_prev + p_change;
  IF v_new < 0 THEN RAISE EXCEPTION 'Insufficient stock: % available, change of % requested', v_prev, p_change; END IF;
  PERFORM set_config('stockflow.ledger', 'on', true);
  PERFORM set_config('stockflow.at', p_at::text, true);
  UPDATE public.products SET quantity = v_new WHERE id = p_product;
  PERFORM set_config('stockflow.ledger', 'off', true);
  INSERT INTO public.stock_movements (workspace_id, product_id, movement_type, quantity_change, previous_quantity, resulting_quantity,
    unit_value, purchase_order_id, handover_id, discrepancy_id, reason, notes, user_id, created_at)
  VALUES (p_ws, p_product, p_type, p_change, v_prev, v_new,
    coalesce(p_unit_value, CASE WHEN p_type = 'sale' THEN v_price ELSE v_cost END), p_po, p_handover, p_disc, p_reason, p_notes, p_user, p_at)
  RETURNING id INTO v_id;
  RETURN v_id;
END $$;

-- public: record a manual movement (sale, return, adjustment, damage)
CREATE OR REPLACE FUNCTION public.record_stock_movement(
  p_product uuid, p_type public.movement_type, p_change numeric, p_reason text, p_notes text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_ws uuid; v_id uuid;
BEGIN
  SELECT workspace_id INTO v_ws FROM public.products WHERE id = p_product;
  IF v_ws IS NULL OR NOT public.has_ws_role(v_ws, ARRAY['owner','manager','staff']::public.workspace_role[]) THEN
    RAISE EXCEPTION 'Not allowed';
  END IF;
  IF p_type NOT IN ('sale','return','adjustment','damage') THEN RAISE EXCEPTION 'Use the handover workflow for receipts and discrepancy corrections'; END IF;
  IF p_type IN ('sale','damage') AND p_change >= 0 THEN RAISE EXCEPTION 'Sales and damage must reduce stock'; END IF;
  IF p_type = 'return' AND p_change <= 0 THEN RAISE EXCEPTION 'Returns must increase stock'; END IF;
  IF p_type IN ('adjustment','damage') AND coalesce(trim(p_reason),'') = '' THEN RAISE EXCEPTION 'A reason is required'; END IF;
  v_id := public._apply_movement(v_ws, p_product, p_type, p_change, p_reason, p_notes, auth.uid(), NULL, NULL, NULL, now());
  INSERT INTO public.audit_logs (workspace_id, user_id, action, entity, entity_id, changes)
  VALUES (v_ws, auth.uid(), 'stock_' || p_type::text, 'products', p_product, jsonb_build_object('quantity_change', p_change, 'reason', p_reason, 'movement_id', v_id));
  RETURN v_id;
END $$;

-- purchase orders
CREATE OR REPLACE FUNCTION public._next_po_number(p_ws uuid) RETURNS text LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  SELECT 'PO-' || (1001 + coalesce(max(nullif(regexp_replace(po_number, '\D', '', 'g'), '')::int) - 1000, 0))::text
  FROM public.purchase_orders WHERE workspace_id = p_ws
$$;

CREATE OR REPLACE FUNCTION public.create_purchase_order(
  p_ws uuid, p_supplier uuid, p_expected date, p_notes text, p_status public.po_status, p_items jsonb
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_id uuid; v_item jsonb;
BEGIN
  IF NOT public.has_ws_role(p_ws, ARRAY['owner','manager']::public.workspace_role[]) THEN RAISE EXCEPTION 'Only owners and managers can create purchase orders'; END IF;
  IF p_status NOT IN ('draft','ordered') THEN RAISE EXCEPTION 'New orders must be draft or ordered'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.suppliers WHERE id = p_supplier AND workspace_id = p_ws) THEN RAISE EXCEPTION 'Supplier not found'; END IF;
  IF jsonb_array_length(coalesce(p_items,'[]')) = 0 THEN RAISE EXCEPTION 'Add at least one product'; END IF;
  INSERT INTO public.purchase_orders (workspace_id, po_number, supplier_id, status, expected_date, notes, created_by, ordered_at)
  VALUES (p_ws, public._next_po_number(p_ws), p_supplier, p_status, p_expected, p_notes, auth.uid(), CASE WHEN p_status = 'ordered' THEN now() END)
  RETURNING id INTO v_id;
  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    IF NOT EXISTS (SELECT 1 FROM public.products WHERE id = (v_item->>'product_id')::uuid AND workspace_id = p_ws) THEN RAISE EXCEPTION 'Product not found'; END IF;
    INSERT INTO public.purchase_order_items (workspace_id, purchase_order_id, product_id, quantity_ordered, unit_cost)
    VALUES (p_ws, v_id, (v_item->>'product_id')::uuid, (v_item->>'quantity')::numeric, (v_item->>'unit_cost')::numeric);
  END LOOP;
  RETURN v_id;
END $$;

CREATE OR REPLACE FUNCTION public.set_po_status(p_po uuid, p_status public.po_status) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_po public.purchase_orders;
BEGIN
  SELECT * INTO v_po FROM public.purchase_orders WHERE id = p_po FOR UPDATE;
  IF NOT FOUND OR NOT public.has_ws_role(v_po.workspace_id, ARRAY['owner','manager']::public.workspace_role[]) THEN RAISE EXCEPTION 'Not allowed'; END IF;
  IF p_status = 'ordered' AND v_po.status <> 'draft' THEN RAISE EXCEPTION 'Only drafts can be placed'; END IF;
  IF p_status = 'cancelled' AND (v_po.status NOT IN ('draft','ordered') OR EXISTS (SELECT 1 FROM public.handovers WHERE purchase_order_id = p_po AND status <> 'awaiting_dispatch')) THEN
    RAISE EXCEPTION 'Orders with dispatched or received goods cannot be cancelled';
  END IF;
  IF p_status NOT IN ('ordered','cancelled') THEN RAISE EXCEPTION 'Received statuses are set by the handover workflow'; END IF;
  UPDATE public.purchase_orders SET status = p_status, ordered_at = CASE WHEN p_status = 'ordered' THEN now() ELSE ordered_at END, updated_at = now() WHERE id = p_po;
END $$;

-- handovers
CREATE OR REPLACE FUNCTION public._create_handover(
  p_po uuid, p_ref text, p_date date, p_notes text, p_items jsonb, p_confirm boolean, p_user uuid, p_at timestamptz
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_po public.purchase_orders; v_id uuid; v_item jsonb; v_poi public.purchase_order_items;
BEGIN
  SELECT * INTO v_po FROM public.purchase_orders WHERE id = p_po;
  IF NOT FOUND THEN RAISE EXCEPTION 'Purchase order not found'; END IF;
  IF v_po.status NOT IN ('ordered','partially_received') THEN RAISE EXCEPTION 'Handovers can only be created for ordered or partially received POs'; END IF;
  IF jsonb_array_length(coalesce(p_items,'[]')) = 0 THEN RAISE EXCEPTION 'Declare at least one item'; END IF;
  INSERT INTO public.handovers (workspace_id, purchase_order_id, supplier_id, dispatch_reference, dispatch_date, status, notes, dispatch_confirmed_at, created_by, created_at, updated_at)
  VALUES (v_po.workspace_id, p_po, v_po.supplier_id, p_ref, p_date, CASE WHEN p_confirm THEN 'dispatched' ELSE 'awaiting_dispatch' END::public.handover_status,
    p_notes, CASE WHEN p_confirm THEN p_at END, p_user, p_at, p_at)
  RETURNING id INTO v_id;
  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    SELECT * INTO v_poi FROM public.purchase_order_items WHERE id = (v_item->>'po_item_id')::uuid AND purchase_order_id = p_po;
    IF NOT FOUND THEN RAISE EXCEPTION 'Item does not belong to this purchase order'; END IF;
    IF (v_item->>'declared_qty')::numeric <= 0 THEN CONTINUE; END IF;
    INSERT INTO public.handover_items (workspace_id, handover_id, purchase_order_item_id, product_id, declared_qty)
    VALUES (v_po.workspace_id, v_id, v_poi.id, v_poi.product_id, (v_item->>'declared_qty')::numeric);
  END LOOP;
  IF NOT EXISTS (SELECT 1 FROM public.handover_items WHERE handover_id = v_id) THEN RAISE EXCEPTION 'Declare at least one item with quantity above zero'; END IF;
  INSERT INTO public.handover_events (workspace_id, handover_id, event, detail, user_id, created_at) VALUES
    (v_po.workspace_id, v_id, 'created', 'Handover created for ' || v_po.po_number, p_user, p_at),
    (v_po.workspace_id, v_id, 'dispatch_declared', 'Supplier declared ' || (SELECT count(*) FROM public.handover_items WHERE handover_id = v_id) || ' item line(s), ref ' || coalesce(p_ref,'—'), p_user, p_at);
  IF p_confirm THEN
    INSERT INTO public.handover_events (workspace_id, handover_id, event, detail, user_id, created_at) VALUES (v_po.workspace_id, v_id, 'dispatch_confirmed', 'Dispatch confirmed', p_user, p_at);
  END IF;
  RETURN v_id;
END $$;

CREATE OR REPLACE FUNCTION public.create_handover(p_po uuid, p_ref text, p_date date, p_notes text, p_items jsonb, p_confirm boolean)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_ws uuid;
BEGIN
  SELECT workspace_id INTO v_ws FROM public.purchase_orders WHERE id = p_po;
  IF v_ws IS NULL OR NOT public.has_ws_role(v_ws, ARRAY['owner','manager']::public.workspace_role[]) THEN RAISE EXCEPTION 'Only owners and managers can declare dispatches'; END IF;
  RETURN public._create_handover(p_po, p_ref, p_date, p_notes, p_items, p_confirm, auth.uid(), now());
END $$;

CREATE OR REPLACE FUNCTION public._advance_handover(p_handover uuid, p_to public.handover_status, p_user uuid, p_at timestamptz) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_h public.handovers;
BEGIN
  SELECT * INTO v_h FROM public.handovers WHERE id = p_handover FOR UPDATE;
  IF p_to = 'dispatched' THEN
    IF v_h.status <> 'awaiting_dispatch' THEN RAISE EXCEPTION 'Handover is not awaiting dispatch'; END IF;
    UPDATE public.handovers SET status = 'dispatched', dispatch_confirmed_at = p_at, dispatch_date = coalesce(dispatch_date, p_at::date), updated_at = p_at WHERE id = p_handover;
    INSERT INTO public.handover_events (workspace_id, handover_id, event, detail, user_id, created_at) VALUES (v_h.workspace_id, p_handover, 'dispatch_confirmed', 'Dispatch confirmed', p_user, p_at);
  ELSIF p_to = 'awaiting_confirmation' THEN
    IF v_h.status <> 'dispatched' THEN RAISE EXCEPTION 'Only dispatched handovers can be marked as arrived'; END IF;
    UPDATE public.handovers SET status = 'awaiting_confirmation', arrived_at = p_at, updated_at = p_at WHERE id = p_handover;
    INSERT INTO public.handover_events (workspace_id, handover_id, event, detail, user_id, created_at) VALUES (v_h.workspace_id, p_handover, 'arrived', 'Goods arrived, awaiting receiving confirmation', p_user, p_at);
  ELSE RAISE EXCEPTION 'Unsupported transition'; END IF;
END $$;

CREATE OR REPLACE FUNCTION public.confirm_dispatch(p_handover uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_ws uuid;
BEGIN
  SELECT workspace_id INTO v_ws FROM public.handovers WHERE id = p_handover;
  IF v_ws IS NULL OR NOT public.has_ws_role(v_ws, ARRAY['owner','manager']::public.workspace_role[]) THEN RAISE EXCEPTION 'Not allowed'; END IF;
  PERFORM public._advance_handover(p_handover, 'dispatched', auth.uid(), now());
END $$;

CREATE OR REPLACE FUNCTION public.mark_handover_arrived(p_handover uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_ws uuid;
BEGIN
  SELECT workspace_id INTO v_ws FROM public.handovers WHERE id = p_handover;
  IF v_ws IS NULL OR NOT public.has_ws_role(v_ws, ARRAY['owner','manager','staff']::public.workspace_role[]) THEN RAISE EXCEPTION 'Not allowed'; END IF;
  PERFORM public._advance_handover(p_handover, 'awaiting_confirmation', auth.uid(), now());
END $$;

CREATE OR REPLACE FUNCTION public._confirm_receipt(p_handover uuid, p_items jsonb, p_notes text, p_user uuid, p_at timestamptz)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_h public.handovers; v_item jsonb; r record; v_good numeric; v_count int := 0; v_po public.purchase_orders; v_disc uuid;
BEGIN
  SELECT * INTO v_h FROM public.handovers WHERE id = p_handover FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Handover not found'; END IF;
  IF v_h.status NOT IN ('dispatched','awaiting_confirmation') THEN RAISE EXCEPTION 'Handover is not awaiting receiving confirmation'; END IF;
  SELECT * INTO v_po FROM public.purchase_orders WHERE id = v_h.purchase_order_id FOR UPDATE;
  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    IF (v_item->>'received_qty') IS NULL OR (v_item->>'received_qty')::numeric < 0 THEN RAISE EXCEPTION 'Enter a received quantity for every item'; END IF;
    IF coalesce((v_item->>'damaged_qty')::numeric,0) < 0 OR coalesce((v_item->>'damaged_qty')::numeric,0) > (v_item->>'received_qty')::numeric THEN
      RAISE EXCEPTION 'Damaged quantity must be between 0 and the received quantity';
    END IF;
    UPDATE public.handover_items SET received_qty = (v_item->>'received_qty')::numeric, damaged_qty = coalesce((v_item->>'damaged_qty')::numeric,0),
      condition = coalesce(nullif(v_item->>'condition',''),'good'), notes = nullif(v_item->>'notes','')
    WHERE id = (v_item->>'id')::uuid AND handover_id = p_handover;
  END LOOP;
  IF EXISTS (SELECT 1 FROM public.handover_items WHERE handover_id = p_handover AND received_qty IS NULL) THEN RAISE EXCEPTION 'Every declared item must be confirmed'; END IF;

  FOR r IN SELECT hi.*, poi.unit_cost, p.name AS product_name FROM public.handover_items hi
    JOIN public.purchase_order_items poi ON poi.id = hi.purchase_order_item_id JOIN public.products p ON p.id = hi.product_id
    WHERE hi.handover_id = p_handover LOOP
    IF r.condition = 'incorrect_product' THEN
      v_good := 0;
      INSERT INTO public.discrepancies (workspace_id, handover_id, handover_item_id, supplier_id, purchase_order_id, product_id, declared_qty, received_qty, difference, discrepancy_type, description, value, created_by, created_at, updated_at)
      VALUES (v_h.workspace_id, p_handover, r.id, v_h.supplier_id, v_h.purchase_order_id, r.product_id, r.declared_qty, 0, -r.declared_qty, 'incorrect_product',
        'Wrong product delivered instead of ' || r.product_name, r.declared_qty * r.unit_cost, p_user, p_at, p_at) RETURNING id INTO v_disc;
      INSERT INTO public.discrepancy_events (workspace_id, discrepancy_id, to_status, note, user_id, created_at) VALUES (v_h.workspace_id, v_disc, 'open', 'Detected automatically at receiving', p_user, p_at);
      v_count := v_count + 1;
    ELSE
      v_good := r.received_qty - coalesce(r.damaged_qty,0);
      IF r.received_qty <> r.declared_qty THEN
        INSERT INTO public.discrepancies (workspace_id, handover_id, handover_item_id, supplier_id, purchase_order_id, product_id, declared_qty, received_qty, difference, discrepancy_type, description, value, created_by, created_at, updated_at)
        VALUES (v_h.workspace_id, p_handover, r.id, v_h.supplier_id, v_h.purchase_order_id, r.product_id, r.declared_qty, r.received_qty, r.received_qty - r.declared_qty,
          CASE WHEN r.received_qty < r.declared_qty THEN 'missing' ELSE 'excess' END::public.discrepancy_type,
          CASE WHEN r.received_qty < r.declared_qty THEN (r.declared_qty - r.received_qty) || ' fewer ' || r.product_name || ' received than declared'
               ELSE (r.received_qty - r.declared_qty) || ' more ' || r.product_name || ' received than declared' END,
          abs(r.received_qty - r.declared_qty) * r.unit_cost, p_user, p_at, p_at) RETURNING id INTO v_disc;
        INSERT INTO public.discrepancy_events (workspace_id, discrepancy_id, to_status, note, user_id, created_at) VALUES (v_h.workspace_id, v_disc, 'open', 'Detected automatically at receiving', p_user, p_at);
        v_count := v_count + 1;
      END IF;
      IF coalesce(r.damaged_qty,0) > 0 THEN
        INSERT INTO public.discrepancies (workspace_id, handover_id, handover_item_id, supplier_id, purchase_order_id, product_id, declared_qty, received_qty, difference, discrepancy_type, description, value, created_by, created_at, updated_at)
        VALUES (v_h.workspace_id, p_handover, r.id, v_h.supplier_id, v_h.purchase_order_id, r.product_id, r.declared_qty, r.received_qty, -r.damaged_qty, 'damaged',
          r.damaged_qty || ' ' || r.product_name || ' received damaged', r.damaged_qty * r.unit_cost, p_user, p_at, p_at) RETURNING id INTO v_disc;
        INSERT INTO public.discrepancy_events (workspace_id, discrepancy_id, to_status, note, user_id, created_at) VALUES (v_h.workspace_id, v_disc, 'open', 'Detected automatically at receiving', p_user, p_at);
        v_count := v_count + 1;
      END IF;
    END IF;
    IF v_good > 0 THEN
      PERFORM public._apply_movement(v_h.workspace_id, r.product_id, 'purchase_receipt', v_good, 'Received via ' || v_h.code, NULL, p_user, v_h.purchase_order_id, p_handover, NULL, p_at, r.unit_cost);
      UPDATE public.purchase_order_items SET quantity_received = quantity_received + v_good WHERE id = r.purchase_order_item_id;
    END IF;
  END LOOP;

  UPDATE public.handovers SET status = CASE WHEN v_count > 0 THEN 'discrepancy_detected' ELSE 'confirmed' END::public.handover_status,
    received_at = p_at, received_by = p_user, receiving_notes = p_notes, updated_at = p_at WHERE id = p_handover;
  INSERT INTO public.handover_events (workspace_id, handover_id, event, detail, user_id, created_at)
  VALUES (v_h.workspace_id, p_handover, 'receiving_confirmed', 'Receiving confirmed independently', p_user, p_at);
  IF v_count > 0 THEN
    INSERT INTO public.handover_events (workspace_id, handover_id, event, detail, user_id, created_at)
    VALUES (v_h.workspace_id, p_handover, 'discrepancy_detected', v_count || ' discrepancy record(s) raised', p_user, p_at);
    INSERT INTO public.notifications (workspace_id, kind, title, body, link, dedupe_key, created_at)
    VALUES (v_h.workspace_id, 'discrepancy', v_count || ' discrepancies on ' || v_h.code, 'Declared and received quantities differ for ' || v_po.po_number, '/handovers/' || p_handover, 'disc-ho:' || p_handover, p_at)
    ON CONFLICT DO NOTHING;
  END IF;
  UPDATE public.purchase_orders SET status = CASE
      WHEN NOT EXISTS (SELECT 1 FROM public.purchase_order_items WHERE purchase_order_id = v_po.id AND quantity_received < quantity_ordered) THEN 'received'
      WHEN EXISTS (SELECT 1 FROM public.purchase_order_items WHERE purchase_order_id = v_po.id AND quantity_received > 0) THEN 'partially_received'
      ELSE status END::public.po_status, updated_at = p_at
  WHERE id = v_po.id;
  RETURN v_count;
END $$;

CREATE OR REPLACE FUNCTION public.confirm_receipt(p_handover uuid, p_items jsonb, p_notes text) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_ws uuid;
BEGIN
  SELECT workspace_id INTO v_ws FROM public.handovers WHERE id = p_handover;
  IF v_ws IS NULL OR NOT public.has_ws_role(v_ws, ARRAY['owner','manager','staff']::public.workspace_role[]) THEN RAISE EXCEPTION 'Not allowed'; END IF;
  RETURN public._confirm_receipt(p_handover, p_items, p_notes, auth.uid(), now());
END $$;

-- discrepancies
CREATE OR REPLACE FUNCTION public._update_discrepancy(p_id uuid, p_status public.discrepancy_status, p_note text, p_adjust numeric, p_user uuid, p_at timestamptz)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_d public.discrepancies; v_mov uuid;
BEGIN
  SELECT * INTO v_d FROM public.discrepancies WHERE id = p_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Discrepancy not found'; END IF;
  IF v_d.status = 'closed' THEN RAISE EXCEPTION 'Closed discrepancies cannot be changed'; END IF;
  IF p_adjust IS NOT NULL AND p_adjust <> 0 THEN
    IF v_d.adjustment_movement_id IS NOT NULL THEN RAISE EXCEPTION 'A stock correction is already linked'; END IF;
    v_mov := public._apply_movement(v_d.workspace_id, v_d.product_id, 'discrepancy_correction', p_adjust, 'Correction for ' || v_d.code, p_note, p_user, v_d.purchase_order_id, v_d.handover_id, v_d.id, p_at);
  END IF;
  UPDATE public.discrepancies SET status = p_status,
    resolution_notes = CASE WHEN p_status IN ('resolved','closed') AND coalesce(p_note,'') <> '' THEN p_note ELSE resolution_notes END,
    resolved_by = CASE WHEN p_status IN ('resolved','closed') THEN p_user ELSE resolved_by END,
    resolved_at = CASE WHEN p_status IN ('resolved','closed') THEN p_at ELSE resolved_at END,
    adjustment_movement_id = coalesce(v_mov, adjustment_movement_id), updated_at = p_at
  WHERE id = p_id;
  INSERT INTO public.discrepancy_events (workspace_id, discrepancy_id, from_status, to_status, note, user_id, created_at)
  VALUES (v_d.workspace_id, p_id, v_d.status, p_status, concat_ws(' · ', nullif(p_note,''), CASE WHEN v_mov IS NOT NULL THEN 'Stock corrected by ' || p_adjust END), p_user, p_at);
  IF p_status IN ('resolved','closed') AND NOT EXISTS (SELECT 1 FROM public.discrepancies WHERE handover_id = v_d.handover_id AND status IN ('open','under_review')) THEN
    UPDATE public.handovers SET status = 'resolved', updated_at = p_at WHERE id = v_d.handover_id AND status = 'discrepancy_detected';
    IF FOUND THEN
      INSERT INTO public.handover_events (workspace_id, handover_id, event, detail, user_id, created_at) VALUES (v_d.workspace_id, v_d.handover_id, 'resolved', 'All discrepancies resolved', p_user, p_at);
    END IF;
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.update_discrepancy(p_id uuid, p_status public.discrepancy_status, p_note text, p_adjust numeric DEFAULT NULL) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_ws uuid;
BEGIN
  SELECT workspace_id INTO v_ws FROM public.discrepancies WHERE id = p_id;
  IF v_ws IS NULL OR NOT public.has_ws_role(v_ws, ARRAY['owner','manager']::public.workspace_role[]) THEN RAISE EXCEPTION 'Only owners and managers can review discrepancies'; END IF;
  PERFORM public._update_discrepancy(p_id, p_status, p_note, p_adjust, auth.uid(), now());
END $$;

-- notifications
CREATE OR REPLACE FUNCTION public.refresh_notifications(p_ws uuid) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_week text := to_char(now(), 'IYYY-IW'); v_n int := 0; v_c int;
BEGIN
  IF NOT public.has_ws_role(p_ws, ARRAY['owner','manager','staff']::public.workspace_role[]) THEN RAISE EXCEPTION 'Not allowed'; END IF;
  INSERT INTO public.notifications (workspace_id, kind, title, body, link, dedupe_key)
  SELECT p_ws, 'out_of_stock', name || ' is out of stock', 'SKU ' || sku || ' has 0 ' || unit || ' left.', '/inventory/' || id, 'oos:' || id || ':' || v_week
  FROM public.products WHERE workspace_id = p_ws AND NOT archived AND quantity = 0 ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS v_c = ROW_COUNT; v_n := v_n + v_c;
  INSERT INTO public.notifications (workspace_id, kind, title, body, link, dedupe_key)
  SELECT p_ws, 'low_stock', name || ' is running low', quantity || ' ' || unit || ' left (reorder level ' || reorder_level || '). See replenishment.', '/replenishment', 'low:' || id || ':' || v_week
  FROM public.products WHERE workspace_id = p_ws AND NOT archived AND quantity > 0 AND quantity <= reorder_level ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS v_c = ROW_COUNT; v_n := v_n + v_c;
  INSERT INTO public.notifications (workspace_id, kind, title, body, link, dedupe_key)
  SELECT p_ws, 'overdue_po', po.po_number || ' is overdue', 'Expected ' || to_char(po.expected_date, 'DD Mon') || ' from ' || s.name, '/purchase-orders/' || po.id, 'po-overdue:' || po.id
  FROM public.purchase_orders po JOIN public.suppliers s ON s.id = po.supplier_id
  WHERE po.workspace_id = p_ws AND po.status IN ('ordered','partially_received') AND po.expected_date < current_date ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS v_c = ROW_COUNT; v_n := v_n + v_c;
  INSERT INTO public.notifications (workspace_id, kind, title, body, link, dedupe_key)
  SELECT p_ws, 'incoming', h.code || ' dispatched by ' || s.name, 'Goods are on the way. Confirm quantities on arrival.', '/handovers/' || h.id, 'ho-incoming:' || h.id
  FROM public.handovers h JOIN public.suppliers s ON s.id = h.supplier_id WHERE h.workspace_id = p_ws AND h.status = 'dispatched' ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS v_c = ROW_COUNT; v_n := v_n + v_c;
  INSERT INTO public.notifications (workspace_id, kind, title, body, link, dedupe_key)
  SELECT p_ws, 'pending_confirmation', h.code || ' awaiting receiving confirmation', 'Count the goods and confirm received quantities.', '/handovers/' || h.id, 'ho-pending:' || h.id
  FROM public.handovers h WHERE h.workspace_id = p_ws AND h.status = 'awaiting_confirmation' ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS v_c = ROW_COUNT; v_n := v_n + v_c;
  INSERT INTO public.notifications (workspace_id, kind, title, body, link, dedupe_key)
  SELECT p_ws, 'discrepancy', d.code || ' needs review', d.description, '/discrepancies/' || d.id, 'disc:' || d.id
  FROM public.discrepancies d WHERE d.workspace_id = p_ws AND d.status = 'open' ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS v_c = ROW_COUNT; v_n := v_n + v_c;
  RETURN v_n;
END $$;

-- members
CREATE OR REPLACE FUNCTION public.add_member_by_email(p_ws uuid, p_email text, p_role public.workspace_role) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_user uuid;
BEGIN
  IF NOT public.has_ws_role(p_ws, ARRAY['owner']::public.workspace_role[]) THEN RAISE EXCEPTION 'Only owners can add members'; END IF;
  SELECT id INTO v_user FROM auth.users WHERE lower(email) = lower(trim(p_email));
  IF v_user IS NULL THEN RAISE EXCEPTION 'No StockFlow account uses that email. Ask them to sign up first.'; END IF;
  INSERT INTO public.workspace_members (workspace_id, user_id, role) VALUES (p_ws, v_user, p_role)
  ON CONFLICT (workspace_id, user_id) DO UPDATE SET role = EXCLUDED.role;
  INSERT INTO public.audit_logs (workspace_id, user_id, action, entity, entity_id, changes)
  VALUES (p_ws, auth.uid(), 'member_added', 'workspace_members', v_user, jsonb_build_object('email', p_email, 'role', p_role));
END $$;

-- demo data
CREATE OR REPLACE FUNCTION public._seed_demo(p_ws uuid, p_user uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  s uuid[] := '{}'; v_id uuid; c record; d int; v_at timestamptz; v_qty numeric; v_rate numeric; p record;
  po1 uuid; po2 uuid; po3 uuid; po4 uuid; po5 uuid; po6 uuid; po7 uuid; po8 uuid;
  h1 uuid; h2 uuid; h3 uuid; h4 uuid; h5 uuid; h6 uuid; h7 uuid;
  v_cat jsonb := '{}'; v_prod jsonb := '{}';
  FUNCTION_ALIAS int;
BEGIN
  PERFORM setseed(0.42);
  -- categories
  FOR c IN SELECT unnest(ARRAY['Dairy','Beverages','Staples','Snacks','Household','Personal Care']) AS name LOOP
    INSERT INTO public.categories (workspace_id, name) VALUES (p_ws, c.name) RETURNING id INTO v_id;
    v_cat := v_cat || jsonb_build_object(c.name, v_id);
  END LOOP;
  -- suppliers
  FOR c IN SELECT * FROM (VALUES
    (1,'FreshFields Dairy Co.','Ravi Menon','orders@freshfields.example','+91 98450 11201','14 Industrial Estate, Hosur Road, Bengaluru',2,ARRAY['Dairy']),
    (2,'Sunrise Beverages Pvt Ltd','Anita Desai','sales@sunrisebev.example','+91 98200 33415','Plot 22, MIDC Andheri East, Mumbai',5,ARRAY['Beverages']),
    (3,'GoldenGrain Staples','Harish Kumar','supply@goldengrain.example','+91 99001 45789','APMC Yard, Yeshwanthpur, Bengaluru',7,ARRAY['Staples']),
    (4,'CrunchTime Snacks','Meera Iyer','meera@crunchtime.example','+91 97400 56123','8 Peenya Phase 2, Bengaluru',4,ARRAY['Snacks']),
    (5,'CleanHome Supplies','Vikram Rao','vikram@cleanhome.example','+91 96860 77834','33 Whitefield Main Rd, Bengaluru',6,ARRAY['Household']),
    (6,'PureCare Personal Products','Sana Sheikh','trade@purecare.example','+91 95380 90112','5 Okhla Phase 1, New Delhi',8,ARRAY['Personal Care'])
  ) AS t(i,name,contact,email,phone,addr,lead,cats) ORDER BY i LOOP
    INSERT INTO public.suppliers (workspace_id, name, contact_person, email, phone, address, lead_time_days, categories_supplied, notes)
    VALUES (p_ws, c.name, c.contact, c.email, c.phone, c.addr, c.lead, c.cats, 'Demo supplier') RETURNING id INTO v_id;
    s := s || v_id;
  END LOOP;
  -- products (sku, name, category, supplier#, unit, cost, price, opening, rate/day, reorder, safety, barcode)
  CREATE TEMP TABLE _demo_p ON COMMIT DROP AS SELECT * FROM (VALUES
    ('DRY-001','Full Cream Milk 1L','Dairy',1,'ltr',54,66,90,9,40,20),
    ('DRY-002','Toned Milk 500ml','Dairy',1,'pcs',25,30,80,8,35,15),
    ('DRY-003','Salted Butter 500g','Dairy',1,'pcs',230,275,30,1.2,12,6),
    ('DRY-004','Fresh Paneer 200g','Dairy',1,'pcs',72,90,40,3,15,8),
    ('DRY-005','Greek Yogurt 400g','Dairy',1,'pcs',85,110,70,1.3,10,5),
    ('BEV-001','Mango Juice 1L','Beverages',2,'pcs',85,110,60,3,30,15),
    ('BEV-002','Sparkling Water 750ml','Beverages',2,'pcs',40,55,90,2.5,40,20),
    ('BEV-003','Cold Coffee Can 250ml','Beverages',2,'pcs',45,65,140,2,25,10),
    ('BEV-004','Green Tea 25 Bags','Beverages',2,'box',120,160,60,0.8,15,8),
    ('STP-001','Basmati Rice 5kg','Staples',3,'bag',480,590,40,1.2,15,8),
    ('STP-002','Whole Wheat Atta 10kg','Staples',3,'bag',390,465,35,1,12,6),
    ('STP-003','Toor Dal 1kg','Staples',3,'pcs',140,175,60,2,25,12),
    ('STP-004','Sunflower Oil 1L','Staples',3,'ltr',150,185,70,2.2,25,12),
    ('STP-005','Sugar 1kg','Staples',3,'pcs',42,52,120,2.5,30,15),
    ('SNK-001','Salted Potato Chips 100g','Snacks',4,'pcs',28,40,100,4,40,20),
    ('SNK-002','Masala Peanuts 200g','Snacks',4,'pcs',45,65,60,1.8,25,12),
    ('SNK-003','Chocolate Cookies 150g','Snacks',4,'pcs',38,55,80,2.5,30,15),
    ('SNK-004','Roasted Makhana 100g','Snacks',4,'pcs',95,130,30,0.7,10,5),
    ('HH-001','Dishwash Liquid 750ml','Household',5,'pcs',95,125,60,1,15,8),
    ('HH-002','Floor Cleaner 1L','Household',5,'pcs',110,145,40,0.6,12,6),
    ('HH-003','Laundry Detergent 2kg','Household',5,'bag',280,349,45,0.75,10,5),
    ('HH-004','Garbage Bags 30pcs','Household',5,'pack',60,85,50,0.7,15,8),
    ('PC-001','Herbal Shampoo 340ml','Personal Care',6,'pcs',165,215,35,0.5,12,6),
    ('PC-002','Bath Soap 4-Pack','Personal Care',6,'pack',120,160,85,1.3,20,10),
    ('PC-003','Toothpaste 150g','Personal Care',6,'pcs',70,95,50,0.6,18,9)
  ) AS t(sku,name,cat,sup,unit,cost,price,opening,rate,reorder,safety);
  FOR c IN SELECT * FROM _demo_p LOOP
    INSERT INTO public.products (workspace_id, name, sku, barcode, category_id, supplier_id, unit, cost_price, selling_price, reorder_level, safety_stock, description)
    VALUES (p_ws, c.name, c.sku, '890' || lpad((abs(hashtext(c.sku)) % 1000000000)::text, 10, '0'), (v_cat->>c.cat)::uuid, s[c.sup], c.unit, c.cost, c.price, c.reorder, c.safety, c.name || ' — demo catalogue item')
    RETURNING id INTO v_id;
    v_prod := v_prod || jsonb_build_object(c.sku, v_id);
    PERFORM public._apply_movement(p_ws, v_id, 'adjustment', c.opening, 'Opening stock count', 'Initial physical count', p_user, NULL, NULL, NULL, date_trunc('day', now()) - interval '60 days' + interval '8 hours');
  END LOOP;

  -- purchase orders (status set to ordered so handovers can attach)
  INSERT INTO public.purchase_orders (workspace_id, po_number, supplier_id, status, expected_date, notes, created_by, ordered_at, created_at, updated_at) VALUES
   (p_ws,'PO-1001',s[1],'ordered',current_date-43,'Fortnightly dairy restock',p_user,now()-interval '45 days',now()-interval '45 days',now()-interval '45 days') RETURNING id INTO po1;
  INSERT INTO public.purchase_orders (workspace_id, po_number, supplier_id, status, expected_date, notes, created_by, ordered_at, created_at, updated_at) VALUES
   (p_ws,'PO-1002',s[2],'ordered',current_date-35,'Summer beverage stock-up',p_user,now()-interval '38 days',now()-interval '38 days',now()-interval '38 days') RETURNING id INTO po2;
  INSERT INTO public.purchase_orders (workspace_id, po_number, supplier_id, status, expected_date, notes, created_by, ordered_at, created_at, updated_at) VALUES
   (p_ws,'PO-1003',s[3],'ordered',current_date-24,'Monthly staples',p_user,now()-interval '30 days',now()-interval '30 days',now()-interval '30 days') RETURNING id INTO po3;
  INSERT INTO public.purchase_orders (workspace_id, po_number, supplier_id, status, expected_date, notes, created_by, ordered_at, created_at, updated_at) VALUES
   (p_ws,'PO-1004',s[4],'ordered',current_date-8,'Snacks restock before festival week',p_user,now()-interval '12 days',now()-interval '12 days',now()-interval '12 days') RETURNING id INTO po4;
  INSERT INTO public.purchase_orders (workspace_id, po_number, supplier_id, status, expected_date, notes, created_by, ordered_at, created_at, updated_at) VALUES
   (p_ws,'PO-1005',s[1],'ordered',current_date,'Dairy top-up',p_user,now()-interval '2 days',now()-interval '2 days',now()-interval '2 days') RETURNING id INTO po5;
  INSERT INTO public.purchase_orders (workspace_id, po_number, supplier_id, status, expected_date, notes, created_by, ordered_at, created_at, updated_at) VALUES
   (p_ws,'PO-1006',s[6],'ordered',current_date+7,'Personal care replenishment',p_user,now()-interval '1 day',now()-interval '1 day',now()-interval '1 day') RETURNING id INTO po6;
  INSERT INTO public.purchase_orders (workspace_id, po_number, supplier_id, status, expected_date, notes, created_by, ordered_at, created_at, updated_at) VALUES
   (p_ws,'PO-1007',s[5],'ordered',current_date-3,'Household cleaning supplies',p_user,now()-interval '10 days',now()-interval '10 days',now()-interval '10 days') RETURNING id INTO po7;
  INSERT INTO public.purchase_orders (workspace_id, po_number, supplier_id, status, expected_date, notes, created_by, created_at, updated_at) VALUES
   (p_ws,'PO-1008',s[3],'draft',current_date+10,'Draft: sugar bulk order, awaiting price confirmation',p_user,now()-interval '1 day',now()-interval '1 day') RETURNING id INTO po8;

  INSERT INTO public.purchase_order_items (workspace_id, purchase_order_id, product_id, quantity_ordered, unit_cost)
  SELECT p_ws, x.po, (v_prod->>x.sku)::uuid, x.q, pr.cost FROM (VALUES
    (po1,'DRY-001',300),(po1,'DRY-002',250),(po1,'DRY-004',60),
    (po2,'BEV-001',120),(po2,'BEV-002',100),
    (po3,'STP-001',40),(po3,'STP-002',30),(po3,'STP-003',60),(po3,'STP-004',80),
    (po4,'SNK-001',200),(po4,'SNK-002',100),
    (po5,'DRY-001',200),(po5,'DRY-005',40),(po5,'DRY-003',30),
    (po6,'PC-002',60),(po6,'PC-001',24),
    (po7,'HH-003',30),(po7,'HH-001',40),
    (po8,'STP-005',100)
  ) AS x(po, sku, q) JOIN _demo_p pr ON pr.sku = x.sku;

  -- daily simulation: handovers on their days, then sales
  FOR d IN REVERSE 60..0 LOOP
    v_at := date_trunc('day', now()) - (d || ' days')::interval;
    IF d = 44 THEN h1 := public._create_handover(po1,'FF-DN-4471',(v_at)::date,'Morning route',
         (SELECT jsonb_agg(jsonb_build_object('po_item_id', id, 'declared_qty', quantity_ordered)) FROM public.purchase_order_items WHERE purchase_order_id = po1), true, p_user, v_at + interval '7 hours'); END IF;
    IF d = 43 THEN PERFORM public._confirm_receipt(h1, (SELECT jsonb_agg(jsonb_build_object('id', id, 'received_qty', declared_qty, 'damaged_qty', 0)) FROM public.handover_items WHERE handover_id = h1), 'All crates intact', p_user, v_at + interval '10 hours'); END IF;
    IF d = 36 THEN h2 := public._create_handover(po2,'SB-INV-88213',(v_at)::date,NULL,
         (SELECT jsonb_agg(jsonb_build_object('po_item_id', id, 'declared_qty', quantity_ordered)) FROM public.purchase_order_items WHERE purchase_order_id = po2), true, p_user, v_at + interval '9 hours'); END IF;
    IF d = 35 THEN PERFORM public._confirm_receipt(h2, (SELECT jsonb_agg(jsonb_build_object('id', hi.id, 'received_qty', CASE WHEN p.sku = 'BEV-001' THEN 110 ELSE hi.declared_qty END, 'damaged_qty', 0))
         FROM public.handover_items hi JOIN public.products p ON p.id = hi.product_id WHERE hi.handover_id = h2), 'One carton of mango juice missing from the pallet', p_user, v_at + interval '11 hours'); END IF;
    IF d = 30 THEN
      PERFORM public._update_discrepancy(id, 'under_review', 'Raised with Anita at Sunrise; awaiting their dispatch log', NULL, p_user, v_at + interval '12 hours') FROM public.discrepancies WHERE handover_id = h2;
    END IF;
    IF d = 28 THEN
      PERFORM public._update_discrepancy(id, 'resolved', 'Supplier issued credit note CN-2291 for 10 units', NULL, p_user, v_at + interval '15 hours') FROM public.discrepancies WHERE handover_id = h2;
    END IF;
    IF d = 26 THEN h3 := public._create_handover(po3,'GG-DC-1180',(v_at)::date,'Truck KA-04-7781',
         (SELECT jsonb_agg(jsonb_build_object('po_item_id', id, 'declared_qty', quantity_ordered)) FROM public.purchase_order_items WHERE purchase_order_id = po3), true, p_user, v_at + interval '8 hours'); END IF;
    IF d = 25 THEN PERFORM public._confirm_receipt(h3, (SELECT jsonb_agg(jsonb_build_object('id', hi.id, 'received_qty', hi.declared_qty, 'damaged_qty', CASE WHEN p.sku = 'STP-004' THEN 2 ELSE 0 END, 'condition', CASE WHEN p.sku = 'STP-004' THEN 'damaged' ELSE 'good' END))
         FROM public.handover_items hi JOIN public.products p ON p.id = hi.product_id WHERE hi.handover_id = h3), 'Two oil bottles leaking', p_user, v_at + interval '12 hours'); END IF;
    IF d = 22 THEN
      PERFORM public._update_discrepancy(id, 'closed', 'Minor transit damage written off; below supplier claim threshold', NULL, p_user, v_at + interval '10 hours') FROM public.discrepancies WHERE handover_id = h3;
    END IF;
    IF d = 8 THEN h4 := public._create_handover(po4,'CT-DSP-3302',(v_at)::date,'Partial dispatch: peanuts short at warehouse',
         (SELECT jsonb_agg(jsonb_build_object('po_item_id', hi.id, 'declared_qty', CASE WHEN p.sku = 'SNK-002' THEN 60 ELSE hi.quantity_ordered END))
          FROM public.purchase_order_items hi JOIN public.products p ON p.id = hi.product_id WHERE hi.purchase_order_id = po4), true, p_user, v_at + interval '9 hours'); END IF;
    IF d = 7 THEN PERFORM public._confirm_receipt(h4, (SELECT jsonb_agg(jsonb_build_object('id', hi.id, 'received_qty', CASE WHEN p.sku = 'SNK-001' THEN 180 ELSE hi.declared_qty END, 'damaged_qty', CASE WHEN p.sku = 'SNK-001' THEN 6 ELSE 0 END, 'condition', CASE WHEN p.sku = 'SNK-001' THEN 'damaged' ELSE 'good' END))
         FROM public.handover_items hi JOIN public.products p ON p.id = hi.product_id WHERE hi.handover_id = h4), 'Chips short by 20 and 6 packets crushed', p_user, v_at + interval '13 hours'); END IF;
    IF d = 5 THEN
      PERFORM public._update_discrepancy(id, 'under_review', 'Photos sent to CrunchTime', NULL, p_user, v_at + interval '10 hours') FROM public.discrepancies WHERE handover_id = h4 AND discrepancy_type = 'damaged';
    END IF;
    IF d = 4 THEN h7 := public._create_handover(po7,'CH-2024-551',(v_at)::date,NULL,
         (SELECT jsonb_agg(jsonb_build_object('po_item_id', id, 'declared_qty', quantity_ordered)) FROM public.purchase_order_items WHERE purchase_order_id = po7), true, p_user, v_at + interval '16 hours'); END IF;
    IF d = 1 THEN h6 := public._create_handover(po6,'PC-PRE-7710',NULL,'Supplier to confirm pickup slot',
         (SELECT jsonb_agg(jsonb_build_object('po_item_id', id, 'declared_qty', quantity_ordered)) FROM public.purchase_order_items WHERE purchase_order_id = po6), false, p_user, v_at + interval '14 hours'); END IF;
    IF d = 0 THEN
      h5 := public._create_handover(po5,'FF-DN-4630',(v_at)::date,'Early morning drop',
         (SELECT jsonb_agg(jsonb_build_object('po_item_id', id, 'declared_qty', quantity_ordered)) FROM public.purchase_order_items WHERE purchase_order_id = po5), true, p_user, v_at + interval '5 hours');
      PERFORM public._advance_handover(h5, 'awaiting_confirmation', p_user, v_at + interval '6 hours');
    END IF;
    -- sales
    FOR p IN SELECT dp.*, (v_prod->>dp.sku)::uuid AS pid FROM _demo_p dp LOOP
      v_rate := p.rate * CASE WHEN extract(isodow FROM v_at) IN (6,7) THEN 1.3 ELSE 1 END;
      v_qty := floor(v_rate * (0.5 + random()) + random());
      SELECT least(v_qty, quantity) INTO v_qty FROM public.products WHERE id = p.pid;
      IF v_qty > 0 AND (d > 0 OR extract(hour FROM now()) >= 12) THEN
        PERFORM public._apply_movement(p_ws, p.pid, 'sale', -v_qty, 'POS sale', NULL, p_user, NULL, NULL, NULL, v_at + interval '18 hours' + (floor(random()*180) || ' minutes')::interval);
      END IF;
    END LOOP;
    -- occasional returns and damage
    IF d IN (40, 18) THEN
      PERFORM public._apply_movement(p_ws, (v_prod->>'BEV-002')::uuid, 'return', 2, 'Customer return', 'Unopened, resaleable', p_user, NULL, NULL, NULL, v_at + interval '19 hours');
    END IF;
    IF d = 15 AND (SELECT quantity FROM public.products WHERE id = (v_prod->>'DRY-004')::uuid) >= 3 THEN
      PERFORM public._apply_movement(p_ws, (v_prod->>'DRY-004')::uuid, 'damage', -3, 'Damaged stock', 'Chiller failure overnight', p_user, NULL, NULL, NULL, v_at + interval '9 hours');
    END IF;
  END LOOP;
  PERFORM set_config('stockflow.at', '', true);
END $$;

CREATE OR REPLACE FUNCTION public.create_workspace(p jsonb) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_id uuid; v_user uuid := auth.uid();
BEGIN
  IF v_user IS NULL THEN RAISE EXCEPTION 'Sign in first'; END IF;
  IF coalesce(trim(p->>'name'),'') = '' THEN RAISE EXCEPTION 'Business name is required'; END IF;
  INSERT INTO public.workspaces (name, business_type, owner_name, email, phone, address, currency, timezone, created_by)
  VALUES (trim(p->>'name'), coalesce(nullif(p->>'business_type',''),'Retail'), coalesce(p->>'owner_name',''), coalesce(p->>'email',''),
    nullif(p->>'phone',''), nullif(p->>'address',''), coalesce(nullif(p->>'currency',''),'INR'), coalesce(nullif(p->>'timezone',''),'Asia/Kolkata'), v_user)
  RETURNING id INTO v_id;
  INSERT INTO public.workspace_members (workspace_id, user_id, role) VALUES (v_id, v_user, 'owner');
  INSERT INTO public.audit_logs (workspace_id, user_id, action, entity, entity_id, changes) VALUES (v_id, v_user, 'insert', 'workspaces', v_id, p - 'demo');
  IF coalesce((p->>'demo')::boolean, false) THEN PERFORM public._seed_demo(v_id, v_user); END IF;
  PERFORM public.refresh_notifications(v_id);
  RETURN v_id;
END $$;

-- lock down internals
DO $$ DECLARE f text; BEGIN
  FOREACH f IN ARRAY ARRAY[
    'public._apply_movement(uuid,uuid,public.movement_type,numeric,text,text,uuid,uuid,uuid,uuid,timestamptz,numeric)',
    'public._next_po_number(uuid)',
    'public._create_handover(uuid,text,date,text,jsonb,boolean,uuid,timestamptz)',
    'public._advance_handover(uuid,public.handover_status,uuid,timestamptz)',
    'public._confirm_receipt(uuid,jsonb,text,uuid,timestamptz)',
    'public._update_discrepancy(uuid,public.discrepancy_status,text,numeric,uuid,timestamptz)',
    'public._seed_demo(uuid,uuid)',
    'public.handle_new_user()', 'public.audit_row()'
  ] LOOP
    EXECUTE 'REVOKE EXECUTE ON FUNCTION ' || f || ' FROM public, anon, authenticated';
  END LOOP;
  FOREACH f IN ARRAY ARRAY[
    'public.record_stock_movement(uuid,public.movement_type,numeric,text,text)',
    'public.create_purchase_order(uuid,uuid,date,text,public.po_status,jsonb)',
    'public.set_po_status(uuid,public.po_status)',
    'public.create_handover(uuid,text,date,text,jsonb,boolean)',
    'public.confirm_dispatch(uuid)', 'public.mark_handover_arrived(uuid)',
    'public.confirm_receipt(uuid,jsonb,text)',
    'public.update_discrepancy(uuid,public.discrepancy_status,text,numeric)',
    'public.refresh_notifications(uuid)', 'public.add_member_by_email(uuid,text,public.workspace_role)',
    'public.create_workspace(jsonb)'
  ] LOOP
    EXECUTE 'REVOKE EXECUTE ON FUNCTION ' || f || ' FROM public, anon';
    EXECUTE 'GRANT EXECUTE ON FUNCTION ' || f || ' TO authenticated';
  END LOOP;
END $$;
