# StockFlow completion specification for Lovable

This document is an implementation handoff for the database changes and end-to-end features that cannot be safely completed by direct GitHub edits under the repository's AGENTS.md rules. This is a specification, NOT a migration. Apply changes in Lovable, review RLS and generated types, then integrate the generated schema/types.

## Required end-user flows
1. Authenticate before entering the workspace (email/password sign-in, registration, sign-out, session restoration, password reset, clear error handling). Do not expose another user's workspace.
2. First-time setup: choose language (at minimum English, Hindi, Marathi), business name, currency, and create or import inventory. Keep language selection available in Settings.
3. Overview: today's revenue, bill count, items sold, low-stock count, recent bills, and inventory status. Empty state for a genuinely empty workspace; no demo records.
4. Inventory: persisted products, SKU/barcode, category, units, cost and selling price, quantity, reorder threshold, create/edit/archive, CSV import/export, search.
5. Billing: product search, cart and quantity controls, prevent checkout if any item is insufficient, calculate totals, save bill/items, atomically deduct stock, and print a formatted receipt. Stock must not go negative and failed bill saves must not partially deduct stock.
6. Sales tracker: date filters, product quantity ranking, revenue ranking, and products with zero/low sales in the selected period. Base calculations only on persisted bill items.
7. Alerts: configurable threshold per product (either explicit quantity or clearly defined percentage of target capacity), low-stock and out-of-stock status, dashboard alerts and notifications.

## Database work required
Create durable tables for bills and bill line-items, with workspace ownership, unique bill number per workspace, timestamps, price snapshots, quantity, and totals. Use foreign keys to products and workspace. Define an RPC/transactional function for checkout that validates workspace access and stock, inserts the bill and line-items, and deducts all items atomically while recording stock movements. Prevent race conditions/overselling using transactional locking or equivalent. Add indexes for bill dates, workspace and item lookups. Review and implement RLS policies for every new table/function and existing workspace/products tables. Ensure authenticated users can access only workspaces they are members of; do not rely on frontend filters for security.

Generated Supabase types must be regenerated after schema deployment. Never put privileged service keys in browser code.

## Completion and validation
- Test registration, sign-in, session reload, sign-out, and unauthorized access.
- Test new-workspace onboarding, empty inventory, CSV import, and product edits.
- Test checkout of multiple items, receipt printing, and stock deduction.
- Test insufficient stock, duplicate submission, concurrent checkout, and rollback on failure.
- Test alerts, dashboard totals, analytics periods, and language persistence.
- Verify no demo/fake data is displayed.
