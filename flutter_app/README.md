# Nextute – Flutter app (v2.0)

The Nextute student app in Flutter. It talks to the **same Supabase backend** as the website and the
current Capacitor app, so no data moves and existing accounts just work.

**Status:** written without a local Flutter SDK. The first Codemagic build is the first compile, so expect
1–2 rounds of small fixes from the build log.

## Screens (student app)

| Tab / screen | File | Backend |
| --- | --- | --- |
| Login, sign-up, forgot password, Google (Android only) | `screens/login_screen.dart` | Supabase Auth |
| Bottom nav: Home · Explore · Learn · Mentors · Profile | `screens/home_shell.dart` | – |
| Home (hero, stats, courses link, top institutes) | `screens/home_screen.dart` | `institutes`, `platform_stats` |
| Explore (search, filters, sort) | `screens/explore_screen.dart` | `institutes` |
| Institute detail: shortlist, call, enquiry, **join classroom**, **write review** | `screens/institute_detail_screen.dart` | `institutes`, `reviews`, `shortlists`, `queries`, `institute_members` |
| My learning: institutes, upcoming classes, courses, saved, enquiries, mentorship | `screens/learn_screen.dart` | as Learn.jsx |
| Institute classroom: Planner · Lectures · Notes · Tests | `screens/classroom_screen.dart` | `inst_planner`, `inst_lectures`, `inst_notes`, `inst_tests` + `institute-files` bucket |
| Timed test: intro, timer, palette, auto-submit, result, rank, solutions | `screens/take_test_screen.dart` | `inst_*` / `course_*` test tables + RPCs |
| Courses list (no in-app purchase) | `screens/courses_screen.dart` | `courses`, `course_enrollments` |
| Course page: Videos (live + recorded) · Notes · Tests | `screens/course_page_screen.dart` | `course_videos`, `course_notes`, `course_tests` + `course-files` bucket |
| Mentors list, detail, free call request | `screens/mentors_screen.dart` | `mentors`, `mentorship_subscriptions`, `mentorship_requests` |
| Profile, help, privacy, log out, delete account | `screens/profile_screen.dart` | `profiles`, `support_tickets`, `delete_my_account` |

| Institute dashboard: overview, students, planner, lectures, notes, tests (builder + bulk paste + results), enquiries, grow (visitors, services, delete) , listing form | `screens/manage/institute_dashboard.dart`, `listing_form_page.dart`, `tests_manager.dart`, `growth_screen.dart` | same tables as the website |
| Mentor dashboard: overview, students, sessions, my courses (content manager), profile | `screens/manage/mentor_dashboard.dart`, `course_content_manager.dart` | `mentors`, `mentorship_*`, `course_*` |
| Admin: overview, institutes, mentors, sales, courses, call requests, users, support | `screens/manage/admin_panel.dart` | `admin_stats` + tables |
| Payments | `payments.dart`, `widgets/checkout_sheet.dart` | edge function `payments` |

The bottom tabs change with the account role (student / institute / mentor / admin).

## Payments (Android)
- Google Play billing for every purchase, with **user choice billing** (India): on Google's sheet the
  student can choose Razorpay instead. Razorpay payments are reported to Google by the server.
- Each course needs `play_product_id`; each mentor needs `play_product_one_on_one` / `play_product_group`
  (Admin → Courses / Mentors). The same IDs must exist as in-app products in Play Console with the same price.
- Server: `supabase/functions/payments/index.ts` (action `play_verify` + external transaction reporting) and
  migration `supabase/migrations/20261129_app_payments_google_play.sql`.
- Secret `GOOGLE_SERVICE_ACCOUNT_JSON` in Supabase (service account invited in Play Console).
- iPhone: no in-app payments (would need Apple's billing).

## Store rules already handled
- In-app account deletion (Profile → Delete account).
- Google sign-in hidden on iPhone.

## Building (no Android Studio needed)
Codemagic workflow **"Nextute Flutter – Android"** in the repo's `codemagic.yaml`:
1. `scripts/prepare_android.sh` runs `flutter create` (first time), downloads the Nextute icon from the
   `brand` bucket, generates launcher icons, then `scripts/patch_android.py` sets
   `applicationId com.nextute.app`, internet permission, url_launcher queries, the
   `com.nextute.app://auth-callback` deep link and release signing from `nextute_upload_key`.
2. Builds a signed `.aab` (Play Store) and `.apk` (install on a phone), version code `100 + build number`.

Run locally (optional): `bash scripts/prepare_android.sh && flutter run`.
