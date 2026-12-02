-- B2.1: the tables. One table per type in src/types.ts.
-- Column names are snake_case (calendar_id); the app's types are camelCase (calendarId).
-- Converting between the two is the job of src/lib (B2.2 / B2.3), not of the database.

-- Weekday codes, same spelling as the Weekday type.
create type public.weekday as enum ('Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun');

-- ---------------------------------------------------------------------------
-- students  (type Student)
-- One row per signed-in person. Its id IS their Supabase Auth user id,
-- so "my row" is always: id = auth.uid().
-- ---------------------------------------------------------------------------
create table public.students (
  id               uuid primary key references auth.users (id) on delete cascade,
  name             text    not null default '',
  email            text    not null default '',
  faculty          text    not null default '',
  program          text    not null default '',
  year             smallint not null default 1 check (year between 1 and 10),
  is_international boolean not null default false,
  interests        text[]  not null default '{}',
  created_at       timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- courses  (type Course)
-- A shared list of uOttawa course sections. Course has no studentId,
-- so every student reads the same rows; only the admin/service role writes them.
-- ---------------------------------------------------------------------------
create table public.courses (
  id        uuid primary key default gen_random_uuid(),
  code      text not null,                        -- "CSI 2110"
  title     text not null,
  term      text not null,                        -- "Fall 2026"
  professor text,
  color     text not null check (color ~ '^#[0-9a-fA-F]{6}$'),
  unique (code, term)
);

-- ---------------------------------------------------------------------------
-- calendars  (type Calendar)
-- "Classes", "Work", "Personal"… An empty name means "use the default name
-- for this kind, in the user's language" (same rule as src/data/sample.ts).
-- ---------------------------------------------------------------------------
create table public.calendars (
  id         uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students (id) on delete cascade,
  name       text not null default '',
  kind       text not null check (kind in ('classes', 'work', 'personal', 'other')),
  color      text not null check (color ~ '^#[0-9a-fA-F]{6}$'),
  visible    boolean not null default true,
  created_at timestamptz not null default now()
);
create index calendars_student_id_idx on public.calendars (student_id);

-- ---------------------------------------------------------------------------
-- events  (type CalendarEvent)
-- Repeat is stored as two columns: repeat_days + repeat_until (both or neither).
-- Deleting a calendar deletes its events (same as deleteCalendar in the store).
-- ---------------------------------------------------------------------------
create table public.events (
  id           uuid primary key default gen_random_uuid(),
  calendar_id  uuid not null references public.calendars (id) on delete cascade,
  title        text not null,
  date         date not null,                     -- first (or only) time it happens
  start_time   time,                              -- null = all day
  end_time     time,
  location     text,
  notes        text,
  repeat_days  public.weekday[],                  -- null = happens once
  repeat_until date,
  course_id    uuid references public.courses (id) on delete set null,
  session_type text check (session_type in ('LEC', 'LAB', 'TUT')),
  due_kind     text check (due_kind in ('deadline', 'exam')),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),

  -- An end time needs a start time, and must come after it.
  constraint events_times_ok check (
    end_time is null or (start_time is not null and end_time > start_time)
  ),
  -- Repeat is all or nothing, has at least one day, and ends on or after the first date.
  constraint events_repeat_ok check (
    (repeat_days is null and repeat_until is null)
    or (repeat_days is not null and repeat_until is not null
        and cardinality(repeat_days) > 0 and repeat_until >= date)
  )
);
create index events_calendar_id_idx on public.events (calendar_id);
create index events_course_id_idx   on public.events (course_id);

-- Keep updated_at current on every edit (useful later for syncing).
create function public.set_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end;
$$;
create trigger events_set_updated_at
  before update on public.events
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- campus_events  (type CampusEvent)
-- uOttawa events everyone can see. Filled by the admin/service role.
-- ---------------------------------------------------------------------------
create table public.campus_events (
  id         uuid primary key default gen_random_uuid(),
  title      text not null,
  date       date not null,
  start_time time not null,
  end_time   time not null,
  location   text not null,
  flags      text[] not null default '{}',        -- ["international", "engineering"]
  keywords   text[] not null default '{}',        -- ["career", "résumé"]
  url        text,
  constraint campus_events_times_ok check (end_time > start_time)
);
create index campus_events_date_idx on public.campus_events (date);

-- ---------------------------------------------------------------------------
-- recommendations  (type Recommendation)
-- A campus event suggested to one student. Written by the recommender
-- (service role); the student only changes its status.
-- ---------------------------------------------------------------------------
create table public.recommendations (
  id         uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students (id) on delete cascade,
  event_id   uuid not null references public.campus_events (id) on delete cascade,
  score      real not null check (score between 0 and 1),
  reason     text not null default '',
  status     text not null default 'suggested' check (status in ('suggested', 'added', 'dismissed')),
  created_at timestamptz not null default now(),
  unique (student_id, event_id)
);
create index recommendations_event_id_idx on public.recommendations (event_id);
