-- Google Play billing + user choice billing (Razorpay inside the Android app)
alter table public.courses add column if not exists play_product_id text;
alter table public.mentors add column if not exists play_product_one_on_one text;
alter table public.mentors add column if not exists play_product_group text;

alter table public.course_enrollments add column if not exists provider text not null default 'razorpay';
alter table public.course_enrollments add column if not exists play_order_id text;
alter table public.course_enrollments add column if not exists play_purchase_token text;
alter table public.course_enrollments add column if not exists external_txn_token text;
alter table public.course_enrollments add column if not exists external_reported_at timestamptz;

alter table public.mentorship_subscriptions add column if not exists provider text not null default 'razorpay';
alter table public.mentorship_subscriptions add column if not exists play_order_id text;
alter table public.mentorship_subscriptions add column if not exists play_purchase_token text;
alter table public.mentorship_subscriptions add column if not exists external_txn_token text;
alter table public.mentorship_subscriptions add column if not exists external_reported_at timestamptz;

-- one Google Play order can unlock only one purchase
create unique index if not exists course_enrollments_play_order_uq on public.course_enrollments (play_order_id) where play_order_id is not null;
create unique index if not exists mentorship_subs_play_order_uq on public.mentorship_subscriptions (play_order_id) where play_order_id is not null;
