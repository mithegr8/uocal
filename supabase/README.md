# supabase/ (B2.1)

The online database for uoCalendar: tables that match `src/types.ts`, and the security rules that keep each student's data private.

| File | What it holds |
| --- | --- |
| `migrations/20261202000000_tables.sql` | The tables: `students`, `courses`, `calendars`, `events`, `campus_events`, `recommendations` |
| `migrations/20261202000100_security_rules.sql` | Row Level Security rules, and the sign-up step that creates a student's row and 3 calendars |
| `seed.sql` | A few courses and campus events, so a fresh database isn't empty |
| `config.toml` | Settings for running the database on your own computer |

## Types ↔ tables

| `src/types.ts` | Table | Notes |
| --- | --- | --- |
| `Student` | `students` | `id` is the Supabase Auth user id |
| `Course` | `courses` | One shared list, read-only in the app |
| `Calendar` | `calendars` | Empty `name` = default name for its kind, in the user's language |
| `CalendarEvent` | `events` | `start`/`end` → `start_time`/`end_time`. `repeat` → `repeat_days` + `repeat_until` (both or neither) |
| `CampusEvent` | `campus_events` | One shared list, read-only in the app |
| `Recommendation` | `recommendations` | The app may only change `status` |

Columns are `snake_case` (`calendar_id`); the types are `camelCase` (`calendarId`). Ids are UUIDs (the store already makes new ones with `crypto.randomUUID()`). The ids in `src/data/sample.ts` (`'classes'`, `'me'`…) are not UUIDs, so that sample data stays in the app and is not copied to the database.

## Security rules, in short

- Signed out: no access to anything.
- Signed in: you read and change **only your own** profile, calendars and events. An event belongs to you when its calendar does.
- You can't change your profile's `id` or `email` (they come from sign-in).
- Courses and campus events: everyone signed in can read them; nobody can change them from the app.
- Recommendations: you read yours and change only their `status` (`added` / `dismissed`).
- Deleting a calendar deletes its events.

## Set up the project (once, by one person)

1. Sign in at supabase.com and create a project named `uocal` (region: Canada (Central)). Keep the database password somewhere safe; never commit it.
2. Install the tables. Either:
   - **No install:** in the dashboard, open **SQL Editor**, paste in each file from `migrations/` in order (`…000000_tables`, then `…000100_security_rules`), and run it. Then paste `seed.sql` and run it.
   - **With the CLI:**
     ```
     npx supabase login
     npx supabase link --project-ref <your-project-ref>
     npx supabase db push
     ```
3. In **Project Settings → API**, copy the Project URL and the `anon` public key into a file named `.env.local` at the project root (Git ignores it because of `*.local` in `.gitignore`):
   ```
   VITE_SUPABASE_URL=https://<your-project-ref>.supabase.co
   VITE_SUPABASE_ANON_KEY=<anon public key>
   ```
   The anon key is safe in the app *because of* the security rules. The **service_role** key bypasses every rule: never put it in the app or in Git.

## Changing the tables later

Never edit a migration that has already been run. Add a new file in `migrations/` (`npx supabase migration new <name>`) and update `src/types.ts` in the same pull request.

## Not done here (next tasks)

- Connecting the app (`@supabase/supabase-js`, sign-in screen, turning rows into `src/types.ts` objects): the next B2 tasks (`src/lib/store.ts` says saving is B2.3).
- The recommender that fills `recommendations`: later Lane B task.
