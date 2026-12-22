import '../../../../core/error/failures.dart';
import '../../domain/models/limited_admin.dart';
import '../../domain/repositories/limited_admins_repository.dart';
import 'firestore_limited_admins_repository.dart';

/// In-memory limited admins for previews and widget tests. It mirrors the
/// real boundary in miniature: a suspended admin stays listed as
/// suspended, and renewal by code reports only what kind of code it was.
class MockLimitedAdminsRepository implements LimitedAdminsRepository {
  MockLimitedAdminsRepository([List<LimitedAdminProfile>? seed])
    : _admins = [...?seed];

  final List<LimitedAdminProfile> _admins;
  final Set<String> _usedCodes = {};
  var _nextId = 1;

  @override
  Future<List<LimitedAdminProfile>> getLimitedAdmins() async =>
      List.unmodifiable(_admins);

  @override
  Future<LimitedAdminProfile> createLimitedAdmin({
    required String name,
    required String code,
  }) async {
    final normalizedCode = code.trim().toUpperCase();
    if (name.trim().isEmpty) {
      throw const AppFailure('اكتب اسم الأدمن الأول.');
    }
    if (!isValidLimitedAdminCode(normalizedCode)) {
      throw const AppFailure('كود الدخول لازم يكون 8 حروف وأرقام.');
    }
    if (!_usedCodes.add(normalizedCode)) {
      throw const AppFailure('الكود ده مستخدم لأدمن تاني، اختر كود تاني.');
    }
    final admin = LimitedAdminProfile(
      id: 'limited-mock-${_nextId++}',
      name: name.trim(),
      isActive: true,
    );
    _admins.add(admin);
    return admin;
  }

  @override
  Future<void> setLimitedAdminSuspended({
    required String adminId,
    required bool suspended,
  }) async {
    final index = _admins.indexWhere((admin) => admin.id == adminId);
    if (index < 0) throw const AppFailure('الأدمن غير موجود.');
    _admins[index] = _admins[index].copyWith(isActive: !suspended);
  }

  @override
  Future<RenewalByCodeOutcome> renewByCode(String code) async {
    final normalizedCode = code.trim().toUpperCase();
    if (!isValidLimitedAdminCode(normalizedCode)) {
      throw const AppFailure('اكتب الكود كامل، 8 حروف وأرقام.');
    }
    if (normalizedCode == 'STUDENT2') {
      return const RenewalByCodeOutcome(RenewalByCodeKind.studentPlan);
    }
    if (normalizedCode == 'TEACHER2') {
      return const RenewalByCodeOutcome(RenewalByCodeKind.teacherCode);
    }
    throw const AppFailure('الكود ده مش موجود، راجعه وحاول تاني.');
  }
}
