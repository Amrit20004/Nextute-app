import 'supa.dart';

/// Reads the signed-in user's row from `public.profiles`.
Future<Map<String, dynamic>?> loadMyProfile() async {
  final user = supa.auth.currentUser;
  if (user == null) return null;
  return await supa.from('profiles').select().eq('id', user.id).maybeSingle();
}
