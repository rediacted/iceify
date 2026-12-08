# Set up GuildChat's free backend

GuildChat is a static website hosted by GitHub Pages with a Supabase backend. The backend adds real email/password accounts, a shared member list, persistent messages, and live message updates. This is a small-community starter, not a finished production-scale chat service.

## 1. Create a Supabase project

1. Sign in at [supabase.com](https://supabase.com/) and create a project on the Free plan.
2. Save the database password privately; it is not needed in this website.
3. In the project dashboard, open **SQL Editor**, create a query, paste in [`supabase/schema.sql`](supabase/schema.sql), and run it.
4. Open **Project Settings → API** (or **Data API**, depending on the dashboard layout). Copy the **Project URL** and the **anon / publishable key**.

## 2. Connect the website

Edit the two configuration values near the top of `index.html`:

```js
const SUPABASE_URL='YOUR_SUPABASE_PROJECT_URL';
const SUPABASE_ANON_KEY='YOUR_SUPABASE_ANON_KEY';
```

Replace them with your project's URL and anon/publishable key, commit the change, and wait for GitHub Pages to redeploy. The anon/publishable key is intended for browser use; Row Level Security policies in the SQL limit what signed-in users can do.

**Never put a Supabase `service_role` or secret key in `index.html`, GitHub, or any public client-side code.** If one was exposed, rotate it in Supabase immediately.

## 3. Try it

Visit your GitHub Pages URL, create an account, and sign in. If email confirmation is enabled, confirm the account using the link Supabase emails you. Open the site in another browser or ask a friend to create an account to test shared chat and realtime updates.

The **G** button opens the home screen. The Campfire Club server and `#general` are the shared community chat. The members list is populated from real accounts, not demo people.

## Free-plan notes

Supabase has a Free plan, but free quotas and terms can change. Projects on free tiers may have resource limits or pause after inactivity; check the current Supabase pricing page and dashboard before relying on it. GitHub Pages is also free for eligible public repositories. Neither provider guarantees unlimited use or uptime on a free plan.

## Current limitations

- This starter has one public-to-signed-in-members channel; there are no DMs, invites, moderation tools, file uploads, or voice calls yet.
- Email/password is handled by Supabase Auth. Configure email confirmation and allowed redirect URLs in the Supabase Auth settings if signup links do not return to your Pages domain.
- The website loads Supabase JS from jsDelivr, so users need an internet connection and the CDN must be available.
- Use the Supabase dashboard to review accounts and delete unwanted messages. Apply moderation, rate limiting, abuse reporting, and privacy/legal policies before inviting a large public audience.
