import { supabase } from "@/integrations/supabase/client";

export type InventoryItem = {
  id: string; workspace_id: string; name: string; sku: string; barcode?: string | null;
  quantity: number; unit: string; cost_price: number; selling_price: number;
  reorder_level: number; category_id?: string | null; supplier_id?: string | null;
};
export type WorkspaceContext = { workspaceId: string };

function requireWorkspace(ctx: WorkspaceContext) {
  if (!ctx?.workspaceId) throw new Error("Select a workspace first.");
  return ctx.workspaceId;
}

export async function listInventory(ctx: WorkspaceContext, search = "") {
  const workspaceId = requireWorkspace(ctx);
  let q = supabase.from("products").select("*").eq("workspace_id", workspaceId).eq("archived",false).order("name");
  if (search.trim()) q = q.or(`name.ilike.%${search.trim()}%,sku.ilike.%${search.trim()}%,barcode.ilike.%${search.trim()}%`);
  const { data, error } = await q;
  if (error) throw error;
  return data ?? [];
}
export async function createProduct(ctx: WorkspaceContext, item: Pick<InventoryItem,"name"|"sku"|"unit"|"cost_price"|"selling_price"|"quantity"|"reorder_level"> & Partial<InventoryItem>) {
  const workspace_id = requireWorkspace(ctx);
  if ("quantity" in item && Number(item.quantity)!==0) throw new Error("Create products at zero stock, then record a stock movement.");\n  const { data, error } = await supabase.from("products").insert({ ...item, quantity:0, workspace_id }).select().single();
  if (error) throw error; return data;
}
export async function updateProduct(ctx: WorkspaceContext, id: string, changes: Partial<InventoryItem>) {
  const workspace_id = requireWorkspace(ctx);
  const { data, error } = await supabase.from("products").update(changes).eq("workspace_id",workspace_id).eq("id",id).select().single();
  if (error) throw error; return data;
}
export async function archiveProduct(ctx: WorkspaceContext, id: string) {
  const workspace_id = requireWorkspace(ctx);
  const { error } = await supabase.from("products").update({ archived:true }).eq("workspace_id",workspace_id).eq("id",id);
  if (error) throw error;
}
export async function recordMovement(productId: string, type: "sale"|"return"|"adjustment"|"damage", change: number, reason: string, notes?: string) {
  if (!Number.isFinite(change) || change === 0) throw new Error("Movement quantity must be a non-zero number.");
  if ((type==="sale"||type==="damage") && change>=0) throw new Error("Sales and damage must decrease stock.");
  if (type==="return" && change<=0) throw new Error("Returns must increase stock.");
  if ((type==="adjustment"||type==="damage") && !reason.trim()) throw new Error("A reason is required.");
  const { data, error } = await supabase.rpc("record_stock_movement", { p_product: productId, p_type:type, p_change:change, p_reason:reason, p_notes:notes??null });
  if (error) throw error; return data;
}
export async function listSuppliers(ctx: WorkspaceContext) {
  const workspace_id = requireWorkspace(ctx);
  const {data,error}=await supabase.from("suppliers").select("*").eq("workspace_id",workspace_id).order("name");
  if(error)throw error;return data??[];
}
export async function saveSupplier(ctx: WorkspaceContext, supplier: Record<string,unknown>, id?:string) {
  const workspace_id=requireWorkspace(ctx);
  const q=id ? supabase.from("suppliers").update(supplier).eq("id",id).eq("workspace_id",workspace_id)
    : supabase.from("suppliers").insert({...supplier,workspace_id});
  const {data,error}=await q.select().single();if(error)throw error;return data;
}
export async function createPurchaseOrder(ctx: WorkspaceContext, supplierId:string, items:{product_id:string;quantity:number;unit_cost:number}[], expectedDate?:string, notes?:string, status:"draft"|"ordered"="draft") {
  const workspace_id=requireWorkspace(ctx);
  const {data,error}=await supabase.rpc("create_purchase_order",{p_ws:workspace_id,p_supplier:supplierId,p_expected:expectedDate??null,p_notes:notes??null,p_status:status,p_items:items});
  if(error)throw error;return data;
}
export async function changePurchaseOrderStatus(id:string,status:"ordered"|"cancelled") {
  const {error}=await supabase.rpc("set_po_status",{p_po:id,p_status:status});if(error)throw error;
}
export async function listLedger(ctx:WorkspaceContext,limit=100) {
  const workspace_id=requireWorkspace(ctx);
  const {data,error}=await supabase.from("stock_movements").select("*, products(name,sku)").eq("workspace_id",workspace_id).order("created_at",{ascending:false}).limit(limit);
  if(error)throw error;return data??[];
}
export async function listNotifications(ctx:WorkspaceContext) {
  const workspace_id=requireWorkspace(ctx);
  const {data,error}=await supabase.from("notifications").select("*").eq("workspace_id",workspace_id).order("created_at",{ascending:false});
  if(error)throw error;return data??[];
}
