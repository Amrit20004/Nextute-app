-- Nextute App: mentors, mentorship purchases & sessions, richer courses,
-- institute visit analytics, listing deletion, in-app account deletion.
-- Additive: does not change existing website tables except new nullable course columns.

-- ===== Mentors catalogue =====
create table if not exists public.mentors (
  id uuid primary key default gen_random_uuid(),
  slug text unique not null,
  name text not null,
  photo_url text,
  college text,
  degree text,
  exam text not null default 'JEE' check (exam in ('JEE','NEET','Boards','Other')),
  achievement text,
  subjects text[] not null default '{}',
  languages text[] not null default '{Hindi,English}',
  bio text,
  highlights text[] not null default '{}',
  experience text,
  price_one_on_one int not null default 999,
  price_group int not null default 349,
  duration_days int not null default 30,
  duration_label text not null default 'per month',
  one_on_one_sessions int not null default 4,
  group_sessions int not null default 4,
  group_size int not null default 15,
  offers_one_on_one boolean not null default true,
  offers_group boolean not null default true,
  is_active boolean not null default true,
  sort_order int not null default 0,
  user_id uuid unique references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create table if not exists public.mentor_logins (
  mentor_id uuid primary key references public.mentors(id) on delete cascade,
  email text unique not null
);
alter table public.mentors enable row level security;
alter table public.mentor_logins enable row level security;

create or replace function public.is_mentor_of(p_mentor uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from mentors where id = p_mentor and user_id = auth.uid()); $$;

create policy "mentors read" on public.mentors for select to authenticated
  using (is_active or public.is_admin() or user_id = auth.uid());
create policy "mentors admin" on public.mentors for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy "mentors self update" on public.mentors for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "mentor logins admin" on public.mentor_logins for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- mentors may edit their bio/photo etc. but not prices, status or account link
create or replace function public.protect_mentor_fields() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    new.slug := old.slug; new.price_one_on_one := old.price_one_on_one; new.price_group := old.price_group;
    new.duration_days := old.duration_days; new.duration_label := old.duration_label; new.is_active := old.is_active;
    new.user_id := old.user_id; new.sort_order := old.sort_order; new.offers_one_on_one := old.offers_one_on_one;
    new.offers_group := old.offers_group; new.group_size := old.group_size;
    new.one_on_one_sessions := old.one_on_one_sessions; new.group_sessions := old.group_sessions;
  end if;
  return new;
end; $$;
create trigger mentors_protect before update on public.mentors for each row execute function public.protect_mentor_fields();

-- After login: if admin registered this email for a mentor, link the account and give it the mentor role
create or replace function public.link_mentor_account() returns uuid
language plpgsql security definer set search_path = public as $$
declare p profiles; m uuid;
begin
  select * into p from profiles where id = auth.uid();
  if p.id is null or p.email is null then return null; end if;
  select id into m from mentors where user_id = p.id;
  if m is not null then return m; end if;
  select l.mentor_id into m from mentor_logins l join mentors x on x.id = l.mentor_id
    where lower(l.email) = lower(p.email) and x.user_id is null;
  if m is null then return null; end if;
  update mentors set user_id = p.id where id = m;
  if p.role in ('student','mentor') then
    perform set_config('nextute.allow_role_claim', 'on', true);
    update profiles set role = 'mentor' where id = p.id;
    perform set_config('nextute.allow_role_claim', '', true);
  end if;
  return m;
end; $$;

-- ===== Mentorship purchases (created/activated only by the payments edge function) =====
create table if not exists public.mentorship_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  mentor_id uuid not null references public.mentors(id) on delete restrict,
  plan text not null check (plan in ('one_on_one','group')),
  amount int not null,
  status text not null default 'created' check (status in ('created','active','expired','cancelled','failed')),
  razorpay_order_id text unique,
  razorpay_payment_id text,
  starts_at timestamptz,
  ends_at timestamptz,
  student_name text, student_phone text, student_email text, class_level text, goal text,
  admin_note text,
  created_at timestamptz not null default now()
);
create index if not exists ms_user_idx on public.mentorship_subscriptions(user_id);
create index if not exists ms_mentor_idx on public.mentorship_subscriptions(mentor_id);
alter table public.mentorship_subscriptions enable row level security;
create policy "subs read" on public.mentorship_subscriptions for select to authenticated
  using (user_id = auth.uid() or public.is_admin() or (public.is_mentor_of(mentor_id) and status in ('active','expired')));
create policy "subs admin update" on public.mentorship_subscriptions for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

create table if not exists public.mentorship_sessions (
  id uuid primary key default gen_random_uuid(),
  mentor_id uuid not null references public.mentors(id) on delete cascade,
  subscription_id uuid references public.mentorship_subscriptions(id) on delete cascade,
  kind text not null default 'one_on_one' check (kind in ('one_on_one','group')),
  title text not null,
  starts_at timestamptz not null,
  duration_min int not null default 60,
  meeting_url text,
  notes text,
  status text not null default 'planned' check (status in ('planned','done','cancelled')),
  created_at timestamptz not null default now()
);
create index if not exists msess_mentor_idx on public.mentorship_sessions(mentor_id, starts_at);
alter table public.mentorship_sessions enable row level security;
create policy "sessions read" on public.mentorship_sessions for select to authenticated using (
  public.is_admin() or public.is_mentor_of(mentor_id)
  or exists(select 1 from mentorship_subscriptions s where s.id = subscription_id and s.user_id = auth.uid() and s.status in ('active','expired'))
  or (kind = 'group' and exists(select 1 from mentorship_subscriptions s where s.mentor_id = mentorship_sessions.mentor_id
        and s.user_id = auth.uid() and s.plan = 'group' and s.status = 'active')));
