import 'package:cloud_firestore/cloud_firestore.dart';

import '../error/failures.dart';
import 'device_identity.dart';

/// What this phone is allowed to do with a student code.
enum DeviceBindingOutcome {
  /// The student has never been used on a phone: this one binds it.
  bind,

  /// This is the phone the code was bound to.
  allowed,

  /// Another phone holds the code; the teacher has to clear it.
  refused,
}

/// The rule, without Firebase: the first phone wins and any other is refused
/// until the teacher clears it.
DeviceBindingOutcome decideDeviceBinding({
  required String? boundDeviceId,
  required String currentDeviceId,
}) {
  final bound = (boundDeviceId ?? '').trim();
  if (bound.isEmpty) return DeviceBindingOutcome.bind;
  if (bound == currentDeviceId) return DeviceBindingOutcome.allowed;
  return DeviceBindingOutcome.refused;
}

/// The message a refused student sees. It names the fix (their teacher) and
/// never suggests that typing the code again will help.
const String deviceRefusedMessage =
    'الكود ده متسجل على جهاز تاني. كلم مدرسك يصفر الجهاز، وبعدها ادخل من الجهاز ده.';

/// The line the sign-in screen shows when an update was refused for its
/// signature, and nowhere else.
///
/// A refused signature is the one update failure a student cannot retry: Android
/// will not put a differently signed app over this one. It is NOT the line a
/// refused phone gets: the phone id lives in the app's storage and does not
/// survive a reinstall, so uninstalling would give the student a new id and a new
/// refusal — the teacher's reset is the only way out of that one.
const String legacyInstallHint =
    'ولو التطبيق اللي على الموبايل نسخة قديمة، احذفه وثبّت النسخة الجديدة من رابط المدرسة.';

/// What a refused phone is shown: the refusal alone.
String deviceRefusalNotice() => deviceRefusedMessage;

/// Applies the binding to one student document.
///
/// The write is the same one the security rules allow: the student may set
/// `deviceId` only while it is empty, and nothing else.
class DeviceBindingService {
  DeviceBindingService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  Future<DeviceBindingOutcome> enforce({
    required String studentId,
    required String deviceId,
  }) async {
    final reference = _firestore.collection('students').doc(studentId);
    final snapshot = await reference.get();
    final data = snapshot.data();
    if (data == null) {
      throw const AppFailure('لم يتم العثور على بيانات الطالب.');
    }
    final outcome = decideDeviceBinding(
      boundDeviceId: data['deviceId'] as String?,
      currentDeviceId: deviceId,
    );
    if (outcome == DeviceBindingOutcome.bind) {
      await reference.update({
        'deviceId': deviceId,
        'deviceBoundAt': FieldValue.serverTimestamp(),
      });
    }
    return outcome;
  }

  /// Teacher archive: takes the student off the list without deleting anything.
  ///
  /// A student's work is never deleted by their teacher, so this is what the
  /// screen offers instead of a delete: the record stays, marked archived, and
  /// an administrator can restore it.
  Future<void> archive({
    required String studentId,
    required String teacherUid,
    bool archived = true,
  }) async {
    await _firestore.collection('students').doc(studentId).update({
      'status': archived ? 'archived' : 'active',
      'archivedAt': FieldValue.serverTimestamp(),
      'archivedBy': teacherUid,
    });
  }

  /// Teacher reset: clears the binding so the student can bind one new phone.
  ///
  /// The rules check that the caller teaches this student, that nothing but
  /// the binding fields changes, and that the reset is stamped with the
  /// caller's own uid.
  Future<void> reset({
    required String studentId,
    required String teacherUid,
  }) async {
    await _firestore.collection('students').doc(studentId).update({
      'deviceId': '',
      'deviceResetAt': FieldValue.serverTimestamp(),
      'deviceResetBy': teacherUid,
    });
  }
}

/// Reads the phone's own id.
Future<String> currentDeviceId() => DeviceIdentity.current();
