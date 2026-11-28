-- Nextute App: institute classroom (members, lectures, notes, planner, tests) + mentorship requests.
-- Additive only: does not modify existing website tables.

-- ===== Membership =====
create table if not exists public.institute_members (
  id uuid primary key default gen_random_uuid(),
  institute_id uuid not null references public.institutes(id) on delete cascade,
  student_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  student_name text, student_phone text, student_email text, class_level text,
  batch text,
  message text,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now(),
  unique (institute_id, student_id)
);
create index if not exists institute_members_student_idx on public.institute_members(student_id);

create or replace function public.is_institute_owner(p_inst uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_admin() or exists(select 1 from institutes where id = p_inst and owner_id = auth.uid()); $$;

create or replace function public.is_institute_member(p_inst uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from institute_members where institute_id = p_inst and student_id = auth.uid() and status = 'approved'); $$;

create or replace function public.can_view_institute_content(p_inst uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_institute_owner(p_inst) or public.is_institute_member(p_inst); $$;

create or replace function public.member_defaults() returns trigger
language plpgsql security definer set search_path = public as $$
declare p profiles;
begin
  if tg_op = 'INSERT' then
    if not public.is_institute_owner(new.institute_id) then
      new.student_id := auth.uid(); new.status := 'pending';
      if not exists(select 1 from institutes where id = new.institute_id and status = 'approved') then
        raise exception 'This institute is not open for joining'; end if;
    end if;
    select * into p from profiles where id = new.student_id;
    new.student_name := coalesce(new.student_name, p.full_name);
    new.student_phone := coalesce(new.student_phone, p.phone);
    new.student_email := coalesce(new.student_email, p.email);
    new.class_level := coalesce(new.class_level, p.class_level);
  else
    new.student_id := old.student_id; new.institute_id := old.institute_id;
    if not public.is_institute_owner(old.institute_id) then new.status := old.status; new.batch := old.batch; end if;
  end if;
  return new;
end; $$;
create trigger institute_members_defaults before insert or update on public.institute_members
  for each row execute function public.member_defaults();

alter table public.institute_members enable row level security;
create policy "members read" on public.institute_members for select to authenticated
  using (student_id = auth.uid() or public.is_institute_owner(institute_id));
create policy "members join" on public.institute_members for insert to authenticated
  with check (student_id = auth.uid() or public.is_institute_owner(institute_id));
create policy "members manage" on public.institute_members for update to authenticated
  using (public.is_institute_owner(institute_id)) with check (public.is_institute_owner(institute_id));
create policy "members leave/remove" on public.institute_members for delete to authenticated
  using (student_id = auth.uid() or public.is_institute_owner(institute_id));

-- ===== Lectures / Notes / Planner =====
create table if not exists public.inst_lectures (
  id uuid primary key default gen_random_uuid(),
  institute_id uuid not null references public.institutes(id) on delete cascade,
  title text not null, subject text, chapter text, batch text, description text,
  video_url text, file_path text, file_name text,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create table if not exists public.inst_notes (
  id uuid primary key default gen_random_uuid(),
  institute_id uuid not null references public.institutes(id) on delete cascade,
  title text not null, subject text, chapter text, batch text,
  file_path text, file_name text, size_bytes bigint, link_url text,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create table if not exists public.inst_planner (
  id uuid primary key default gen_random_uuid(),
  institute_id uuid not null references public.institutes(id) on delete cascade,
  title text not null, subject text, chapter text, batch text, teacher text,
  starts_at timestamptz not null, duration_min int not null default 60,
  location text, meeting_url text, notes text,
  status text not null default 'planned' check (status in ('planned','done','cancelled')),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists inst_planner_inst_time on public.inst_planner(institute_id, starts_at);
create index if not exists inst_lectures_inst on public.inst_lectures(institute_id);
create index if not exists inst_notes_inst on public.inst_notes(institute_id);

-- ===== Tests =====
create table if not exists public.inst_tests (
  id uuid primary key default gen_random_uuid(),
  institute_id uuid not null references public.institutes(id) on delete cascade,
  title text not null, subject text, batch text, instructions text,
  duration_min int not null default 60,
  starts_at timestamptz, ends_at timestamptz,
  marks_correct numeric not null default 4, marks_wrong numeric not null default 1,
  is_published boolean not null default false,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create table if not exists public.inst_test_questions (
  id uuid primary key default gen_random_uuid(),
  test_id uuid not null references public.inst_tests(id) on delete cascade,
  position int not null default 0,
  question text not null, options text[] not null, chapter text, image_url text,
  created_at timestamptz not null default now()
);
create table if not exists public.inst_test_keys (
  question_id uuid primary key references public.inst_test_questions(id) on delete cascade,
  correct int not null, explanation text
);
create table if not exists public.inst_test_attempts (
  id uuid primary key default gen_random_uuid(),
  test_id uuid not null references public.inst_tests(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  started_at timestamptz not null default now(), submitted_at timestamptz,
  answers jsonb not null default '{}', score numeric, correct int, wrong int, skipped int,
  unique (test_id, user_id)
);
create index if not exists inst_tests_inst on public.inst_tests(institute_id);
create index if not exists inst_test_questions_test on public.inst_test_questions(test_id);

create or replace function public.inst_test_institute(p_test uuid) returns uuid
language sql stable security definer set search_path = public as $$ select institute_id from inst_tests where id = p_test; $$;

alter table public.inst_lectures enable row level security;
alter table public.inst_notes enable row level security;
alter table public.inst_planner enable row level security;
alter table public.inst_tests enable row level security;
alter table public.inst_test_questions enable row level security;
alter table public.inst_test_keys enable row level security;
alter table public.inst_test_attempts enable row level security;

create policy "lectures read" on public.inst_lectures for select to authenticated using (public.can_view_institute_content(institute_id));
create policy "lectures manage" on public.inst_lectures for all to authenticated using (public.is_institute_owner(institute_id)) with check (public.is_institute_owner(institute_id));
create policy "notes read" on public.inst_notes for select to authenticated using (public.can_view_institute_content(institute_id));
create policy "notes manage" on public.inst_notes for all to authenticated using (public.is_institute_owner(institute_id)) with check (public.is_institute_owner(institute_id));
create policy "planner read" on public.inst_planner for select to authenticated using (public.can_view_institute_content(institute_id));
create policy "planner manage" on public.inst_planner for all to authenticated using (public.is_institute_owner(institute_id)) with check (public.is_institute_owner(institute_id));
create policy "itests read" on public.inst_tests for select to authenticated
  using (public.is_institute_owner(institute_id) or (is_published and public.is_institute_member(institute_id)));
create policy "itests manage" on public.inst_tests for all to authenticated using (public.is_institute_owner(institute_id)) with check (public.is_institute_owner(institute_id));
create policy "iq read" on public.inst_test_questions for select to authenticated
  using (public.is_institute_owner(public.inst_test_institute(test_id))
     or exists(select 1 from inst_test_attempts a where a.test_id = inst_test_questions.test_id and a.user_id = auth.uid()));
create policy "iq manage" on public.inst_test_questions for all to authenticated
  using (public.is_institute_owner(public.inst_test_institute(test_id))) with check (public.is_institute_owner(public.inst_test_institute(test_id)));
create policy "ik read" on public.inst_test_keys for select to authenticated
  using (exists(select 1 from inst_test_questions q where q.id = question_id and (
     public.is_institute_owner(public.inst_test_institute(q.test_id))
     or exists(select 1 from inst_test_attempts a where a.test_id = q.test_id and a.user_id = auth.uid() and a.submitted_at is not null))));
create policy "ik manage" on public.inst_test_keys for all to authenticated
  using (exists(select 1 from inst_test_questions q where q.id = question_id and public.is_institute_owner(public.inst_test_institute(q.test_id))))
  with check (exists(select 1 from inst_test_questions q where q.id = question_id and public.is_institute_owner(public.inst_test_institute(q.test_id))));
create policy "ia read" on public.inst_test_attempts for select to authenticated
  using (user_id = auth.uid() or public.is_institute_owner(public.inst_test_institute(test_id)));
create policy "ia owner delete" on public.inst_test_attempts for delete to authenticated
  using (public.is_institute_owner(public.inst_test_institute(test_id)));

create or replace function public.inst_start_test(p_test uuid) returns inst_test_attempts
language plpgsql security definer set search_path = public as $$
declare t inst_tests; a inst_test_attempts;
begin
  select * into t from inst_tests where id = p_test;
  if t.id is null or not t.is_published then raise exception 'Test not available'; end if;
  if not (public.is_institute_member(t.institute_id) or public.is_institute_owner(t.institute_id)) then raise exception 'Join the institute to take this test'; end if;
  if t.starts_at is not null and t.starts_at > now() then raise exception 'This test has not started yet'; end if;
  select * into a from inst_test_attempts where test_id = p_test and user_id = auth.uid();
  if a.id is not null then return a; end if;
  if t.ends_at is not null and t.ends_at < now() then raise exception 'This test has closed'; end if;
  insert into inst_test_attempts (test_id, user_id) values (p_test, auth.uid()) returning * into a;
  return a;
end; $$;

create or replace function public.inst_submit_test(p_test uuid, p_answers jsonb) returns inst_test_attempts
language plpgsql security definer set search_path = public as $$
declare t inst_tests; a inst_test_attempts; q record; c int := 0; w int := 0; s int := 0; ans text;
begin
  select * into t from inst_tests where id = p_test;
  select * into a from inst_test_attempts where test_id = p_test and user_id = auth.uid();
  if a.id is null then raise exception 'Start the test first'; end if;
  if a.submitted_at is not null then return a; end if;
  for q in select tq.id, k.correct from inst_test_questions tq left join inst_test_keys k on k.question_id = tq.id where tq.test_id = p_test loop
    ans := p_answers->>(q.id::text);
    if ans is null or ans = '' then s := s + 1;
    elsif ans ~ '^\d+$' and ans::int = q.correct then c := c + 1;
    else w := w + 1; end if;
  end loop;
  update inst_test_attempts set submitted_at = now(), answers = coalesce(p_answers,'{}'), correct = c, wrong = w, skipped = s,
    score = c * t.marks_correct - w * t.marks_wrong
  where id = a.id returning * into a;
  return a;
end; $$;

create or replace function public.inst_test_results(p_test uuid)
returns table(user_id uuid, name text, phone text, score numeric, correct int, wrong int, skipped int, submitted_at timestamptz, rank bigint)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_institute_owner(public.inst_test_institute(p_test)) then raise exception 'not allowed'; end if;
  return query select a.user_id, coalesce(p.full_name, p.email), p.phone, a.score, a.correct, a.wrong, a.skipped, a.submitted_at,
    rank() over (order by a.score desc nulls last)
  from inst_test_attempts a join profiles p on p.id = a.user_id where a.test_id = p_test and a.submitted_at is not null order by a.score desc;
end; $$;

create or replace function public.inst_test_summary(p_test uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r jsonb; mine numeric;
begin
  if not public.can_view_institute_content(public.inst_test_institute(p_test)) then raise exception 'not allowed'; end if;
  select score into mine from inst_test_attempts where test_id = p_test and user_id = auth.uid() and submitted_at is not null;
  select jsonb_build_object('participants', count(*), 'topper', max(score), 'average', round(avg(score),2), 'my_score', mine,
    'my_rank', case when mine is null then null else (select count(*)+1 from inst_test_attempts x where x.test_id = p_test and x.submitted_at is not null and x.score > mine) end)
  into r from inst_test_attempts where test_id = p_test and submitted_at is not null;
  return r;
end; $$;

-- ===== Mentorship requests =====
create table if not exists public.mentorship_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid default auth.uid() references public.profiles(id) on delete set null,
  name text not null, phone text not null, email text,
  exam text not null default 'JEE' check (exam in ('JEE','NEET','Other')),
  class_level text, message text,
  status text not null default 'new' check (status in ('new','contacted','converted','closed')),
  admin_note text,
  created_at timestamptz not null default now()
);
alter table public.mentorship_requests enable row level security;
create policy "mentorship insert" on public.mentorship_requests for insert to authenticated with check (user_id = auth.uid());
create policy "mentorship read" on public.mentorship_requests for select to authenticated using (user_id = auth.uid() or public.is_admin());
create policy "mentorship admin update" on public.mentorship_requests for update to authenticated using (public.is_admin()) with check (public.is_admin());

create or replace function public.mentorship_defaults() returns trigger
language plpgsql security definer set search_path = public as $$
begin if not public.is_admin() then new.status := 'new'; new.admin_note := null; new.user_id := auth.uid(); end if; return new; end; $$;
create trigger mentorship_defaults before insert on public.mentorship_requests for each row execute function public.mentorship_defaults();

-- ===== Storage: private bucket for institute files (path = <institute_id>/...) =====
insert into storage.buckets (id, name, public, file_size_limit) values ('institute-files','institute-files', false, 52428800) on conflict (id) do nothing;
create policy "inst files read" on storage.objects for select to authenticated
  using (bucket_id = 'institute-files' and public.can_view_institute_content(((storage.foldername(name))[1])::uuid));
create policy "inst files write" on storage.objects for insert to authenticated
  with check (bucket_id = 'institute-files' and public.is_institute_owner(((storage.foldername(name))[1])::uuid));
create policy "inst files delete" on storage.objects for delete to authenticated
  using (bucket_id = 'institute-files' and public.is_institute_owner(((storage.foldername(name))[1])::uuid));

-- ===== Admin stats =====
create or replace function public.admin_stats() returns json
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  return json_build_object(
    'students', (select count(*) from profiles where role='student'),
    'institutes', (select count(*) from institutes where status='approved'),
    'pending', (select count(*) from institutes where status='pending'),
    'mentorship_new', (select count(*) from mentorship_requests where status='new'),
    'enrollments', (select count(*) from course_enrollments where status='paid'),
    'members', (select count(*) from institute_members where status='approved'));
end; $$;