create policy "sessions manage" on public.mentorship_sessions for all to authenticated
  using (public.is_admin() or public.is_mentor_of(mentor_id)) with check (public.is_admin() or public.is_mentor_of(mentor_id));

-- ===== Courses: richer details (additive) =====
alter table public.courses add column if not exists description text;
alter table public.courses add column if not exists highlights text[] not null default '{}';
alter table public.courses add column if not exists cover_image text;
alter table public.courses add column if not exists duration_label text;
alter table public.courses add column if not exists exam text;
alter table public.courses add column if not exists language text;
alter table public.courses add column if not exists original_price int;

-- ===== Institute visit analytics =====
create table if not exists public.institute_view_log (
  id bigserial primary key,
  institute_id uuid not null references public.institutes(id) on delete cascade,
  viewer_id uuid,
  viewed_at timestamptz not null default now()
);
create index if not exists ivl_inst_time on public.institute_view_log(institute_id, viewed_at);
alter table public.institute_view_log enable row level security;

create or replace function public.increment_views(iid uuid) returns void
language sql security definer set search_path to 'public' as $$
  update public.institutes set views = views + 1 where id = iid and status = 'approved';
  insert into public.institute_view_log(institute_id, viewer_id)
    select iid, auth.uid() where exists(select 1 from public.institutes where id = iid and status = 'approved');
$$;

create or replace function public.institute_analytics(iid uuid) returns json
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_institute_owner(iid) then raise exception 'not allowed'; end if;
  return json_build_object(
    'total_views', (select views from institutes where id = iid),
    'views_30d', (select count(*) from institute_view_log where institute_id = iid and viewed_at > now() - interval '30 days'),
    'visitors_30d', (select count(distinct coalesce(viewer_id::text, id::text)) from institute_view_log where institute_id = iid and viewed_at > now() - interval '30 days'),
    'daily', (select coalesce(json_agg(json_build_object('day', d::date, 'views', coalesce(c, 0)) order by d), '[]'::json)
              from generate_series((now() - interval '29 days')::date, now()::date, interval '1 day') d
              left join (select viewed_at::date dd, count(*) c from institute_view_log where institute_id = iid and viewed_at > now() - interval '30 days' group by 1) x on x.dd = d::date),
    'enquiries_total', (select count(*) from queries where institute_id = iid),
    'enquiries_30d', (select count(*) from queries where institute_id = iid and created_at > now() - interval '30 days'),
    'shortlisted', (select count(*) from shortlists where institute_id = iid),
    'members', (select count(*) from institute_members where institute_id = iid and status = 'approved'),
    'reviews', (select count(*) from reviews where institute_id = iid),
    'rating', (select rating from institutes where id = iid));
end; $$;

create or replace function public.delete_my_institute(iid uuid) returns text
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_institute_owner(iid) then raise exception 'not allowed'; end if;
  delete from queries where institute_id = iid;
  delete from reviews where institute_id = iid;
  delete from shortlists where institute_id = iid;
  delete from partner_interest where institute_id = iid;
  delete from institutes where id = iid;
  return 'deleted';
end; $$;

-- ===== In-app account deletion (store requirement) =====
create or replace function public.delete_my_account()
returns text language plpgsql security definer set search_path to 'public' as $function$
declare uid uuid := auth.uid(); p profiles;
begin
  if uid is null then raise exception 'Not signed in'; end if;
  select * into p from profiles where id = uid;
  if p.role in ('admin','mentor')
     or exists(select 1 from institutes where owner_id = uid)
     or exists(select 1 from course_enrollments where user_id = uid and status = 'paid')
     or exists(select 1 from mentorship_subscriptions where user_id = uid and status in ('active','expired')) then
    insert into support_tickets(user_id, name, email, phone, category, subject, message)
    values (uid, coalesce(p.full_name, p.email), p.email, p.phone, 'Account', 'Account deletion request',
            'User requested account deletion from the app. Delete within 7 days (keep payment records as required).');
    return 'requested';
  end if;
  delete from auth.users where id = uid;
  return 'deleted';
end; $function$;

-- admin stats now include mentorship
create or replace function public.admin_stats() returns json
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  return json_build_object(
    'students', (select count(*) from profiles where role='student'),
    'institutes', (select count(*) from institutes where status='approved'),
    'pending', (select count(*) from institutes where status='pending'),
    'mentors', (select count(*) from mentors where is_active),
    'mentorship_active', (select count(*) from mentorship_subscriptions where status='active'),
    'mentorship_revenue', (select coalesce(sum(amount),0) from mentorship_subscriptions where status in ('active','expired')),
    'course_revenue', (select coalesce(sum(amount),0) from course_enrollments where status='paid'),
    'mentorship_new', (select count(*) from mentorship_requests where status='new'),
    'enrollments', (select count(*) from course_enrollments where status='paid'),
    'members', (select count(*) from institute_members where status='approved'),
    'tickets_open', (select count(*) from support_tickets where status='open'));
end; $$;

revoke execute on function public.delete_my_account() from anon;
revoke execute on function public.delete_my_institute(uuid) from anon;
revoke execute on function public.link_mentor_account() from anon;
revoke execute on function public.institute_analytics(uuid) from anon;
