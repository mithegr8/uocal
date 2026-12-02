-- B2.1: security rules (Row Level Security).
-- The rule in one sentence: a signed-in student sees and changes only their own
-- profile, calendars, events and recommendations; everyone signed in can read
-- the shared course and campus-event lists; nobody signed out sees anything.
-- The service role (server key, never in the app) bypasses all of this.

alter table public.students        enable row level security;
alter table public.courses         enable row level security;
alter table public.calendars       enable row level security;
alter table public.events          enable row level security;
alter table public.campus_events   enable row level security;
alter table public.recommendations enable row level security;

-- Signed-out visitors get no table access at all.
revoke all on public.students, public.courses, public.calendars, public.events,
              public.campus_events, public.recommendations from anon;

-- (select auth.uid()) instead of auth.uid(): Postgres runs it once per query, not once per row.

-- ---------------------------------------------------------------------------
-- students: read and edit your own row. The row is made at sign-up (below),
-- and goes away when the auth user is deleted, so no insert/delete here.
-- ---------------------------------------------------------------------------
create policy "students: read own" on public.students
  for select to authenticated
  using (id = (select auth.uid()));

create policy "students: update own" on public.students
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- id and email come from Supabase Auth; the app may not change them.
revoke update on public.students from authenticated;
grant update (name, faculty, program, year, is_international, interests)
  on public.students to authenticated;

-- ---------------------------------------------------------------------------
-- calendars: full control over your own.
-- ---------------------------------------------------------------------------
create policy "calendars: read own" on public.calendars
  for select to authenticated
  using (student_id = (select auth.uid()));

create policy "calendars: add own" on public.calendars
  for insert to authenticated
  with check (student_id = (select auth.uid()));

create policy "calendars: update own" on public.calendars
  for update to authenticated
  using (student_id = (select auth.uid()))
  with check (student_id = (select auth.uid()));

create policy "calendars: delete own" on public.calendars
  for delete to authenticated
  using (student_id = (select auth.uid()));

-- ---------------------------------------------------------------------------
-- events: allowed when the event's calendar is yours. "with check" also stops
-- moving an event into someone else's calendar.
-- ---------------------------------------------------------------------------
create function public.owns_calendar(cal_id uuid) returns boolean
language sql stable security invoker set search_path = '' as $$
  select exists (
    select 1 from public.calendars c
    where c.id = cal_id and c.student_id = (select auth.uid())
  );
$$;

create policy "events: read own" on public.events
  for select to authenticated
  using (public.owns_calendar(calendar_id));

create policy "events: add own" on public.events
  for insert to authenticated
  with check (public.owns_calendar(calendar_id));

create policy "events: update own" on public.events
  for update to authenticated
  using (public.owns_calendar(calendar_id))
  with check (public.owns_calendar(calendar_id));

create policy "events: delete own" on public.events
  for delete to authenticated
  using (public.owns_calendar(calendar_id));

-- ---------------------------------------------------------------------------
-- courses and campus_events: shared lists, read-only in the app.
-- ---------------------------------------------------------------------------
create policy "courses: anyone signed in reads" on public.courses
  for select to authenticated
  using (true);

create policy "campus_events: anyone signed in reads" on public.campus_events
  for select to authenticated
  using (true);

-- ---------------------------------------------------------------------------
-- recommendations: read yours, and change only the status
-- ("added" / "dismissed"). Making them is the recommender's job (service role).
-- ---------------------------------------------------------------------------
create policy "recommendations: read own" on public.recommendations
  for select to authenticated
  using (student_id = (select auth.uid()));

create policy "recommendations: update own status" on public.recommendations
  for update to authenticated
  using (student_id = (select auth.uid()))
  with check (student_id = (select auth.uid()));

revoke update on public.recommendations from authenticated;
grant update (status) on public.recommendations to authenticated;

-- ---------------------------------------------------------------------------
-- Sign-up: when someone creates an account, make their student row and the
-- three starting calendars (same kinds and colors as src/data/sample.ts).
-- The name can be passed at sign-up: supabase.auth.signUp({ email, password,
-- options: { data: { name: 'Aminata' } } }).
-- ---------------------------------------------------------------------------
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.students (id, name, email)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'name', ''), coalesce(new.email, ''));

  insert into public.calendars (student_id, name, kind, color) values
    (new.id, '', 'classes',  '#e11d48'),
    (new.id, '', 'work',     '#0ea5e9'),
    (new.id, '', 'personal', '#16a34a');

  return new;
end;
$$;

-- Only the trigger may run it, never the app.
revoke execute on function public.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();
