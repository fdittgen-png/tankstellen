// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:hive/hive.dart';

import '../logging/app_log.dart';
import '../logging/error_logger.dart';

/// Gives the bytes of deleted entries back to the disk (#4662).
///
/// A Hive delete only appends a tombstone. The dead value stays in the file,
/// and the next `openBox` decrypts and decodes it again, until more than 60
/// entries have died. A handful of large entries never gets there, so
/// deleting them did not make the next launch any faster.
///
/// Foreground only: background isolates must never rename box files (#3689).
abstract final class HiveSpaceReclaim {
  /// Best effort. Hive copies the live entries to a second file and renames
  /// it over the first, so a failed copy leaves every entry in place. It is
  /// logged here and NOT handed to the cache's write recovery, whose last
  /// resort resets the box, and the saved itineraries live in that box.
  static Future<void> compact(Box<dynamic> box) async {
    try {
      await box.compact();
      await box.flush();
    } catch (e, st) {
      log.warn('HiveSpaceReclaim: ${box.name} could not be compacted',
          error: e, stack: st, layer: ErrorLayer.storage);
    }
  }
}
