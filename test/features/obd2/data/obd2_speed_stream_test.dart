// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'dart:collection';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tankstellen/features/obd2/data/auto_record_trace_log.dart';
import 'package:tankstellen/features/obd2/data/protocol/elm327_protocol.dart';
import 'package:tankstellen/features/obd2/data/session/obd2_service.dart';
import 'package:tankstellen/features/obd2/data/session/obd2_speed_stream.dart';
import 'package:tankstellen/features/obd2/data/transport/obd2_transport.dart';
import '../../../helpers/silence_error_logger.dart';

/// Unit tests for [Obd2SpeedStream] (#1004 phase 2b-3).
///
/// The stream polls [Obd2Service.readSpeedKmh] at a fixed cadence and
/// emits doubles. Every test drives the polling timer with `fake_async`
/// (#1598 / #3770): real `Future.delayed` waits raced the 5 ms timer on
/// loaded CI runners, so the clock is advanced deterministically — the
/// immediate subscribe-tick fires at t=0 and periodic ticks at every
/// `pollPeriod` boundary (inclusive under `async.elapse`).
class _FakeTransport implements Obd2Transport {
  final Queue<int?> speedQueue;
  bool _connected = true;
  int sendCalls = 0;

  _FakeTransport(this.speedQueue);

  @override
  bool get isConnected => _connected;

  @override
  Future<void> connect() async {
    _connected = true;
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
  }

  @override
  Future<String> sendCommand(String command) async {
    sendCalls++;
    if (command == Elm327Protocol.vehicleSpeedCommand) {
      if (speedQueue.isEmpty) return 'NO DATA';
      final value = speedQueue.removeFirst();
      if (value == null) return 'NO DATA';
      return '41 0D ${value.toRadixString(16).padLeft(2, '0').toUpperCase()}';
    }
    return '';
  }
}

/// Transport that throws on every `sendCommand` so the stream's
/// catch-branch (the production code defensively wraps the read so a
/// future change can't kill the subscription) is exercised.
class _ThrowingTransport implements Obd2Transport {
  int sendCalls = 0;

  @override
  bool get isConnected => true;

  @override
  Future<void> connect() async {}

  @override
  Future<void> disconnect() async {}

  @override
  Future<String> sendCommand(String command) async {
    sendCalls++;
    throw StateError('boom');
  }
}

class _HeldReadTransport extends _FakeTransport {
  _HeldReadTransport() : super(Queue<int?>());
  final gate = Completer<String>();
  @override
  Future<String> sendCommand(String command) {
    sendCalls++;
    return gate.future;
  }
}

class _HeldThrowingReadService extends Obd2Service {
  _HeldThrowingReadService() : super(_FakeTransport(Queue<int?>()));
  final gate = Completer<int?>();
  @override
  Future<int?> readSpeedKmh() => gate.future;
}

