import 'user_role.dart';

class AppUser {
  const AppUser({
    required this.id,
    required this.role,
    required this.name,
    required this.firstName,
    this.email = '',
    this.phone = '',
    this.photo = '',
    this.isApproved = true,
    this.bloodType = '',
    this.gender = '',
    this.twoFactor = false,
    this.managed = false,
    this.relationshipLabel = '',
    this.managerName = '',
    this.familyCount = 0,
    this.familyPending,
    this.age,
  });

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
    id: j['id'] as int,
    role: UserRole.fromCode(j['role'] as String?),
    name: (j['name'] ?? '') as String,
    firstName: (j['first_name'] ?? '') as String,
    email: (j['email'] ?? '') as String,
    phone: (j['phone'] ?? '') as String,
    photo: (j['photo'] ?? '') as String,
    isApproved: (j['is_approved'] ?? true) as bool,
    bloodType: (j['blood_type'] ?? '') as String,
    gender: (j['gender'] ?? '') as String,
    twoFactor: (j['two_factor'] ?? false) as bool,
    managed: (j['managed'] ?? false) as bool,
    relationshipLabel: (j['relationship_label'] ?? '') as String,
    managerName: (j['manager_name'] ?? '') as String,
    familyCount: (j['family_count'] as num?)?.toInt() ?? 0,
    age: (j['age'] as num?)?.toInt(),
    familyPending: j['family_pending'] is Map
        ? (j['family_pending'] as Map).cast<String, dynamic>()
        : null,
  );

  final int id;
  final UserRole role;
  final String name;
  final String firstName;
  final String email;
  final String phone;
  final String photo;
  final bool isApproved;
  final String bloodType;
  final String gender;
  final bool twoFactor;

  /// Profil famille (enfant, proche) géré depuis le compte de [managerName].
  final bool managed;
  final String relationshipLabel;
  final String managerName;

  /// Nombre de profils famille du titulaire (0 pour un profil géré).
  final int familyCount;

  /// Inscription faite « pour mon enfant / un proche » sans profil encore créé.
  final Map<String, dynamic>? familyPending;

  /// Âge en années (null si la date de naissance n'est pas renseignée).
  final int? age;

  bool get isFemale => gender == 'F';

  /// Suivi du cycle proposé aux femmes et aux jeunes filles (pas aux enfants).
  bool get canTrackCycle => isFemale && (age == null || age! >= 9);

  String get initials {
    final parts = name
        .replaceFirst(RegExp(r'^Dr\s+'), '')
        .trim()
        .split(RegExp(r'\s+'));
    final letters = parts
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
    return letters.isEmpty ? 'A' : letters;
  }
}
