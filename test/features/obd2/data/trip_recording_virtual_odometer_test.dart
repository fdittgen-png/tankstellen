// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:tankstellen/features/obd2/data/session/obd2_service.dart';
import 'package:tankstellen/features/obd2/data/transport/obd2_transport.dart';
import 'package:tankstellen/features/obd2/data/session/trip_recording_controller.dart';
import 'package:tankstellen/features/obd2/domain/virtual_odometer.dart';

// Shared AT-init boilerplate for the FakeObd2Transport.
const _initResponses = {
  'ATZ': 'ELM327 v1.5>',
  'ATE0': 'OK>',
  'ATL0': 'OK>',
  'ATH0': 'OK>',
  'ATSP0': 'OK>',
  '0100': '41 00 FF FF FF FF>',
  '0120': '41 20 FF FF FF FF>',
  '0140': '41 40 FF FF FF FF>',
  '0160': '41 60 FF FF FF FF>',
  '0180': '41 80 FF FF FF FF>',
  '01A0': '41 A0 FF FF FF FF>',
  '01C0': '41 C0 FF FF FF FE>',
};

Future<Obd2Service> _connectedService(Map<String, String> extra) async {
  final transport = FakeObd2Transport({..._initResponses, ...extra});
  final service = Obd2Service(transport);
  await service.connect();
  return service;
}

TripRecordingController _buildController(Obd2Service service) {
  return TripRecordingController(
    service: service,
    pollInterval: const Duration(minutes: 1), // never emits in-test
  );
}

