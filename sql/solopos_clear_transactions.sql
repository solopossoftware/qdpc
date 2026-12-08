-- ================================================================
--  CLEAR ALL TRANSACTIONS / ENTRIES  (keeps every item, product, tank,
--  unit, category, user, supplier, warehouse and setting)
--
--  Run in Supabase -> SQL Editor.  It is wrapped in ONE transaction, so
--  it either clears everything or nothing.  THERE IS NO UNDO - if you
--  need the old entries, take a backup first (Supabase -> Database ->
--  Backups), or export the CSV reports you want to keep.
--
--  PART 1  PRODUCTION app   -> deletes entries, keeps items + opening stock + plant settings
--  PART 2  STORE app        -> deletes GRN/GIN/transfers/requests/damage vouchers,
--                              resets every item's stock to its opening quantity
--  PART 3  Old Production tables (from the earlier version of the app) - optional,
--                              only runs if those tables still exist
--
--  Do not want one of the parts?  Delete that whole PART block before running.
-- ================================================================
begin;

-- ---------------------------------------------------------------
-- PART 1 - PRODUCTION APP
-- Stock ledger, daily production, consumption (3 MT / 3.8 MT), filling,
-- dispatch, material received (GRV), NSF transfer, utility, HDPE drums,
-- LABSA transfers.  Master items (with their opening stock), capacities,
-- categories and the plant norms stay exactly as they are.
-- ---------------------------------------------------------------
do $$
begin
  if to_regclass('public.prod_ops_records') is not null then
    delete from prod_ops_records
     where coll in ('ledger','production','fills','dispatch','nsf','util','cons','fill2','ltr','hdpe');
  end if;
end $$;

-- ---------------------------------------------------------------
-- PART 2 - STORE APP
-- Deletes all vouchers (items are lines of those vouchers and go with them),
-- then sets live stock back to the opening quantity of each item.
-- Items, racks, suppliers, warehouses, users and settings are NOT touched.
-- ---------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array[
    'gin_items','gin_vouchers',
    'purchase_items','purchases',
    'transfer_items','stock_transfers',
    'consumption_items','consumption_vouchers',
    'production_raw_materials','production_outputs','production_orders',
    'material_request_items','material_requests',
    'damaged_product_items','damaged_products'
  ] loop
    if to_regclass('public.'||t) is not null then
      execute format('delete from %I', t);
    end if;
  end loop;

  -- stock = opening quantity again
  if to_regclass('public.stock') is not null and to_regclass('public.items') is not null then
    update stock s set qty = coalesce(i.opening_qty, 0) from items i where i.id = s.item_id;
  end if;

  -- voucher numbers start again from 1
  if to_regclass('public.voucher_sequences') is not null then
    update voucher_sequences set last_seq = 0;
  end if;
end $$;

-- ---------------------------------------------------------------
-- PART 3 - OLD PRODUCTION TABLES (earlier version of the Production app).
-- Skipped automatically if they do not exist.
-- ---------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array[
    'prod_consumption_items','prod_consumptions','prod_orders',
    'prod_fills','prod_runs','prod_moves','prod_ledger','prod_audit'
  ] loop
    if to_regclass('public.'||t) is not null then
      execute format('delete from %I', t);
    end if;
  end loop;
  if to_regclass('public.prod_sequences') is not null then
    update prod_sequences set last_seq = 0;
  end if;
end $$;

commit;

-- Check (optional): should show 0 transactions and your items still there
select 'production entries left' as what, count(*)::text as n from prod_ops_records
 where coll in ('ledger','production','fills','dispatch','nsf','util','cons','fill2','ltr','hdpe')
union all select 'production items kept', count(*)::text from prod_ops_records where coll = 'items'
union all select 'store items kept', count(*)::text from items
union all select 'store GRN left', count(*)::text from purchases
union all select 'store GIN left', count(*)::text from gin_vouchers;
