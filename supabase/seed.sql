-- Starter rows for the shared lists, so a fresh database isn't empty.
-- Runs on `supabase db reset` (local). Students, calendars and events are not
-- seeded: each account gets its own calendars when it signs up.

insert into public.courses (code, title, term, professor, color) values
  ('CSI 2110', 'Data Structures and Algorithms', 'Fall 2026', null, '#e11d48'),
  ('MAT 1341', 'Introduction to Linear Algebra', 'Fall 2026', null, '#7c3aed')
on conflict (code, term) do nothing;

-- Sample campus events (made up, for testing suggestions).
-- Skips any event already there (same title and date), so running this twice is harmless.
insert into public.campus_events (title, date, start_time, end_time, location, flags, keywords, url)
select v.title, v.date::date, v.start_time::time, v.end_time::time, v.location,
       v.flags::text[], v.keywords::text[], v.url
from (values
  ('Résumé clinic', '2026-12-08', '12:00', '13:30', 'STE 0131',
   '{international,engineering}', '{career,résumé,co-op}', null),
  ('Hackathon kickoff', '2026-12-10', '18:00', '21:00', 'CRX C240',
   '{engineering}', '{hackathons,coding}', null),
  ('Intramural soccer drop-in', '2026-12-09', '19:00', '20:30', 'Minto Sports Complex',
   '{}', '{soccer,sports}', null)
) as v (title, date, start_time, end_time, location, flags, keywords, url)
where not exists (
  select 1 from public.campus_events c where c.title = v.title and c.date = v.date::date
);
