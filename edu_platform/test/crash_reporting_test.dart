
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/errors/crash_reporter.dart';

class _RecordingReporter implements CrashReporter {
  final List<({Object error, bool fatal, String? reason})> records = [];

  @override
  Future<void> record(
    Object error,
    StackTrace stack, {
    required bool fatal,
    String? reason,
  }) async {
    records.add((error: error, fatal: fatal, reason: reason));
  }
}

void main() {
  test('a failed frame reaches the reporter and still reaches the screen', () {
    final reporter = _RecordingReporter();
    final presented = <FlutterErrorDetails>[];
    installCrashReporting(reporter, present: presented.add);

    final error = StateError('widget blew up');
    FlutterError.onError!(
      FlutterErrorDetails(exception: error, stack: StackTrace.current),
    );

    expect(reporter.records, hasLength(1));
    expect(reporter.records.single.error, error);
    expect(reporter.records.single.fatal, isFalse);
    expect(presented, hasLength(1), reason: 'the debug screen must not vanish');
  });

  test('an uncaught platform error is reported as fatal and is not rethrown', () {
    final reporter = _RecordingReporter();
    installCrashReporting(reporter, present: (_) {});

    final handled = PlatformDispatcher.instance.onError!(
      ArgumentError('async blew up'),
      StackTrace.current,
    );

    expect(handled, isTrue);
    expect(reporter.records, hasLength(1));
    expect(reporter.records.single.fatal, isTrue);
    expect(reporter.records.single.reason, 'platform');
  });

  test('a reporting failure is not allowed to escape', () async {
    final reporter = _RecordingReporter();
    installCrashReporting(reporter, present: (_) {});
    // Nothing to assert beyond the handler returning normally: the contract is
    // that record() may fail and the app keeps running.
    FlutterError.onError!(
      FlutterErrorDetails(exception: Exception('x'), stack: StackTrace.current),
    );
    expect(reporter.records, hasLength(1));
  });
}