void main() {
  silenceErrorLoggerSpool();
  const Duration shortPoll = Duration(milliseconds: 5);
  const String mac = 'AA:BB:CC:DD:EE:FF';

  setUp(() {
    AutoRecordTraceLog.clear();
  });

  test('emits one km/h sample per successful read', () {
    fakeAsync((async) {
      final transport = _FakeTransport(Queue<int?>.of(<int?>[20, 25, 30]));
      final service = Obd2Service(transport);
      final stream = Obd2SpeedStream(service, mac: mac, pollPeriod: shortPoll);

      final received = <double>[];
      final sub = stream.stream.listen(received.add);
      // t=0 immediate tick + periodic ticks at 5/10/15/20 ms — the
      // queue's three values land on the first three reads.
      async.elapse(shortPoll * 4);
      unawaited(sub.cancel());
      async.flushMicrotasks();

      expect(received, [20.0, 25.0, 30.0],
          reason: 'each successful read must emit one km/h sample');
    });
  });

  test('#4680 slow PID read is single-flight; drop ends stream once',
      () {
    fakeAsync((async) {
      final transport = _HeldReadTransport();
      final stream = Obd2SpeedStream(Obd2Service(transport),
          mac: mac, pollPeriod: shortPoll);
      final samples = <double>[];
      final errors = <Object>[];
      int done = 0;
      final sub = stream.stream.listen(samples.add,
          onError: (Object e) => errors.add(e), onDone: () => done++);
      async.elapse(shortPoll * 20);
      expect(transport.sendCalls, 1,
          reason: 'slow read cannot fill the adapter queue');
      unawaited(transport.disconnect());
      async.elapse(shortPoll * 2);
      expect(errors, hasLength(1));
      expect(done, 1);
      transport.gate.complete('41 0D 25');
      async.flushMicrotasks();
      async.elapse(shortPoll * 20);
      expect(samples, isEmpty, reason: 'late read belongs to dead connection');
      expect(transport.sendCalls, 1);
      unawaited(sub.cancel());
      async.flushMicrotasks();
    });
  });

  test('#4680 late thrown speed read after cancellation is ignored', () {
    fakeAsync((async) {
      final service = _HeldThrowingReadService();
      final stream = Obd2SpeedStream(service, mac: mac, pollPeriod: shortPoll);
      final samples = <double>[];
      final errors = <Object>[];
      final sub = stream.stream.listen(samples.add,
          onError: (Object error) => errors.add(error));
      async.flushMicrotasks();
      unawaited(sub.cancel());
      async.flushMicrotasks();
      service.gate.completeError(StateError('late PID error'), StackTrace.current);
      async.flushMicrotasks();
      expect(samples, isEmpty);
      expect(errors, isEmpty);
      expect(AutoRecordTraceLog.snapshot()
          .where((e) => (e.detail ?? '').contains('readSpeedKmh threw')), isEmpty);
    });
  });

  test('null reads are dropped silently (no emission)', () {
    fakeAsync((async) {
      // Mix nulls and ints — only ints should land on the stream.
      final transport = _FakeTransport(
        Queue<int?>.of(<int?>[null, 12, null, 18]),
      );
      final service = Obd2Service(transport);
      final stream = Obd2SpeedStream(service, mac: mac, pollPeriod: shortPoll);

      final received = <double>[];
      final sub = stream.stream.listen(received.add);
      async.elapse(shortPoll * 5);
      unawaited(sub.cancel());
      async.flushMicrotasks();

      expect(received, [12.0, 18.0],
          reason: 'null reads must not produce stream events');
    });
  });

  test('cancelling the subscription stops the polling timer', () {
    fakeAsync((async) {
      final transport = _FakeTransport(
        Queue<int?>.of(List<int?>.generate(50, (_) => 10)),
      );
      final service = Obd2Service(transport);
      final stream = Obd2SpeedStream(service, mac: mac, pollPeriod: shortPoll);

      final received = <double>[];
      final sub = stream.stream.listen(received.add);
      async.elapse(shortPoll * 3);
      unawaited(sub.cancel());
      async.flushMicrotasks();

      final samplesAtCancel = received.length;
      final sendsAtCancel = transport.sendCalls;
      // After cancel, leave plenty of (fake) time for a leaked timer.
      async.elapse(shortPoll * 10);

      expect(received.length, samplesAtCancel,
          reason: 'cancel must stop further emissions');
      expect(transport.sendCalls, sendsAtCancel,
          reason: 'cancel must stop further reads — the timer is gone');
    });
  });

  test(
      'consecutive null reads trigger an obd2SpeedReadFailed trace at the threshold',
      () {
    fakeAsync((async) {
      final transport = _FakeTransport(
        Queue<int?>.of(<int?>[null, null, null, null, null, null, null]),
      );
      final service = Obd2Service(transport);
      final stream = Obd2SpeedStream(
        service,
        mac: mac,
        pollPeriod: shortPoll,
        failureLogThreshold: 3,
      );

      final received = <double>[];
      final sub = stream.stream.listen(received.add);
      async.elapse(shortPoll * 7);
      unawaited(sub.cancel());
      async.flushMicrotasks();

      expect(received, isEmpty,
          reason: 'no sample should land while every read returns null');
      final trace = AutoRecordTraceLog.snapshot();
      final failures = trace
          .where((e) => e.kind == AutoRecordEventKind.obd2SpeedReadFailed)
          .toList();
      expect(failures, hasLength(1),
          reason: 'the threshold must fire exactly once per N consecutive '
              'failures (the counter advances past N without re-firing)');
      expect(failures.first.mac, mac,
          reason: 'the trace entry must carry the configured MAC');
    });
  });

  // #1598 — Was previously flaky on real wall-clock timers because
  // `await Future.delayed(shortPoll * 5)` could let one extra
  // periodic tick slip in, consuming an extra null and crossing the
  // threshold. `fake_async` advances the clock deterministically so
  // the tick count is exactly what the test intends.
  test('a successful read resets the consecutive-failure counter', () {
    // Pattern: null × 2, 20, null × 2 — threshold 3.
    //   Reset works:   counter 1, 2, (20→0), 1, 2 → max 2 < 3 → 0 failures.
    //   Reset broken:  counter 1, 2, (stays at 2), 3→FIRE, 4 → 1 failure.
    // 0 vs 1 failure cleanly distinguishes the reset behaviour without
    // depending on how many ticks the polling timer manages to fire.
    fakeAsync((async) {
      final transport = _FakeTransport(
        Queue<int?>.of(<int?>[null, null, 20, null, null]),
      );
      final service = Obd2Service(transport);
      final stream = Obd2SpeedStream(
        service,
        mac: mac,
        pollPeriod: shortPoll,
        failureLogThreshold: 3,
      );

      final received = <double>[];
      final sub = stream.stream.listen(received.add);
      // Immediate tick fires at t=0; periodic ticks fire at
      // t=5, 10, 15, 20 ms — total 5 ticks consume the whole queue.
      // Elapsing 4×shortPoll lands on the 4th periodic boundary
      // inclusively, so the 5th read completes before cancel.
      async.elapse(shortPoll * 4);
      unawaited(sub.cancel());
      async.flushMicrotasks();

      expect(received, [20.0]);
      final failures = AutoRecordTraceLog.snapshot()
          .where((e) => e.kind == AutoRecordEventKind.obd2SpeedReadFailed)
          .toList();
      expect(failures, isEmpty,
          reason: 'a successful read in the middle of a null run must reset '
              'the counter so the threshold is never crossed');
    });
  });

  test('a thrown read is logged and counted as a failure', () {
    final transport = _ThrowingTransport();
    // Wrap in a service whose `readSpeedKmh` swallows the throw and
    // returns null (the production behaviour). To exercise the
    // catch-branch in [Obd2SpeedStream] we instead bypass the
    // service by giving Obd2Service a transport that throws — the
    // service itself catches it and returns null. So this test
    // verifies the documented "null reads dropped" path under a
    // throwing transport.
    fakeAsync((async) {
      final service = Obd2Service(transport);
      final stream = Obd2SpeedStream(
        service,
        mac: mac,
        pollPeriod: shortPoll,
        failureLogThreshold: 2,
      );

      final received = <double>[];
      final sub = stream.stream.listen(received.add);
      async.elapse(shortPoll * 4);
      unawaited(sub.cancel());
      async.flushMicrotasks();

      expect(received, isEmpty,
          reason: 'every read failed — no samples must reach the stream');
      final trace = AutoRecordTraceLog.snapshot();
      final failures = trace
          .where((e) => e.kind == AutoRecordEventKind.obd2SpeedReadFailed)
          .toList();
      expect(failures, isNotEmpty,
          reason: 'the failure-threshold trace must fire at least once');
    });
  });

  test('first emission lands within the first poll period', () {
    fakeAsync((async) {
      // Production code wants an immediate first read so the coordinator
      // can react within the poll window, not after. Verifies that
      // [Obd2SpeedStream] kicks the timer with an explicit tick.
      final transport = _FakeTransport(Queue<int?>.of(<int?>[42]));
      final service = Obd2Service(transport);
      final stream = Obd2SpeedStream(service, mac: mac, pollPeriod: shortPoll);

      final received = <double>[];
      final sub = stream.stream.listen(received.add);
      // Advance less than a full poll period after subscribing — only
      // the immediate `_tick` can have landed.
      async.elapse(shortPoll ~/ 2);
      final receivedAtSubscribe = received.length;
      unawaited(sub.cancel());
      async.flushMicrotasks();

      expect(receivedAtSubscribe, 1,
          reason: 'the first read must fire on subscribe, not after the '
              'first poll-period delay');
    });
  });

  test('closing without a subscriber is safe', () {
    fakeAsync((async) {
      final transport = _FakeTransport(Queue<int?>.of(<int?>[10]));
      final service = Obd2Service(transport);
      final stream = Obd2SpeedStream(service, mac: mac, pollPeriod: shortPoll);

      // Subscribe and immediately cancel without elapsing any ticks —
      // this exercises the close-during-subscribe path.
      final sub = stream.stream.listen((_) {});
      unawaited(sub.cancel());
      async.flushMicrotasks();
      // Advance past the poll period — the timer should have been
      // killed and no further reads should land.
      async.elapse(shortPoll * 3);

      // No assertion crash means the close path is clean.
      expect(transport.sendCalls, lessThanOrEqualTo(1),
          reason: 'cancel-immediate must not leave the polling timer alive');
    });
  });
}
