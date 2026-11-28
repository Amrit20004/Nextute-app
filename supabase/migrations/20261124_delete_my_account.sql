-- In-app account deletion (required by Google Play and the App Store).
-- Related rows cascade or are set null by existing foreign keys.
create or replace function public.delete_my_account()
returns text language plpgsql security definer set search_path to 'public' as $function$
declare uid uuid := auth.uid(); p profiles;
begin
  if uid is null then raise exception 'Not signed in'; end if;
  select * into p from profiles where id = uid;
  if p.role = 'admin'
     or exists(select 1 from institutes where owner_id = uid)
     or exists(select 1 from course_enrollments where user_id = uid and status = 'paid') then
    insert into support_tickets(user_id, name, email, phone, category, subject, message)
    values (uid, coalesce(p.full_name, p.email), p.email, p.phone, 'Account', 'Account deletion request',
            'User requested account deletion from the app. Delete within 7 days (keep payment records as required).');
    return 'requested';
  end if;
  delete from auth.users where id = uid;
  return 'deleted';
end; $function$;
revoke execute on function public.delete_my_account() from anon;
