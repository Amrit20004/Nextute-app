import '../supa.dart';

/// One row of `public.institutes` (only the fields the app shows).
class Institute {
  Institute(this.raw);
  final Map<String, dynamic> raw;

  String get id => raw['id'] as String;
  String get slug => raw['slug'] as String;
  String get name => (raw['name'] ?? '') as String;
  String? get tagline => raw['tagline'] as String?;
  String? get description => raw['description'] as String?;
  String? get area => raw['area'] as String?;
  String? get city => raw['city'] as String?;
  String? get address => raw['address'] as String?;
  String? get coverImage => raw['cover_image'] as String?;
  String? get mode => raw['mode'] as String?;
  String? get timings => raw['timings'] as String?;
  String? get phone => raw['phone'] as String?;
  String? get whatsapp => raw['whatsapp'] as String?;
  String? get mapUrl => raw['map_url'] as String?;
  List<String> get exams => strList(raw['exams']);
  List<String> get subjects => strList(raw['subjects']);
  List<String> get classes => strList(raw['classes']);
  List<String> get facilities => strList(raw['facilities']);
  List<String> get photos => strList(raw['photos']);
  num? get feeMin => raw['fee_min'] as num?;
  num? get feeMax => raw['fee_max'] as num?;
  String? get feeNote => raw['fee_note'] as String?;
  double get rating => ((raw['rating'] ?? 0) as num).toDouble();
  int get reviewCount => ((raw['review_count'] ?? 0) as num).toInt();
  bool get isVerified => raw['is_verified'] == true;
  bool get isFeatured => raw['is_featured'] == true;
  List<Map<String, dynamic>> get faculty => _maps(raw['faculty']);
  List<Map<String, dynamic>> get batches => _maps(raw['batches']);
  List<Map<String, dynamic>> get results => _maps(raw['results']);

  String get place => [area, city].where((s) => s != null && s.isNotEmpty).join(', ');

  String get feeLabel {
    if (feeMin == null) return '';
    if (feeMax != null && feeMax != feeMin) return '${inr(feeMin)} – ${inr(feeMax)}';
    return inr(feeMin);
  }

  String get initials => name
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .take(2)
      .map((w) => w[0].toUpperCase())
      .join();

  static List<Map<String, dynamic>> _maps(dynamic v) =>
      v is List ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : [];

  /// Same "Top" order as the website: featured, then rating, then review count.
  static int compareTop(Institute a, Institute b) {
    final f = (b.isFeatured ? 1 : 0) - (a.isFeatured ? 1 : 0);
    if (f != 0) return f;
    final r = b.rating.compareTo(a.rating);
    if (r != 0) return r;
    return b.reviewCount - a.reviewCount;
  }
}
