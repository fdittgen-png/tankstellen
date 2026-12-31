// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// Returns the body of the named top-level job in [workflowYaml] — the
/// lines from the `<jobName>:` header (indented exactly two spaces) up to
/// but not including the next two-space-indented `<name>:` job header.
///
/// A deliberately simple line scanner rather than a YAML parser: it keeps
/// the test dependency-free and the GitHub-Actions job grammar is regular
/// enough (every top-level job is a key indented exactly two spaces) for a
/// scan to be unambiguous.
String _jobBody(String workflowYaml, String jobName) {
  final lines = workflowYaml.split('\n');
  final header = RegExp('^  $jobName:\\s*\$');
  final anyJobHeader = RegExp(r'^  [A-Za-z0-9_-]+:\s*$');
  final buffer = StringBuffer();
  var inJob = false;
  for (final line in lines) {
    if (inJob) {
      // A new two-space-indented `name:` line ends the current job.
      if (anyJobHeader.hasMatch(line)) break;
      buffer.writeln(line);
      continue;
    }
    if (header.hasMatch(line)) {
      inJob = true;
    }
  }
  return buffer.toString();
}

/// Tests that verify the CI workflow file contains expected jobs and steps.
void main() {
  late String ciYaml;

  setUpAll(() {
    final file = File('.github/workflows/ci.yml');
    expect(file.existsSync(), isTrue, reason: 'CI workflow file must exist');
    ciYaml = file.readAsStringSync();
  });

  group('CI workflow structure', () {
    test('contains analyze job', () {
      expect(ciYaml, contains('analyze:'));
      expect(ciYaml, contains('flutter analyze'));
    });

    test('contains test job with coverage', () {
      expect(ciYaml, contains('test:'));
      // #1581 — test job is now a 4-way shard matrix; the
      // `flutter test --coverage ... --total-shards=4` invocation
      // spans multiple lines inside a YAML `run: |` block, so the
      // literal substring check became multi-token. Assert the
      // distinctive pieces individually.
      expect(ciYaml, contains('flutter test'));
      expect(
        File('scripts/ci/run_shard.py').readAsStringSync(),
        contains('--coverage'),
      );
      final jobs = (loadYaml(ciYaml) as YamlMap)['jobs'] as YamlMap;
      expect(jobs['test']['strategy']['matrix']['shard'], [0, 1, 2, 3]);
      // Coverage threshold enforcement moved into the downstream
      // `coverage-merge` job (still in this workflow).
      expect(ciYaml, contains('Check coverage threshold'));
    });

    test('contains security-scan job with OSV scanner', () {
      expect(ciYaml, contains('security-scan:'));
      expect(ciYaml, contains('osv-scanner'));
    });

    test('contains license-audit job', () {
      expect(ciYaml, contains('license-audit:'));
      expect(ciYaml, contains('Audit dependency licenses'));
      expect(ciYaml, contains('scripts/license_audit.sh'));
    });

    test('contains dependency-check job', () {
      expect(ciYaml, contains('dependency-check:'));
      expect(ciYaml, contains('Check outdated dependencies and advisories'));
      expect(ciYaml, contains('scripts/pub_outdated_check.sh'));
    });

    test('contains build-android job gated on analyze only', () {
      expect(ciYaml, contains('build-android:'));
      // #1580 — `test` removed from build-android's needs so it runs
      // in parallel with the (sharded, slow) test job. `analyze`
      // stays as a fast pre-gate against build-on-broken-syntax.
      expect(_jobBody(ciYaml, 'build-android'), contains('- analyze'));
      expect(_jobBody(ciYaml, 'build-android'), contains('- changes'));
    });

    test('contains release job gated on build-android', () {
      expect(ciYaml, contains('release:'));
      expect(_jobBody(ciYaml, 'release'), contains('- build-android'));
      expect(_jobBody(ciYaml, 'release'), contains('- test'));
    });

    test('runs on PRs to master and pushes to master', () {
      expect(ciYaml, contains('push:'));
      expect(ciYaml, contains('pull_request:'));
      final events = (loadYaml(ciYaml) as YamlMap)['on'] as YamlMap;
      expect(events['pull_request']['branches'], ['master']);
      expect(events['push']['branches'], ['master']);
    });

    test('has concurrency group to cancel redundant runs', () {
      expect(ciYaml, contains('concurrency:'));
      expect(
        ciYaml,
        contains(
          "cancel-in-progress: \${{ github.event_name == 'pull_request' }}",
        ),
      );
    });
  });

  group('CI scripts exist', () {
    test('license_audit.sh exists and is non-empty', () {
      final script = File('scripts/license_audit.sh');
      expect(
        script.existsSync(),
        isTrue,
        reason: 'License audit script must exist',
      );
      expect(script.readAsStringSync().length, greaterThan(100));
    });

    test('pub_outdated_check.sh exists and is non-empty', () {
      final script = File('scripts/pub_outdated_check.sh');
      expect(
        script.existsSync(),
        isTrue,
        reason: 'Pub outdated check script must exist',
      );
      expect(script.readAsStringSync().length, greaterThan(100));
    });
  });

  group('License audit script content', () {
    late String licenseScript;

    setUpAll(() {
      licenseScript = File('scripts/license_audit.sh').readAsStringSync();
    });

    test('checks for forbidden GPL patterns', () {
      expect(licenseScript, contains('GNU General Public License'));
      expect(licenseScript, contains('GPL-2'));
      expect(licenseScript, contains('GPL-3'));
      expect(licenseScript, contains('GNU Affero'));
      expect(licenseScript, contains('SSPL'));
    });

    test('allows MIT, BSD, Apache, MPL, ISC, Unlicense licenses', () {
      expect(licenseScript, contains('MIT'));
      expect(licenseScript, contains('BSD'));
      expect(licenseScript, contains('Apache'));
      expect(licenseScript, contains('MPL-2.0'));
      expect(licenseScript, contains('ISC'));
      expect(licenseScript, contains('Unlicense'));
    });

    test(
      'checks allowed licenses before forbidden to avoid false positives',
      () {
        // MPL-2.0 mentions GPL in its compatibility section, so allowed
        // must be checked first
        expect(licenseScript, contains('classify_license'));
        expect(licenseScript, contains('Mozilla Public License'));
      },
    );

    test('supports --report flag for generating license inventory', () {
      expect(licenseScript, contains('--report'));
      expect(licenseScript, contains('DEPENDENCY_LICENSES.md'));
    });

    test('uses dart pub deps for dependency listing', () {
      expect(licenseScript, contains('dart pub deps'));
    });

    test('returns non-zero exit code on forbidden licenses', () {
      expect(licenseScript, contains('EXIT_CODE=1'));
      expect(licenseScript, contains(r'exit $EXIT_CODE'));
    });
  });

  group('Pub outdated check script content', () {
    late String outdatedScript;

    setUpAll(() {
      outdatedScript = File('scripts/pub_outdated_check.sh').readAsStringSync();
    });

    test('runs flutter pub outdated', () {
      expect(outdatedScript, contains('flutter pub outdated'));
    });

    test('uses JSON output for machine-readable analysis', () {
      expect(outdatedScript, contains('dart pub outdated --json'));
    });

    test('checks for security advisories', () {
      expect(outdatedScript, contains('advisories'));
      expect(outdatedScript, contains('SECURITY_ISSUES_FOUND'));
    });

    test('checks for discontinued packages', () {
      expect(outdatedScript, contains('isDiscontinued'));
      expect(outdatedScript, contains('Discontinued'));
    });

    test('fails on security issues', () {
      expect(outdatedScript, contains('EXIT_CODE=1'));
    });

    test('reports major version lag as informational', () {
      expect(outdatedScript, contains('Major version updates available'));
    });
  });

  // #2334 — the codegen-drift job must NOT cache `.dart_tool`. Caching
  // it keyed on pubspec.lock alone lets two PRs with the same lockfile
  // share build_runner's incremental asset graph, so a stale `.g.dart`
  // re-emits and the diff check passes against identically-stale
  // committed files (the #2322 / #2245 poisoning vector).
  group('codegen-drift stale-hash hardening (#2334)', () {
    late String codegenJob;

    setUpAll(() {
      codegenJob = _jobBody(ciYaml, 'codegen-drift');
      expect(
        codegenJob,
        isNotEmpty,
        reason: 'codegen-drift job must exist in ci.yml',
      );
    });

    test('codegen-drift job does NOT cache .dart_tool', () {
      // Ignore comment lines — the rationale comment mentions `.dart_tool`
      // in prose; what matters is no executable `path:` entry restores it.
      final executable = codegenJob
          .split('\n')
          .where((l) => !l.trimLeft().startsWith('#'))
          .join('\n');
      expect(
        executable.contains('.dart_tool'),
        isFalse,
        reason:
            'codegen-drift must start from a fresh .dart_tool so '
            'build_runner regenerates honestly — see #2334.',
      );
    });

    test('codegen-drift still caches ~/.pub-cache and regenerates', () {
      expect(codegenJob, contains('./.github/actions/flutter-setup'));
      expect(
        File('.github/actions/flutter-setup/action.yml').readAsStringSync(),
        contains('~/.pub-cache'),
      );
      expect(
        codegenJob,
        contains('dart run build_runner build --delete-conflicting-outputs'),
      );
    });
  });

  // #2336 — fast l10n gate exists in ci.yml and is stubbed for docs PRs.
  group('l10n-gate job (#2336)', () {
    late String l10nJob;

    setUpAll(() {
      l10nJob = _jobBody(ciYaml, 'l10n-gate');
      expect(l10nJob, isNotEmpty, reason: 'l10n-gate job must exist in ci.yml');
    });

    test('runs the ARB rebuild trio', () {
      expect(l10nJob, contains('dart tool/build_arb.dart'));
      expect(l10nJob, contains('dart tool/gen_pseudo_arb.dart'));
      expect(l10nJob, contains('flutter gen-l10n'));
    });

    test('diffs lib/l10n and runs the l10n + lint buckets', () {
      expect(l10nJob, contains('git diff --exit-code -- lib/l10n/'));
      expect(
        l10nJob,
        contains('flutter test test/l10n/ test/lint/ --exclude-tags=network'),
      );
    });

    test('does NOT run Android or build_runner (kept fast)', () {
      expect(l10nJob.contains('build_runner'), isFalse);
      expect(l10nJob.contains('setup-java'), isFalse);
      expect(l10nJob.contains('flutter build'), isFalse);
    });

    test('uses current applicability, with no duplicate docs stub', () {
      expect(l10nJob, contains("needs.changes.outputs.docs != 'true'"));
      expect(File('.github/workflows/ci-docs-stub.yml').existsSync(), isFalse);
    });
  });

  group('one authoritative required-check producer (#4451)', () {
    test('every PR starts the main workflow without trigger path filters', () {
      final workflow = loadYaml(ciYaml) as YamlMap;
      final pr = workflow['on']['pull_request'] as YamlMap;
      expect(pr.containsKey('paths'), isFalse);
      expect(pr.containsKey('paths-ignore'), isFalse);
      final jobs = workflow['jobs'] as YamlMap;
      expect(jobs.containsKey('green-gate'), isFalse);
      expect(jobs.containsKey('record-green'), isFalse);
      expect(jobs['analyze']['if'], contains('always()'));
    });

    test('only ci.yml emits protected names on PR events', () {
      const names = {
        'analyze',
        'test',
        'codegen-drift',
        'l10n-gate',
        'build-android',
        'integration',
        'startup-budget',
      };
      for (final file in Directory(
        '.github/workflows',
      ).listSync().whereType<File>()) {
        if (!file.path.endsWith('.yml') || file.path.endsWith('/ci.yml')) {
          continue;
        }
        final workflow = loadYaml(file.readAsStringSync()) as YamlMap;
        final events = workflow['on'] as YamlMap;
        if (!events.containsKey('pull_request')) continue;
        final jobs = workflow['jobs'] as YamlMap;
        expect(
          jobs.keys.toSet().intersection(names),
          isEmpty,
          reason: file.path,
        );
      }
    });

    test('all workflow runbooks are linked in the catalog and wiki', () {
      final index = File('.github/workflows/README.md').readAsStringSync();
      final wiki = File(
        'docs/wiki/Dev-CI-Workflow-Catalog.md',
      ).readAsStringSync();
      for (final file in Directory(
        '.github/workflows',
      ).listSync().whereType<File>()) {
        if (!file.path.endsWith('.yml')) continue;
        final stem = file.uri.pathSegments.last.replaceFirst('.yml', '');
        expect(File('docs/ci/workflows/$stem.md').existsSync(), isTrue);
        expect(index, contains('workflows/$stem.md'));
        expect(wiki, contains('workflows/$stem.md'));
      }
    });
  });

  // #2342 — Parses TARGET_CHECKS from scripts/configure_branch_protection.sh
  // and asserts incident-critical checks are present. Removal surfaces in CI
  // before a broken PR can auto-merge. Incidents: #2360, #2361.
  group('required-check-set completeness (#2342, incidents #2360 #2361)', () {
    late List<String> targetChecks;

    setUpAll(() {
      final file = File('scripts/configure_branch_protection.sh');
      expect(
        file.existsSync(),
        isTrue,
        reason: 'Branch-protection script must exist',
      );
      final script = file.readAsStringSync();
      expect(script.length, greaterThan(200));
      expect(script, contains('TARGET_CHECKS=('));
      final start =
          script.indexOf('TARGET_CHECKS=(') + 'TARGET_CHECKS=('.length;
      final end = script.indexOf('\n)', start);
      expect(
        end,
        greaterThan(start),
        reason: 'TARGET_CHECKS must be closed with a bare )',
      );
      targetChecks = RegExp(r'"([^"]+)"')
          .allMatches(script.substring(start, end))
          .map((m) => m.group(1)!)
          .toList();
      expect(targetChecks, isNotEmpty);
    });

    // Incident #2360: codegen-drift was non-required → PR #2322 merged RED.
    test('includes codegen-drift (incident #2360)', () {
      expect(
        targetChecks,
        contains('codegen-drift'),
        reason: 'see #2360 — stale *.g.dart poisoned master when non-required',
      );
    });

    // Incident #2361: l10n-gate absent → ARB conflict recurred every wave.
    test('includes l10n-gate (incident #2361)', () {
      expect(
        targetChecks,
        contains('l10n-gate'),
        reason: 'see #2361 — broken ARB fan-out blocked rebases when absent',
      );
    });

    test('includes core quality gates', () {
      for (final check in ['analyze', 'build-android', 'integration']) {
        expect(targetChecks, contains(check));
      }
    });

    test('includes all 4 test shards', () {
      for (var i = 0; i < 4; i++) {
        expect(targetChecks, contains('test ($i)'));
      }
    });
  });

  group('one pinned SDK and dependency-only cache (#4451)', () {
    test('all workflows use the shared pinned setup', () {
      final shared = File(
        '.github/actions/flutter-setup/action.yml',
      ).readAsStringSync();
      expect(shared, contains('flutter-version: "3.44.9"'));
      expect(shared, contains('pub-cache: false'));
      expect(shared, isNot(contains('.dart_tool\n')));
      for (final file in Directory(
        '.github/workflows',
      ).listSync().whereType<File>()) {
        if (!file.path.endsWith('.yml')) continue;
        final text = file.readAsStringSync();
        expect(
          text,
          isNot(contains('subosito/flutter-action')),
          reason: file.path,
        );
        final workflow = loadYaml(text) as YamlMap;
        final jobs = workflow['jobs'] as YamlMap;
        for (final job in jobs.values.cast<YamlMap>()) {
          if (!job.containsKey('steps')) continue;
          for (final step in (job['steps'] as YamlList).cast<YamlMap>()) {
            if (!'${step['uses']}'.startsWith('actions/cache')) continue;
            final path = '${step['with']['path']}';
            expect(path, isNot(contains('.dart_tool')), reason: file.path);
            expect(path.trim(), isNot('build/'), reason: file.path);
          }
        }
      }
    });
  });

  group('one scheduled tester cut for BOTH stores (#3792)', () {
    // The two store legs used to carry their own crons 11.5 h apart, so
    // Play beta and TestFlight shipped DIFFERENT master commits and no
    // field report could be pinned to one code state. The Release Train is
    // now the single scheduled entry point; these tests fail the moment a
    // per-leg cron creeps back and silently re-splits the tester base.
    String read(String name) =>
        File('.github/workflows/$name').readAsStringSync();

    /// True when the workflow declares its own `schedule:` trigger. Scans
    /// only the `on:` block — a `schedule` word inside a comment or a job
    /// body must not count.
    bool hasOwnCron(String yaml) {
      final lines = yaml.split('\n');
      var inOn = false;
      for (final line in lines) {
        if (RegExp(r'^on:\s*$').hasMatch(line)) {
          inOn = true;
          continue;
        }
        if (inOn) {
          // A new top-level key (unindented, not a comment) ends `on:`.
          if (RegExp(r'^[A-Za-z]').hasMatch(line)) break;
          if (RegExp(r'^  schedule:\s*$').hasMatch(line)) return true;
        }
      }
      return false;
    }

    test('release-train owns the only cron, at the Play-beta hour', () {
      final yaml = read('release-train.yml');
      expect(
        hasOwnCron(yaml),
        isTrue,
        reason: 'the train must carry the nightly schedule',
      );
      expect(yaml, contains("- cron: '0 16 * * *'"));
    });

    test('neither store leg keeps its own cron', () {
      for (final leg in ['daily-beta.yml', 'ios-testflight.yml']) {
        expect(
          hasOwnCron(read(leg)),
          isFalse,
          reason:
              '$leg must NOT schedule itself — a second cron cuts a '
              'different commit than the train and re-splits Android vs '
              'iOS testers (and double-uploads to Play)',
        );
      }
    });

    test('both store legs stay callable + manually dispatchable', () {
      for (final leg in ['daily-beta.yml', 'ios-testflight.yml']) {
        final yaml = read(leg);
        expect(
          yaml,
          contains('workflow_call:'),
          reason: '$leg must stay callable by the train',
        );
        expect(
          yaml,
          contains('workflow_dispatch:'),
          reason: '$leg must stay dispatchable for single-store hotfixes',
        );
      }
    });

    test(
      'the train ships BOTH stores on the beta channel, from one commit',
      () {
        final yaml = read('release-train.yml');
        for (final leg in ['android-beta', 'ios-testflight']) {
          expect(
            _jobBody(yaml, leg),
            contains("(inputs.channel || 'beta')"),
            reason:
                'a `schedule` event carries NO inputs, so a bare '
                '`inputs.channel == ...` guard skips the leg and the '
                'nightly train would silently ship nothing',
          );
        }
        expect(
          _jobBody(yaml, 'ios-testflight'),
          contains('distribute: true'),
          reason: 'the nightly iOS build must reach the external testers',
        );
      },
    );
  });

  group('fdroid lockfile regen (#3806)', () {
    String read(String n) => File('.github/workflows/$n').readAsStringSync();

    /// The workflow's `on:` block only — the file's own rationale comment
    /// names the trigger it deliberately avoids, and a whole-file match
    /// would read that prose as a declaration.
    String triggerBlock(String yaml) {
      final out = StringBuffer();
      var inOn = false;
      for (final line in yaml.split('\n')) {
        if (RegExp(r'^on:\s*$').hasMatch(line)) {
          inOn = true;
          continue;
        }
        if (inOn) {
          if (RegExp(r'^[A-Za-z]').hasMatch(line)) break;
          out.writeln(line);
        }
      }
      return out.toString();
    }

    test('the regen workflow is dispatch-only — never pull_request_target', () {
      final triggers = triggerBlock(read('lock-regen.yml'));
      expect(triggers, contains('workflow_dispatch:'));
      expect(
        triggers,
        isNot(contains('pull_request_target')),
        reason:
            'that trigger would run `pub get` — and therefore '
            'arbitrary package build hooks — from an untrusted branch '
            'with a write-scoped token',
      );
      expect(
        triggers,
        isNot(contains('pull_request:')),
        reason: 'a Dependabot PR token is read-only — it could not push',
      );
    });

    test('it pins the SAME Flutter as ci.yml — a lock resolved by another '
        'SDK is not the one F-Droid reproduces', () {
      expect(read('lock-regen.yml'), contains('actions/flutter-setup'));
      expect(read('lock-regen.yml'), contains('github.workflow_sha'));
    });

    test('it verifies with the very step that fails in build-fdroid', () {
      expect(
        read('lock-regen.yml'),
        contains('flutter pub get --enforce-lockfile'),
        reason:
            'regenerating without re-checking would let a bad lock '
            'through and the PR would still be red',
      );
    });

    test('build-fdroid names the fix when the lock is stale', () {
      final yaml = read('fdroid.yml');
      expect(
        yaml,
        contains('Tools · Regenerate lockfiles'),
        reason:
            'the failure must point at the dispatch instead of '
            'making the next person rediscover the cause',
      );
      expect(yaml, contains('#3806'));
    });
  });

  group('the App Store version state is checkable, not guessed (#3851)', () {
    test('the status lane exists and stays read-only', () {
      final fastfile = File('ios/fastlane/Fastfile').readAsStringSync();
      expect(fastfile, contains('lane :app_store_status'));
      // A report that can mutate is not a report. Anything that creates a
      // version, selects a build or submits belongs in the deliver path,
      // behind the #3849 demo-video guard — never in a status check the
      // maintainer runs casually to answer a question.
      final lane = fastfile.substring(
        fastfile.indexOf('lane :app_store_status'),
      );
      final body = lane.substring(0, lane.indexOf('\n  lane :'));
      // Strip comments and string literals before looking for mutating
      // calls: the lane's own guidance text says "submit" and "submitting"
      // a lot, and matching prose would make this test about wording
      // rather than about behaviour.
      final code = body
          .split('\n')
          .map((l) => l.replaceFirst(RegExp(r'#.*$'), ''))
          .join('\n')
          .replaceAll(RegExp(r'"[^"]*"'), '""')
          .replaceAll(RegExp(r"'[^']*'"), "''");
      for (final call in [
        'Spaceship::ConnectAPI.post',
        'Spaceship::ConnectAPI.patch',
        'Spaceship::ConnectAPI.delete',
        '.create',
        '.save!',
        'upload_to_app_store',
        'deliver(',
        'pilot(',
      ]) {
        expect(
          code,
          isNot(contains(call)),
          reason:
              'app_store_status called $call — a report that can '
              'mutate is not a report; anything that creates a version, '
              'selects a build or submits belongs in the deliver path '
              'behind the #3849 demo-video guard',
        );
      }
    });

    test('it names whether an editable version exists, not just a table', () {
      final fastfile = File('ios/fastlane/Fastfile').readAsStringSync();
      expect(
        fastfile,
        contains('EDITABLE_APP_STORE_STATES'),
        reason:
            'the editable set must be declared once, not re-guessed '
            'at each call site',
      );
      expect(
        fastfile,
        contains('PREPARE_FOR_SUBMISSION'),
        reason: 'that is the state deliver --submit_for_review requires',
      );
      expect(
        fastfile,
        contains('NO editable version'),
        reason:
            'the whole point is a verdict line — a version table '
            'leaves the reader to infer the answer, which is how the '
            'question went unanswered in the first place',
      );
    });

    test('the workflow is dispatch-only and needs no macOS runner', () {
      final yaml = File(
        '.github/workflows/app-store-status.yml',
      ).readAsStringSync();
      expect(yaml, contains('workflow_dispatch'));
      expect(
        yaml,
        isNot(contains('schedule:')),
        reason: 'a status report on a timer is noise nobody reads',
      );
      expect(
        yaml,
        contains('runs-on: ubuntu-latest'),
        reason:
            'API-only — a macOS runner would cost minutes for '
            'nothing (the ios-testflight-status.yml precedent)',
      );
      expect(
        yaml,
        contains('rm -f'),
        reason: 'the decoded ASC key must be cleaned up',
      );
    });
  });

  group('an App Store submission carries the demo video (#3849, #3537)', () {
    String readWorkflow(String n) =>
        File('.github/workflows/$n').readAsStringSync();

    test('review notes exist as committed metadata deliver can find', () {
      // Without this directory `deliver` submits with NO review notes at
      // all, so the demo-video link cannot reach App Review however the
      // secret is set — a guaranteed repeat of the 6.0.0 guideline 2.1
      // rejection.
      final notes = File('ios/fastlane/metadata/review_information/notes.txt');
      expect(
        notes.existsSync(),
        isTrue,
        reason:
            'deliver reads App Store review notes from '
            'metadata/review_information/, NOT from the Fastfile '
            'beta_review_notes that feeds TestFlight',
      );
      final text = notes.readAsStringSync();
      expect(
        text,
        contains('anonymous auth'),
        reason:
            'App Review must be told no sign-in is needed, or they '
            'ask for demo credentials that do not exist',
      );
      expect(
        text.toLowerCase(),
        contains('background'),
        reason:
            'the background location / Bluetooth justification is '
            'what guideline 2.1 turned on',
      );
      // The link itself is a secret and must never be committed.
      expect(
        text,
        isNot(contains('http')),
        reason:
            'the demo-video URL belongs in the DEMO_VIDEO_URL '
            'secret, appended at run time — never in git',
      );
    });

    test('submitting without a demo video is refused, not attempted', () {
      final yaml = readWorkflow('app-store-listing.yml');
      expect(
        yaml,
        contains('DEMO_VIDEO_URL'),
        reason:
            'Apple: "updated demo videos will need to be provided '
            'for EVERY app submission"',
      );
      expect(
        yaml,
        contains('secret is empty'),
        reason:
            'a submit with no video is a known repeatable rejection '
            '— it must fail the run, not ship',
      );
      // The refusal has to happen BEFORE deliver runs, or the submission
      // is already away by the time anyone reads the error.
      // Anchor on the STEP declarations — 'fastlane deliver' also appears
      // in the file header comment, which would make this pass on order
      // that does not exist.
      final guardStep = yaml.indexOf('- name: Compose App Review notes');
      final deliverStep = yaml.indexOf('- name: fastlane deliver');
      expect(guardStep, greaterThan(-1));
      expect(deliverStep, greaterThan(-1));
      expect(
        guardStep,
        lessThan(deliverStep),
        reason: 'the guard must precede the submission it guards',
      );
    });

    test('a submission names the build it means', () {
      final yaml = readWorkflow('app-store-listing.yml');
      expect(
        yaml,
        contains('--app_version'),
        reason:
            'otherwise deliver acts on whatever version ASC has '
            'open',
      );
      expect(
        yaml,
        contains('--build_number'),
        reason:
            'otherwise the submitted build is whatever happened to '
            'be selected in the console',
      );
    });

    test('release notes exist for every shipped App Store locale', () {
      final locales =
          Directory('ios/fastlane/metadata')
              .listSync()
              .whereType<Directory>()
              .map((d) => d.path.split(Platform.pathSeparator).last)
              .where((n) => n != 'review_information')
              .toList()
            ..sort();
      expect(locales, isNotEmpty);
      for (final loc in locales) {
        final f = File('ios/fastlane/metadata/$loc/release_notes.txt');
        expect(f.existsSync(), isTrue, reason: '$loc has no release notes');
        final text = f.readAsStringSync().trim();
        expect(text, isNotEmpty, reason: '$loc release notes are empty');
        // App Store hard limit.
        expect(
          text.length,
          lessThanOrEqualTo(4000),
          reason: '$loc release notes exceed the App Store limit',
        );
      }
    });
  });

  group('TestFlight delivery is asserted, not assumed (#3814)', () {
    String read(String n) => File('.github/workflows/$n').readAsStringSync();

    test(
      'an externally-distributing iOS build asserts testers can install',
      () {
        final yaml = read('ios-testflight.yml');
        expect(
          yaml,
          contains('testflight_assert_delivery'),
          reason:
              'pilot\'s "Successfully distributed build to External '
              'testers" means SUBMITTED, not DELIVERED — taking it as '
              'proof left the extern group on a 2026-07-04 build for '
              'seven weeks with every run green',
        );
        // The assert needs the decoded key, so it must come BEFORE the
        // cleanup step or it can only ever fail on auth.
        expect(
          yaml.indexOf('testflight_assert_delivery'),
          lessThan(yaml.indexOf('Clean up decoded API key')),
          reason: 'the assert must run while the ASC key still exists',
        );
      },
    );

    test('a historical stranding backlog cannot pin the train red (#3823)', () {
      final fastfile = File('ios/fastlane/Fastfile').readAsStringSync();
      // The guard's first live run found ELEVEN historical orphans and
      // failed the release train on them. Real, but unfixable in
      // retrospect — and a permanently red train is exactly as ignorable
      // as the green log line this guard replaced.
      expect(
        fastfile,
        contains('fresh_stranded'),
        reason:
            'the stranding check must be scoped to the freshness '
            'window so only a NEW stranding fails the run',
      );
      expect(
        fastfile,
        contains('old_stranded'),
        reason: 'older orphans must still be reported, just not fatal',
      );
      final failIndex = fastfile.indexOf('never submitted for external review');
      expect(
        fastfile.substring(0, failIndex),
        contains('partition'),
        reason:
            'the fatal branch must consume the partitioned fresh '
            'set, not the whole history',
      );
    });

    test('tester state is MEASURED via usage metrics, on absolute URLs', () {
      final fastfile = File('ios/fastlane/Fastfile').readAsStringSync();
      // The roster resource never exposes invite state (verified on the
      // wire, #3814); per-tester usage is the only measurement of
      // "in the group but has never run a build". Keep it.
      expect(
        fastfile,
        contains('metrics/betaTesterUsages'),
        reason:
            'without usage, the tester report is a roster — it '
            'cannot say whether an identity has ever run a build',
      );
      expect(
        fastfile,
        contains('NEVER RAN A BUILD'),
        reason: 'zero sessions must be named as the finding it is',
      );
      // The raw client's hostname is the API root WITHOUT /v1/, so a
      // relative path is rejected as an unknown resource. Three runs
      // failed that way before the absolute URL fixed it.
      expect(
        fastfile,
        contains('https://api.appstoreconnect.apple.com/v1/apps/'),
        reason:
            'relative paths on the raw client 404 — keep the URL '
            'absolute',
      );
      expect(
        fastfile,
        contains('def testflight_raw_client'),
        reason:
            'the accessor moves between spaceship versions; the '
            'helper tries each known home rather than pinning one',
      );
    });

    test('the assert lane exists and fails loudly rather than warning', () {
      final fastfile = File('ios/fastlane/Fastfile').readAsStringSync();
      expect(fastfile, contains('lane :testflight_assert_delivery'));
      expect(
        fastfile,
        contains('UI.user_error!'),
        reason:
            'a warning would have been ignored for seven weeks just '
            'as effectively as no check at all',
      );
      expect(
        fastfile,
        contains('READY_FOR_BETA_SUBMISSION'),
        reason:
            'build 2026061211 stranded in exactly that state while '
            'its ~30 neighbours were approved',
      );
      expect(
        fastfile,
        contains('require "time"'),
        reason:
            'without it Time.parse raises, the rescue swallows it, '
            'and the staleness check silently stops running',
      );
    });
  });

  group('build numbers — the #3513 shared wall-clock scheme (#3812)', () {
    String read(String n) => File('.github/workflows/$n').readAsStringSync();

    // The formula both release-build workflows must share, character for
    // character: minutes since 2025-07-06 UTC on a 2026100000 base.
    const formula =
        r'BN=$(( 2026100000 + ( $(date -u +%s) - 1751760000 ) / 60 ))';

    for (final wf in ['daily-beta.yml', 'ios-testflight.yml']) {
      test('$wf derives its build number from wall clock, not a run '
          'counter', () {
        final yaml = read(wf);
        expect(
          yaml,
          contains(formula),
          reason:
              'per-workflow counters leapfrog each other (#3513); '
              'wall clock is the one source that cannot',
        );
        expect(
          yaml,
          isNot(contains(r'github.run_number }} * 10')),
          reason:
              'the old counter scheme — and under `workflow_call` '
              '`run_number` is the CALLER\'s, which is exactly how '
              '#3792 walked the iOS build number BACKWARDS (#3812)',
        );
      });
    }

    test('a workflow_call-ed leg never reads github.run_number for a '
        'build number', () {
      // release-train calls both legs, so either one reading its "own"
      // counter is really reading the train's.
      final train = read('release-train.yml');
      for (final wf in ['daily-beta.yml', 'ios-testflight.yml']) {
        expect(
          train,
          contains('uses: ./.github/workflows/$wf'),
          reason: 'the train is expected to call $wf',
        );
      }
      for (final wf in ['daily-beta.yml', 'ios-testflight.yml']) {
        final bnLines = read(wf)
            .split('\n')
            .where((l) => l.contains('BN=') && l.contains('run_number'));
        expect(
          bnLines,
          isEmpty,
          reason:
              '$wf must not compute a build number from a run '
              'counter it does not own',
        );
      }
    });
  });

  // #3974 — `pubspec.lock` must be the resolution the Flutter SDK actually
  // produces. Dependabot maintains it with plain `dart pub`, which cannot
  // resolve `sdk: flutter` and so ignores the versions Flutter exact-pins
  // (`meta: 1.18.0`, `vector_math: 2.2.0`, `matcher: 0.12.19`). A plain
  // `flutter pub get` silently re-resolves instead of failing, so the drift
  // was invisible for as long as nothing enforced the file.
  group('pubspec.lock is the SDK\'s own resolution (#3974)', () {
    String read(String name) =>
        File('.github/workflows/$name').readAsStringSync();

    /// `package -> version` out of the **committed** lockfile at [path].
    ///
    /// Deliberately `git show HEAD:<path>` and not the working copy: the
    /// test runner does a `flutter pub get` before this file runs, which
    /// silently REWRITES a wrong `pubspec.lock` into a right one. Reading
    /// from disk therefore always passes — the exact false-green this test
    /// exists to catch. Only the committed bytes are evidence.
    Map<String, String> lockVersions(String path) {
      final show = Process.runSync('git', ['show', 'HEAD:$path']);
      expect(
        show.exitCode,
        0,
        reason: 'could not read committed $path: ${show.stderr}',
      );
      final versions = <String, String>{};
      final package = RegExp(r'^  ([A-Za-z0-9_]+):\s*$');
      final version = RegExp(r'^    version: "?([^"\n]+)"?\s*$');
      String? current;
      for (final line in const LineSplitter().convert('${show.stdout}')) {
        final p = package.firstMatch(line);
        if (p != null) {
          current = p.group(1);
          continue;
        }
        final v = version.firstMatch(line);
        if (v != null && current != null) {
          versions[current] = v.group(1)!.trim();
          current = null;
        }
      }
      return versions;
    }

    // The packages the Flutter SDK exact-pins through flutter/flutter_test.
    // Both lockfiles are resolved by the SAME SDK — the fdroid overrides only
    // swap the GMS/ML-Kit/Play-Core/Sentry plugins — so these must agree.
    // On master before this fix they disagreed on every single one, which is
    // exactly what gave the bug away.
    const sdkPinned = [
      'meta',
      'vector_math',
      'matcher',
      'intl',
      'test',
      'test_api',
      'test_core',
    ];

    test('both lockfiles agree on every SDK-pinned package', () {
      final main = lockVersions('pubspec.lock');
      final fdroid = lockVersions('pubspec.fdroid.lock');
      final disagreements = <String>[];
      for (final p in sdkPinned) {
        final a = main[p];
        final b = fdroid[p];
        if (a == null || b == null) continue;
        if (a != b) disagreements.add('$p: pubspec.lock=$a fdroid=$b');
      }
      expect(
        disagreements,
        isEmpty,
        reason:
            'pubspec.fdroid.lock is generated by a real '
            '`flutter pub get`, so where the two disagree on an '
            'SDK-pinned package it is pubspec.lock that is wrong — '
            'regenerate it through Flutter, not `dart pub` (#3974). '
            'Disagreements:\n${disagreements.join('\n')}',
      );
    });

    test('analyze enforces the lockfile rather than silently re-resolving', () {
      expect(
        File('.github/actions/flutter-setup/action.yml').readAsStringSync(),
        contains('flutter pub get --enforce-lockfile'),
        reason:
            'a plain `flutter pub get` rewrites the lock instead of '
            'failing, so the drift stays invisible — the main flavour '
            'needs the same gate build-fdroid always had',
      );
    });

    test('the regen workflow owns BOTH lockfiles', () {
      final regen = read('lock-regen.yml');
      expect(regen, contains('pubspec.fdroid.lock'));
      expect(
        regen,
        contains('Regenerate pubspec.lock'),
        reason:
            'regenerating only the fdroid lock leaves the main lock '
            'to Dependabot, which is what caused #3974',
      );
    });
  });

  // #3972 — the Actions sidebar is sorted alphabetically by workflow name,
  // so a shared `<Group> · <description>` prefix is what makes 27 entries
  // legible: it clusters them by when you care about them. Two workflows
  // were previously BOTH named "CI" and were indistinguishable in a run
  // list. Workflow names are not status-check contexts (branch protection
  // lists bare job ids), so this convention is free to enforce.
  group('workflow naming convention (#3972)', () {
    const groups = ['CI', 'Nightly', 'Release', 'Publish', 'Status', 'Tools'];

    List<File> workflowFiles() =>
        Directory('.github/workflows')
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.yml'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));

    /// The workflow's top-level `name:` — the first column-0 `name:` line.
    String? topLevelName(File f) {
      for (final line in f.readAsStringSync().split('\n')) {
        if (line.startsWith('name:')) return line.substring(5).trim();
      }
      return null;
    }

    test('every workflow is named "<Group> · <description>"', () {
      final offenders = <String>[];
      for (final f in workflowFiles()) {
        final name = topLevelName(f);
        if (name == null) {
          offenders.add('${f.path}: no top-level name:');
          continue;
        }
        final parts = name.split(' · ');
        if (parts.length != 2 ||
            !groups.contains(parts.first) ||
            parts.last.trim().isEmpty) {
          offenders.add('${f.path}: "$name"');
        }
      }
      expect(
        offenders,
        isEmpty,
        reason:
            'workflow names must read "<Group> · <what it does>" with '
            'Group one of $groups — see #3972. Offenders:\n'
            '${offenders.join('\n')}',
      );
    });

    test('no two workflows share a name', () {
      final byName = <String, List<String>>{};
      for (final f in workflowFiles()) {
        final name = topLevelName(f);
        if (name != null) byName.putIfAbsent(name, () => []).add(f.path);
      }
      final dupes = byName.entries.where((e) => e.value.length > 1).toList();
      expect(
        dupes,
        isEmpty,
        reason:
            'a duplicate workflow name is unreadable in the Actions '
            'sidebar (ci.yml and ci-docs-stub.yml were both "CI"): '
            '${dupes.map((e) => '"${e.key}" -> ${e.value}').join('; ')}',
      );
    });
  });
  group('scheduled failures stay visible and readable', () {
    String read(String n) => File('.github/workflows/$n').readAsStringSync();

    test('the nightly suite compiles only tagged files and fails, not '
        'cancels, on a timeout (#4643)', () {
      final suite = _jobBody(read('nightly-flaky.yml'), 'flaky-suite');
      expect(suite, contains(r'"${FILES[@]}"'));
      final limits = RegExp(r'timeout-minutes: (\d+)')
          .allMatches(suite)
          .map((m) => int.parse(m.group(1)!))
          .toList();
      expect(limits, hasLength(2));
      expect(limits.last, lessThan(limits.first),
          reason: 'a job-level timeout cancels the job, and the triage '
              'issue only opens on failure()');
    });

    test('the train reports finished job logs into one issue (#4655)', () {
      final notify = _jobBody(read('release-train.yml'), 'notify');
      expect(notify, isNot(contains('gh run view "')),
          reason: 'it refuses logs while the run is in progress');
      expect(notify, contains(r'actions/jobs/$JOB_ID/logs'));
      expect(
        notify,
        isNot(contains(r'gh api "repos/$GITHUB_REPOSITORY/actions/jobs/')),
        reason: 'gh refuses bodies with escape sequences, so every nightly '
            'excerpt stayed empty',
      );
      expect(notify, contains('gh issue comment'));
      expect(notify, contains('gh issue close'));
    });

    test('the GitHub release needs Android but not iOS', () {
      final release = _jobBody(read('daily-github-release.yml'), 'release');
      expect(release, contains('!cancelled()'));
      expect(release, contains("needs.build-android.result == 'success'"));
      final download = release.substring(
        release.indexOf('Download iOS artifacts'),
        release.indexOf('Compose release notes'),
      );
      expect(download, contains("if: needs.build-ios.result == 'success'"));
    });

    test('any leg result other than success counts as failed (#4655)', () {
      final notify = _jobBody(read('release-train.yml'), 'notify');
      final start = notify.indexOf(r'case "$r" in');
      final script =
          'for r in success failure cancelled skipped abandoned '
          "'manual (x)' 'skipped-by-design (x)'; do FAILED=0\n"
          '${notify.substring(start, notify.indexOf('esac', start))}esac\n'
          r'echo "$r=$FAILED"; done';
      final result = Process.runSync('bash', ['-c', script]);
      expect('${result.stdout}'.trim().split('\n'), [
        'success=0',
        'failure=1',
        'cancelled=1',
        'skipped=1',
        'abandoned=1',
        'manual (x)=0',
        'skipped-by-design (x)=0',
      ]);
    });
  });

  group('#4161 — production promotion is gated on a driven artifact', () {
    late String train;

    setUpAll(() {
      train = File('.github/workflows/release-train.yml').readAsStringSync();
    });

    test('the release train takes a validated_build input', () {
      expect(train, contains('validated_build:'));
    });

    test('a production-artifact-gate job exists', () {
      expect(train, contains('production-artifact-gate:'));
    });

    test('android-production CANNOT run without the gate', () {
      // The whole point: a forgotten checklist must block the promotion
      // rather than file a note. If this `needs` is ever dropped, the
      // gate becomes decorative.
      final idx = train.indexOf('  android-production:');
      expect(idx, greaterThan(0));
      final block = train.substring(idx, idx + 400);
      expect(block, contains('needs: [production-artifact-gate]'));
    });

    test('the gate refuses an empty value', () {
      expect(train, contains(r'if [ -z "${VALIDATED}" ]'));
      expect(train, contains('exit 1'));
    });

    test('the checklist it points at exists and names the #3590 path', () {
      final doc = File('docs/guides/production-artifact-gate.md');
      expect(doc.existsSync(), isTrue);
      final text = doc.readAsStringSync();
      // The gate is only worth as much as the steps behind it.
      expect(text, contains('Start a recording'));
      expect(text, contains('Stop the recording'));
      expect(text, contains('#3590'));
      expect(
        text,
        contains('Open Testing'),
        reason:
            'a sideloaded build has none of the transformation this '
            'gate exists to exercise',
      );
    });

    test('the F-Droid release dex-scan gate is still wired', () {
      // #4161 adds a gate; it does not replace the one that covers the
      // other end of the artifact matrix.
      for (final wf in ['fdroid.yml', 'fdroid-publish.yml']) {
        final text = File('.github/workflows/$wf').readAsStringSync();
        expect(text, contains('audit_no_gms.sh'), reason: wf);
        expect(text, contains('app-fdroid-release.apk'), reason: wf);
      }
    });
  });
}
