# RallyCourt Phase 2 — Setup and upgrade guide

## A. Upgrade an existing Phase 1 project

1. Make a backup of your Supabase database before changing the schema.
2. Replace the project source with this Phase 2 project, but keep your existing `.env.local` values:
   - `NEXT_PUBLIC_SUPABASE_URL`
   - `NEXT_PUBLIC_SUPABASE_ANON_KEY`
3. In Supabase Dashboard → SQL Editor, open and run `supabase/phase2_migration.sql`.
4. Do **not** rerun `supabase/schema.sql` on your existing project. The migration extends Phase 1 tables and preserves existing tournaments, categories, entries, matches and users.
5. Run `npm install`, then `npm run dev`.
6. Test with a non-production tournament first.

## B. Fresh installation

1. Create a Supabase project.
2. Run `supabase/schema.sql`.
3. Run `supabase/phase2_migration.sql`.
4. Copy `.env.example` to `.env.local` and set your Supabase project URL and anon/publishable key.
5. Run `npm install` and `npm run dev`.
6. Create an organizer account at `/signup` and confirm the email if confirmation is enabled.

## C. Phase 2 workflows

### Match scoring
- Open Organizer Dashboard → tournament → Phase 2 Tools → Match scoring.
- Enter scores for the games that were played. Leave unused game fields blank.
- Each game must be won by 2 points at or above the category target, with 30 as the maximum (30–29 is accepted).
- The match must be won in the configured best-of-1/3/5 format.
- Knockout winners are automatically placed into the correct next-round slot.
- A result can be cleared only if the dependent next-round match has not started.

### Standings
- Round-robin categories show standings in the organizer view and public tournament page.
- Scoring: 2 points for a match win; 0 for a loss. Tie-breaks: game difference, then point difference, then player/team name.

### Edit players and categories
- Expand a participant row to edit display name, member names, club, seed and status.
- Expand Edit category settings to change category rules.
- Singles/doubles type cannot be changed while entries exist.
- Changing draw format or participant membership after play begins should be avoided. Use a test tournament before changing a live event.

### CSV import
- Download the template from the category's CSV import section.
- Required headers: `display_name,member_one`.
- Optional headers: `member_two,club,seed,contact`.
- For doubles, provide both `member_one` and `member_two`; for singles leave `member_two` empty.
- Maximum upload size is 2 MB. CSV import is blocked once a match is live/completed/walkover.
- Importing into a category that already has an unstarted draw regenerates that draw; confirm the entries before publishing fixtures.

### Player registration
- Set a tournament status to `registration_open` and publish it (`visibility = public`).
- A player opens the public tournament page and selects Register to play.
- Registration requires a RallyCourt account and sign-in. Doubles registrations require two player names.
- The database checks tournament status, deadline, category membership, capacity and duplicate registration.
- Contact details are stored in `entry_member_private`, not exposed on public tournament pages.

### Admin invitations
- Only the tournament owner can create/revoke invitations and remove administrators.
- Choose Admin (manage setup and scores) or Scorer (score matches only).
- Share the generated `/invite/<token>` link with the invited person. They must sign in using the exact invited email address.
- Invitation links expire after 7 days and can be revoked by the owner.
- The current workflow generates a secure shareable link; it does not send an email automatically. Share it through your preferred email or messaging service.

## D. Security and production notes

- Keep the Supabase service-role key out of browser code and out of `NEXT_PUBLIC_` variables. This application does not require a service-role key for Phase 2 workflows.
- RLS separates owner/admin setup permissions from scorer permissions. Do not remove or disable the supplied RLS policies.
- Test owner, admin, scorer, player and anonymous visitor access with separate accounts before a live event.
- CSV import is designed for small event rosters (2 MB limit). For large events, use a queued/import job with an audit log.
- Round-robin tie-break rules are explicitly 2 points per win, game difference, point difference, then name. Adjust the rules if your federation/organizer uses a different competition policy.
- This is a Phase 2 feature implementation. Before production tournament use, perform a full end-to-end test of scoring corrections, withdrawals, RLS, capacity limits, and invitation revocation on a staging Supabase project.