void main() {
  group('TripRecordingController + VirtualOdometer wiring (#800)', () {
    test(
        'real odometer available → distanceSource == `real`, distanceKm '
        'matches odometerLatest - odometerStart', () async {
      final service = await _connectedService({
        // Start odometer read at trip start. Raw 0x00_01_6A_2C = 92716
        // → 9271.6 km at 1/10 km resolution.
        '01A6': '41 A6 00 01 6A 2C>',
      });
      final ctl = _buildController(service);
      await ctl.start();
      // Simulate end-of-trip odometer bump by 3.0 km.
      ctl.debugSetOdometerReadings(latestKm: 9274.6);
      final summary = await ctl.stop();

      expect(summary.distanceSource, 'real');
      expect(summary.distanceKm, closeTo(3.0, 0.01));
      expect(ctl.currentDistanceKm, closeTo(3.0, 0.01));
    });

    test(
        'real odometer not available → distanceSource == `virtual`, '
        'distanceKm matches VirtualOdometer.integrateKm() of captured '
        'speed samples', () async {
      final service = await _connectedService({
        '01A6': 'NO DATA>', // no PID A6
        '0131': 'NO DATA>', // no PID 31 either → odometer null
      });
      final ctl = _buildController(service);
      await ctl.start();

      // Pre-populate the virtual-odometer buffer at the ≤15 s cadence
      // the #1927 gap cap requires: 0→60 km/h ramp over 30 s = 0.25 km,
      // then cruise at 60 km/h for 270 s = 4.5 km → 4.75 km total.
      final t0 = DateTime.utc(2026, 4, 22, 11);
      ctl.debugRecordSpeedSample(speedKmh: 0, at: t0);
      ctl.debugRecordSpeedSample(
          speedKmh: 30, at: t0.add(const Duration(seconds: 15)));
      for (var s = 30; s <= 300; s += 15) {
        ctl.debugRecordSpeedSample(
            speedKmh: 60, at: t0.add(Duration(seconds: s)));
      }

      final summary = await ctl.stop();
      final expected = VirtualOdometer(samples: ctl.debugSpeedSamples)
          .integrateKm();
      expect(summary.distanceSource, 'virtual');
      expect(summary.distanceKm, closeTo(expected, 0.01));
      // Within 1 % of the hand-computed 4.75 km ground truth.
      expect(summary.distanceKm, closeTo(4.75, 4.75 * 0.01));
    });

    test(
        'zero-km odometer delta (start == latest) falls through to '
        'virtual path — parked car should not flag `real`', () async {
      final service = await _connectedService({
        '01A6': '41 A6 00 01 6A 2C>', // start = 9271.6 km
      });
      final ctl = _buildController(service);
      await ctl.start();
      // Odometer never moved (car was idling / reading quantised away).
      ctl.debugSetOdometerReadings(latestKm: 9271.6);
      // But some speed samples were recorded — 30 km/h for 60 s =
      // 0.5 km, at the ≤15 s cadence the #1927 gap cap requires.
      final t0 = DateTime.utc(2026, 4, 22, 12);
      for (var s = 0; s <= 60; s += 15) {
        ctl.debugRecordSpeedSample(
            speedKmh: 30, at: t0.add(Duration(seconds: s)));
      }

      final summary = await ctl.stop();
      // 0 km real delta → null → virtual. 0.5 km from samples
      // (30 km/h × 60 s).
      expect(summary.distanceSource, 'virtual');
      expect(summary.distanceKm, closeTo(0.5, 0.01));
    });

    test(
        'currentDistanceKm getter reflects the same value stop() '
        'persists — no drift between live reads and finalisation',
        () async {
      final service = await _connectedService({
        '01A6': 'NO DATA>',
        '0131': 'NO DATA>',
      });
      final ctl = _buildController(service);
      await ctl.start();

      // 0→60 km/h ramp over 60 s = 0.5 km, at the ≤15 s cadence the
      // #1927 gap cap requires.
      final t0 = DateTime.utc(2026, 4, 22, 13);
      for (var s = 0; s <= 60; s += 15) {
        ctl.debugRecordSpeedSample(
            speedKmh: s.toDouble(), at: t0.add(Duration(seconds: s)));
      }
      final live = ctl.currentDistanceKm;
      expect(live, closeTo(0.5, 0.01));

      final summary = await ctl.stop();
      expect(summary.distanceKm, closeTo(live, 1e-9));
    });
  });

  group('TripRecordingController GPS-distance source (#1979)', () {
    test(
        'usable GPS track, no odometer → distanceSource == `gps`, '
        'distanceKm == haversine of the track', () async {
      final service = await _connectedService({
        '01A6': 'NO DATA>',
        '0131': 'NO DATA>',
      });
      final ctl = _buildController(service);
      await ctl.start();

      // 12 fixes, 0.001 deg latitude apart (~111 m) → 11 legs ~1.223 km.
      // Stamp each fix 10 s apart (a real ~40 km/h drive): plausible speed
      // (under the #2963 200 km/h teleport gate) and ≥950 ms apart so the
      // #3004 ~1 Hz decimation keeps every one. Without explicit timestamps
      // a tight in-test loop buffers all 12 within a sub-millisecond window,
      // which the decimator would (correctly) collapse to a single vertex.
      final t0 = DateTime.utc(2026, 5, 19, 10);
      for (var i = 0; i < 12; i++) {
        ctl.debugAppendGpsFix(
          latitude: 45.0 + i * 0.001,
          longitude: 5.0,
          at: t0.add(Duration(seconds: i * 10)),
        );
      }

      final summary = await ctl.stop();
      expect(summary.distanceSource, 'gps');
      expect(summary.distanceKm, closeTo(1.223, 0.03));
    });

    test('a real odometer delta still wins over a GPS track', () async {
      final service = await _connectedService({
        '01A6': '41 A6 00 01 6A 2C>', // start = 9271.6 km
      });
      final ctl = _buildController(service);
      await ctl.start();
      ctl.debugSetOdometerReadings(latestKm: 9274.6); // +3.0 km
      for (var i = 0; i < 12; i++) {
        ctl.debugAppendGpsFix(latitude: 45.0 + i * 0.001, longitude: 5.0);
      }

      final summary = await ctl.stop();
      expect(summary.distanceSource, 'real');
      expect(summary.distanceKm, closeTo(3.0, 0.01));
    });

    test(
        'a sparse GPS track (< 10 fixes) is not trusted — falls back to '
        'the virtual odometer', () async {
      final service = await _connectedService({
        '01A6': 'NO DATA>',
        '0131': 'NO DATA>',
      });
      final ctl = _buildController(service);
      await ctl.start();

      // Only 5 fixes — below kMinGpsFixesForDistanceSource.
      for (var i = 0; i < 5; i++) {
        ctl.debugAppendGpsFix(latitude: 45.0 + i * 0.001, longitude: 5.0);
      }
      // Speed samples so the virtual fallback has something to integrate:
      // 30 km/h for 60 s = 0.5 km, at the #1927 ≤15 s cadence.
      final t0 = DateTime.utc(2026, 5, 19, 10);
      for (var s = 0; s <= 60; s += 15) {
        ctl.debugRecordSpeedSample(
            speedKmh: 30, at: t0.add(Duration(seconds: s)));
      }

      final summary = await ctl.stop();
      expect(summary.distanceSource, 'virtual');
      expect(summary.distanceKm, closeTo(0.5, 0.01));
    });
  });
}
