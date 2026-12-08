-- ================================================================
--  VIEW ONLY role for both apps (run once, safe to re-run)
--  Store app:       users.role gets the value 'View Only'
--  Production app:  prod_users.role accepts 'View Only'
--  Run the two parts one after the other in Supabase -> SQL Editor.
-- ================================================================

-- PART 1 - Store app
alter type user_role add value if not exists 'View Only';

-- PART 2 - Production app
do $$
declare c text;
begin
  for c in select conname from pg_constraint
           where conrelid = 'public.prod_users'::regclass and contype = 'c'
             and pg_get_constraintdef(oid) ilike '%role%'
  loop
    execute format('alter table prod_users drop constraint %I', c);
  end loop;
  alter table prod_users add constraint prod_users_role_check
    check (role in ('Super Admin','Manager','Operator','View Only'));
end $$;

notify pgrst, 'reload schema';
