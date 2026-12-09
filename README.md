# Iceify

Iceify is a Discord-inspired community chat website. It uses a static HTML frontend and Supabase for authentication, database storage, access control, and realtime message delivery.

## Features

- Email/password sign-up and sign-in
- Multiple servers (communities)
- Invite codes for joining servers
- Text channels, with owner/admin channel creation
- Realtime messages and member lists
- Display-name editing and sign-out
- Responsive dark interface

## Setup

1. Open your Supabase project and run the full SQL script in [supabase/schema.sql](supabase/schema.sql) from the Supabase SQL Editor. This upgrades the original GuildChat tables and preserves existing profiles and messages.
2. Check the Supabase URL and publishable key at the top of [index.html](index.html). Replace them only if you are connecting a different Supabase project.
3. Enable GitHub Pages for the repository's `main` branch and root folder under **Settings → Pages**.
4. Configure the published site URL and allowed redirect URL in Supabase Authentication settings.
5. Open the GitHub Pages site, create an account, and create a server or join one using an invite code.

Full notes: [SUPABASE_SETUP.md](SUPABASE_SETUP.md).

## Security

The frontend contains only the Supabase publishable key. Do not place a Supabase `service_role` or secret key in browser code. Supabase Auth handles passwords and sessions; PostgreSQL Row Level Security enforces access to servers, channels, members, and messages.

## Scope

Iceify is a text-chat starter, not a full Discord clone. Voice/video, screen sharing, DMs, file uploads, push notifications, moderation, and a complete role-management interface are not implemented yet.