# RallyCourt — Badminton Tournament Marketplace

A multi-organizer Next.js + Supabase starter for discovering tournaments and managing badminton competitions.

## Included in this starter
- Public tournament marketplace with responsive directory cards and status labels.
- Public tournament pages with overview, categories and registered entries.
- Organizer signup and login using Supabase Auth.
- Organizer dashboard and tournament creation.
- Tournament-scoped category and entry creation.
- Singles and doubles category metadata.
- Knockout and round-robin draw generation RPCs in PostgreSQL.
- Row Level Security policies to isolate organizer-owned tournaments.
- Sample marketplace cards and optional SQL demo data.

## Tech stack
Next.js App Router, TypeScript, Supabase PostgreSQL/Auth/RLS, Vercel.

## Quick start
1. `npm install`
2. Copy `.env.example` to `.env.local` and add your Supabase Project URL and publishable/anon key.
3. Run `supabase/schema.sql` in Supabase SQL Editor.
4. Optionally run `supabase/sample_seed.sql` after creating an organizer account.
5. `npm run dev`

See `SETUP.md` for deployment instructions and current implementation boundaries.
