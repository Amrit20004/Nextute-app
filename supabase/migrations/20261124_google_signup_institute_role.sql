-- Lets a brand-new Google sign-up choose "I run an institute" (email sign-up already offers this choice).
create or replace function public.protect_profile_role()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
begin
  if (new.role is distinct from old.role or new.is_blocked is distinct from old.is_blocked)
     and not public.is_admin()
     and coalesce(current_setting('nextute.allow_role_claim', true), '') <> 'on' then
    new.role := old.role; new.is_blocked := old.is_blocked;
  end if;
  return new;
end; $function$;

create or replace function public.claim_institute_role()
returns text language plpgsql security definer set search_path to 'public' as $function$
declare p profiles;
begin
  select * into p from profiles where id = auth.uid();
  if p.id is null then raise exception 'Not signed in'; end if;
  if p.role = 'institute' then return 'institute'; end if;
  if p.role <> 'student' or p.created_at < now() - interval '1 day'
     or exists(select 1 from institute_members where student_id = p.id)
     or exists(select 1 from course_enrollments where user_id = p.id) then
    raise exception 'Please contact Nextute support to switch this account to an institute account';
  end if;
  perform set_config('nextute.allow_role_claim', 'on', true);
  update profiles set role = 'institute' where id = p.id;
  perform set_config('nextute.allow_role_claim', '', true);
  return 'institute';
end; $function$;
revoke execute on function public.claim_institute_role() from anon;
