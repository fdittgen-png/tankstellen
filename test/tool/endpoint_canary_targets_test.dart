// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tankstellen/features/station_services/romania/romania_station_service.dart';
import 'package:tankstellen/features/station_services/spain/miteco_station_service.dart';
import 'package:tankstellen/features/station_services/uk/uk_station_service.dart';

import '../../tool/endpoint_canary.dart';

/// #3457 — canary-vs-service endpoint drift guards.
///
/// The canary tool declares its probe URLs by hand (it cannot import the
/// Flutter-importing service classes), so nothing structural stopped the RO
/// probe from still pointing at the dead third-party `pretcarburant.ro` long
/// after #3193 rebased the service onto the official
/// `monitorulpreturilor.info` observatory — the weekly canary then reported a
/// bogus RO outage (#3409 run of 2026-06-29). These tests import BOTH sides
/// and fail on drift, so a service endpoint change without the matching
/// canary update can no longer ship.
void main() {
  CanaryTarget targetFor(String country) =>
      targets.singleWhere((t) => t.country == country);

  group('endpoint canary ↔ service endpoint drift (#3457)', () {
    test('RO probe mirrors RomaniaStationService.defaultBaseUrl + searchPath',
        () {
      final ro = targetFor('RO');
      // #3508 — the endpoint is alive for real users, but its WCF
      // front-end rejects the TLS handshake from GitHub-runner IPs (two
      // consecutive weekly false DEADs), so the probe is skip-with-reason.
      // The URL + quirks below stay pinned to the service so a manual
      // residential re-probe (and a future un-skip) can't drift.
      expect(ro.skip, SkipReason.geoBlocked,
          reason: 'CI cannot reach the WAF-fronted endpoint (#3508); the '
              'drift checks below still guard the probe recipe');
      expect(
        ro.url,
        startsWith(
          '${RomaniaStationService.defaultBaseUrl}'
          '${RomaniaStationService.searchPath}',
        ),
      );
      // The observatory quirks (see the service docs): exactly ONE catalog
      // product id per request, and JSON only via content negotiation.
      expect(ro.url, contains('CSVGasCatalogProductIds=11'));
      expect(ro.headers['Accept'], 'application/json');
      expect(ro.bodyMarker, '"Stations"');
    });

    test('no probe references the dead third-party pretcarburant.ro', () {
      for (final t in targets) {
        expect(t.url ?? '', isNot(contains('pretcarburant')),
            reason: '${t.country} probe must not target the retired '
                'third-party mirror (#3193/#3457)');
      }
    });

    test('ES probe is the per-province request MitecoStationService makes', () {
      final es = targetFor('ES');
      expect(
        es.url,
        startsWith(
          '${MitecoStationService.defaultBaseUrl}'
          '${MitecoStationService.provinceFilterPath}/',
        ),
        reason: 'the canary must follow the service to a new host (#4644)',
      );
      expect(es.bodyMarker, '"ListaEESSPrecio"');
    });

    test('GB probe is one of the shipped legacy retailer feeds', () {
      final gb = targetFor('GB');
      expect(
        UkStationService.defaultCmaFeedUrls,
        contains(gb.url),
        reason: 'the GB sentinel must probe a feed the fallback fan-out '
            'actually calls (#3190)',
      );
    });
  });

  group('hosts that refuse GitHub runners (#4644)', () {
    CanaryTarget local(int port, {required bool refusesRunners}) =>
        CanaryTarget(
          country: 'XX',
          name: 'local',
          url: 'http://127.0.0.1:$port/',
          bodyMarker: 'x',
          refusesRunners: refusesRunners,
        );
    const timeout = Duration(seconds: 5);

    test('no connection is unverified for them and dead for others', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = server.port;
      await server.close();

      final flagged = await probe(local(port, refusesRunners: true), timeout);
      expect(flagged.label, 'UNVERIFIED');
      final other = await probe(local(port, refusesRunners: false), timeout);
      expect(other.label, 'DEAD');
    });

    test('an HTTP 503 is dead even for them', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((r) => (r.response..statusCode = 503).close());

      final r = await probe(local(server.port, refusesRunners: true), timeout);
      expect(r.label, 'DEAD');
      expect(r.detail, 'HTTP 503');
    });
  });
}
