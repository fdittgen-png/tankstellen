// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/scheduler.dart';

/// Stagger heavy post-paint work without blocking trip recovery.
enum LaunchFrames {
  sync(1),
  maintenance(2),
  catalog(3);

  const LaunchFrames(this.frames);
  final int frames;

  Future<void> wait() async {
    // Exit the post-frame callback before requesting the next idle frame.
    await Future<void>.value();
    for (var i = 0; i < frames; i++) {
      await SchedulerBinding.instance.endOfFrame;
    }
  }
}
