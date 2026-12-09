# Iceify setup

Iceify is a Discord-inspired browser community chat built with a static website and Supabase. It includes email/password accounts, multiple servers, invite-code joining, text channels, member lists, and live text messages.

## 1. Update the Supabase database

Open your Supabase project → **SQL Editor** → **New query**. Paste the complete contents of [supabase/schema.sql](supabase/schema.sql) and run it.

This upgrades the original GuildChat schema. Existing profiles and messages are preserved, and existing messages are placed in **Campfire Club → #general**. On a fresh project, the first account creates the starter server and becomes its owner. New accounts automatically join the starter community.

## 2. Supabase keys

The project URL and browser-safe publishable key are configured near the top of index.html. To connect a different Supabase project, use the project's URL and anon / publishable key from **Project Settings → API**.

A publishable key is designed for browser use. **Never put a service_role key or Supabase secret key in index.html, GitHub, or any public client-side file.**

## 3. Publish the website

The site is a static index.html and can run on GitHub Pages. In GitHub, open **Settings → Pages**, select the main branch and root folder, and save. Configure the published Pages URL and allowed redirect URL in Supabase Authentication settings. New users may need to confirm their email before signing in if email confirmation is enabled.

## 4. Use Iceify

- Create an account or sign in.
- Create a server with the **+** button.
- Use **Invite** to copy the server's invite code.
- Friends can select the join button and enter that code.
- Server owners can create text channels with the **+** beside Text channels.
- Messages are stored in Supabase and delivered live to users in the channel.
- Change your display name or sign out from the bottom-left user panel.

## Current scope

This is a functional text-chat starter, not a complete Discord replacement. Voice/video calls, screen sharing, file uploads, push notifications, direct messages, moderation tools, and a full roles/permissions management interface are not included yet. Add moderation, reporting, rate limits, backups, and appropriate privacy policies before opening a large public community.

## Security notes

Supabase Auth handles passwords and sessions. PostgreSQL Row Level Security protects server, channel, and message access. The browser uses only the publishable key; authorization is enforced by database policies and the join_server_by_code function. Keep Supabase service-role and secret keys private.
