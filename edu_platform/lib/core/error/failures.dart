class AppFailure implements Exception {
  const AppFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The hand-in was sent and the answer never came back: the work may be on the
/// server and it may not. It is not the same as a refusal, and the student must
/// not be told their work failed when nobody knows.
class UnconfirmedHandIn extends AppFailure {
  const UnconfirmedHandIn([
    super.message =
        'لم نتأكد من وصول تسليمك. إجاباتك محفوظة على جهازك — جرّب التسليم تاني.',
  ]);
}

sealed class AppResult<T> {
  const AppResult();

  R fold<R>({
    required R Function(T value) onSuccess,
    required R Function(AppFailure failure) onFailure,
  });
}

final class AppSuccess<T> extends AppResult<T> {
  const AppSuccess(this.value);

  final T value;

  @override
  R fold<R>({
    required R Function(T value) onSuccess,
    required R Function(AppFailure failure) onFailure,
  }) => onSuccess(value);
}

final class AppError<T> extends AppResult<T> {
  const AppError(this.failure);

  final AppFailure failure;

  @override
  R fold<R>({
    required R Function(T value) onSuccess,
    required R Function(AppFailure failure) onFailure,
  }) => onFailure(failure);
}
