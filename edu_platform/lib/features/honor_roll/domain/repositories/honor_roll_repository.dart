import '../models/honor_roll.dart';

/// The monthly top students of a teacher.
abstract interface class HonorRollRepository {
  /// The top five students of the signed-in teacher by the XP they earned
  /// during [month].
  Future<HonorRoll> getMonthlyHonorRoll({required HonorRollMonth month});
}
