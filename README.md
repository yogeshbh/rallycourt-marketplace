# RallyCourt — Badminton Tournament Marketplace (Phase 2)

RallyCourt is a multi-organizer Next.js + Supabase badminton tournament marketplace.

## Phase 1
- Public tournament marketplace and tournament detail pages.
- Organizer signup/login and dashboard.
- Tournament, category, participant/team management.
- Knockout and round-robin draw generation.
- Supabase Row Level Security (RLS).

## Phase 2 additions
- Badminton match scoring with server-side validation (best-of-1/3/5, points-to-win setting, two-point lead, 30-point cap).
- Automatic knockout winner advancement and safe result clearing when the next match has not started.
- Round-robin standings (2 points per win; game-difference and point-difference tie-breaks).
- Edit participant/team names, member names, club, seed and status.
- Edit category rules, age eligibility, capacity, match format and scoring rules.
- CSV participant import with downloadable template.
- Authenticated player registration for public tournaments while registration is open; contact data remains private.
- Tournament admin invitations with email-bound, 7-day shareable links; owner/admin/scorer permissions.
- Separate Supabase browser/server clients to keep `next/headers` out of client bundles.

## Setup / upgrade
1. Keep your existing `.env.local` file. Do not replace it if it already contains your Supabase URL and anon/publishable key.
2. Install packages with `npm install`.
3. If this is a fresh Supabase project, run `supabase/schema.sql` first.
4. If you already have Phase 1 running, run **only** `supabase/phase2_migration.sql` in Supabase SQL Editor. Do not rerun the original schema over live data.
5. Start locally with `npm run dev` and check `http://localhost:3000`.
6. Deploy the updated project and existing public environment variables to Vercel as usual.

See `SETUP.md` for the detailed upgrade steps and important operational notes.
