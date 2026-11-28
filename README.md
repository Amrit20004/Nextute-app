# Nextute App

Live: https://nextute-app.vercel.app (Vercel project `nextute-app`, team `nextute`)

A mobile-first web app (installable PWA) for Nextute, built with React + Vite on the existing `nextute` Supabase project, so it shares accounts and data with nextute.com.

## Who can do what
- **Students:** search local institutes and Nextute courses, enquire, review, shortlist, join their institute. Once approved they get the classroom: lecture planner, lectures, notes and timed MCQ tests with instant results and rank. They can also request 1:1 IIT/AIIMS mentorship.
- **Institutes** (sign up as "I run an institute"):
  - free listing, reviewed by Nextute
  - students: approve join requests, assign batches, export to CSV
  - lecture planner with weekly repeats
  - lectures (YouTube link or video upload) and notes (PDF/link)
  - tests: add questions one by one or paste in bulk, publish, see results
  - enquiries
- **Admin** (role `admin`): approve or reject institutes, mark them verified or featured, mentorship leads, courses, users and roles, support tickets.

## Run locally
```
npm install
npm run dev
```
Settings are in `src/lib.jsx`. You can override them with `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` (see `.env.example`).

## Database
`supabase/migrations/20261113_institute_lms_and_mentorship.sql` adds:
- tables: `institute_members`, `inst_lectures`, `inst_notes`, `inst_planner`, `inst_tests`, `inst_test_questions`, `inst_test_keys`, `inst_test_attempts`, `mentorship_requests`
- the private `institute-files` storage bucket
- RLS policies and RPCs

It only adds; no existing website tables were changed. The migration is already applied to production.

Logo and app icons are served from the public storage bucket `brand`.

## Deploy
Vercel settings: Framework Vite, build `vite build`, output `dist`. Routing uses `#/...` hash routes, so no rewrites are needed.

## Phone apps (Google Play / App Store)
See **PUBLISHING.md**. The apps are built with Capacitor (`capacitor.config.json`) in the cloud by Codemagic (`codemagic.yaml`). `scripts/native-setup.sh` creates the Android/iOS projects, icons and splash screen during the build.
