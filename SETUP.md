# RallyCourt setup and deployment

## 1. Create a Supabase project
Create a project at https://supabase.com/dashboard. In Project Settings → API, copy the Project URL and publishable key (or legacy anon key). Do not use the service-role/secret key in the browser.

## 2. Create the database
Open Supabase → SQL Editor. Run `supabase/schema.sql` in a new query. This creates profiles, tournaments, tournament admins, categories, entries, entry members, private contact records, matches and game-score tables, plus RLS policies and draw-generation functions.

After creating an organizer account, you may run `supabase/sample_seed.sql` to add two demo tournaments and sample entries owned by the first registered account. It is optional and inserts new demo records each time it is run, so run it once.

## 3. Configure local development
Copy `.env.example` to `.env.local`:

```env
NEXT_PUBLIC_SUPABASE_URL=https://YOUR_PROJECT.supabase.co
NEXT_PUBLIC_SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_OR_ANON_KEY
```

Then run:

```bash
npm install
npm run dev
```

## 4. Deploy to Vercel
Push the project to GitHub, import the repository in Vercel, and add the same two environment variables under Project → Settings → Environment Variables. Redeploy after changing environment variables.

## 5. Organizer workflow
1. Create an organizer account at `/signup` and confirm the email if Supabase email confirmation is enabled.
2. Log in at `/login`.
3. Create a tournament in `/dashboard`.
4. Open Manage tournament, add categories, add entries and generate a draw.
5. Publish the tournament (`visibility = public`) to show it in the public directory. For now, the creation form supports choosing draft/public at creation time.

## Security notes
- Public users can read published tournament information and public entry names.
- Only a tournament owner or a user granted membership in `tournament_admins` can manage that tournament's categories, entries and matches.
- Player contact details belong in `entry_member_private`; do not expose them on public pages.
- Never put a Supabase service-role key in a `NEXT_PUBLIC_` environment variable or client component.

## Current implementation boundaries — read before production use
This is a Phase 1 marketplace foundation, not yet a complete competition operations suite.
- Tournament discovery, organizer signup/login, tournament creation, category creation, entry creation and draw RPCs are scaffolded.
- The marketplace displays a set of sample cards when the database has no published tournaments. Optional SQL demo seed inserts actual database sample records.
- The manager currently supports adding categories and entries and generating knockout/round-robin draws. Full edit/delete player/team UI, CSV import, invitation/registration workflow, group-stage generation, court scheduling, live scoring UI, score validation (21-point badminton rules), walkover handling and automatic downstream winner propagation still need implementation before live event use.
- The current add-entry action warns before changing a category draw and blocks automatic regeneration if a match is already live or completed. Do not use it as a substitute for walkover processing once play has started.
- The draw SQL creates first-round BYEs for knockout categories and creates later-round placeholders. A production-ready seeded bracket should additionally balance seed positions across bracket halves/quarters and propagate automatic BYE winners into later rounds; validate and extend before running a live tournament.
- `generate_round_robin_draw` creates round-robin fixtures; standings calculation and tiebreak rules are not yet implemented.
- Tournament team membership invitations should be granted only by the tournament owner. RLS policies are the security boundary; never rely on hiding buttons in the UI.

## Production checklist
- Add server-side score validation and a transactional `record_match_result` RPC.
- Implement secure admin invitation/role management.
- Add organizer profile editing, tournament edit/delete, banner storage and public filters/search.
- Implement complete CRUD and audit logging for players and teams.
- Add draw preview + confirmation and immutable published-draw snapshots.
- Test RLS with two separate organizer accounts before launch.
