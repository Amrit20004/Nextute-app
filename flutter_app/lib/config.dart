// Same Supabase project as the website (src/lib.jsx).
// The publishable key is safe to ship in the app; access is controlled by row-level security.
// Never put the service-role key here.
class AppConfig {
  static const supabaseUrl = 'https://fmzujywipwbxlgmeigkp.supabase.co';
  static const supabaseKey = 'sb_publishable_zYmw0Wmvd84y8bk5s432Zg_9nF40yBx';

  static const supportPhone = '7870730626';
  static const supportEmail = 'admin@nextute.com';
  static const website = 'https://nextute.com';
  static const privacyUrl = 'https://nextute-app.vercel.app/privacy.html';

  // Brand files (same ones the website uses), public Supabase bucket `brand`.
  static const logoWordmarkUrl = '$supabaseUrl/storage/v1/object/public/brand/logo-wordmark.png';
  static const appIconUrl = '$supabaseUrl/storage/v1/object/public/brand/icon-512.png';

  // Deep link Google sign-in returns to (already allowed in Supabase Auth).
  static const authRedirect = 'com.nextute.app://auth-callback';

  // Columns used on institute cards (same as INST_COLS on the website).
  static const instituteCardColumns =
      'id,slug,name,tagline,area,city,cover_image,exams,subjects,classes,mode,fee_min,fee_max,rating,review_count,is_verified,is_featured,status';
}
