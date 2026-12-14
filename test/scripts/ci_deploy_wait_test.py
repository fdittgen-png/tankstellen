# Copyright (c) 2026 Florian DITTGEN
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Exercise the actual release wait loop without network or wall-clock sleeps."""

import os
from pathlib import Path
import subprocess
import unittest


ROOT = Path(__file__).resolve().parents[2]
WAIT = ROOT / 'scripts/ci/wait_for_signed_run.sh'
FAKES = r'''
sleep() { SECONDS=$((SECONDS + $1)); }
gh() {
  [[ "$*" == "run list --workflow ci.yml --event push --commit $SOURCE_SHA "* ]] || exit 2
  local result=""
  if (( SECONDS >= 60 )); then
    local status=in_progress
    if (( SECONDS >= 4260 )) && [[ "$RESULT" != stalled ]]; then status=completed; fi
    result=',{"headBranch":"v6.1.0","databaseId":37716070464,"status":"'"$status"'","conclusion":"'"$RESULT"'"}'
  fi
  echo '[{"headBranch":"master","databaseId":99,"status":"completed","conclusion":"success"}'"$result"']'
}
source "$1"
'''


class DeployWaitTest(unittest.TestCase):
    def simulate(self, result):
        return subprocess.run(
            ['bash', '-c', FAKES, 'test', str(WAIT)],
            env=dict(os.environ, SOURCE_SHA='8df4bce', SOURCE_TAG='v6.1.0', RESULT=result),
            capture_output=True, text=True, timeout=30,
        )

    def test_slow_tag_ignores_earlier_master_success(self):
        run = self.simulate('success')
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(run.stdout.strip(), '37716070464')
        self.assertIn('in_progress', run.stderr)

    def test_unsuccessful_tag_never_yields_an_upload_id(self):
        for result in ('failure', 'cancelled'):
            with self.subTest(result=result):
                run = self.simulate(result)
                self.assertNotEqual(run.returncode, 0)
                self.assertEqual(run.stdout, '')
                self.assertIn('concluded ' + result, run.stderr)

    def test_stalled_build_times_out_without_downloading(self):
        run = self.simulate('stalled')
        self.assertNotEqual(run.returncode, 0)
        self.assertEqual(run.stdout, '')
        self.assertIn('did not finish in 150 minutes', run.stderr)
