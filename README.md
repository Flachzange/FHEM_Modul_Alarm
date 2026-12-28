# FHEM Alarm module

Development and maintenance repository for the official FHEM module `95_Alarm.pm` and its web frontend `www/pgm2/alarm.js`, originally written by Prof. Dr. Peter A. Henning.

**Official installation and updates use [FHEM SVN](https://svn.fhem.de/), not this GitHub repository.** GitHub is used for source development, issues, review and tests. The initial optimization on `testing` is a development candidate, not an SVN release.

## Branch strategy

- `main`: module and `alarm.js` must match the current officially published SVN source (with the SVN Id keyword unexpanded). No unreleased module changes.
- `testing`: integration branch for unreleased development and regression tests; feature branches target it.
- After an explicitly approved publication, import the exact resulting SVN files into `main` and record the published Git revision and SVN revision. Do not merge development code into `main` before publication. Keep the GitHub infrastructure and adopted agent rules synchronized deliberately across branches. Because the original optimization was reverted on `main`, do not rely on a plain branch merge to reconstruct the published module; import and verify the SVN source.

## Source and release baseline

- Official source: [FHEM/95_Alarm.pm in SVN](https://svn.fhem.de/trac/browser/trunk/fhem/FHEM/95_Alarm.pm).
- Web frontend: [www/pgm2/alarm.js in SVN](https://svn.fhem.de/trac/browser/trunk/fhem/www/pgm2/alarm.js). Imported unmodified on 2026-12-28 from the GitHub mirror `mhop/fhem-mirror` (SHA-256 `86b1d188a4e1fb8cd6738a2835bb2474177fee315473d883cd4b8893b8c214f8`). The publication script compares it with SVN HEAD before every release.
- Initial import of the module: Git commit `96563429140adfeceb1bbe2ade1e39f7c3c7fe0d`, unmodified SVN file retrieved on 2026-12-28 (SHA-256 `de8e443a88ebe457d00e158d08a6c4e12805509f9df76128fca76c9f24b0933f`).
- Optimization commit on `testing`: `c7ac322bcb6d41895721ae185425df2f8ad674d8`: named FHEM sleep timers, grouped delayed actor commands, coherent reading updates, corrected auto-cancel time interpretation, compatibility cleanup for legacy at-based actions.
- Current module licensing: GPL-2.0-or-later; see the original module header and [LICENSE](LICENSE). SVN expands the `$Id$` keyword; Git stores its unexpanded form.

## Development

Read [AGENTS.md](AGENTS.md) and [AGENTS-Alarm.md](AGENTS-Alarm.md). The shared rule revision is recorded in [.github/agent-rules.json](.github/agent-rules.json). Central registration is proposed in [FHEM_Agent_Rules PR #11](https://github.com/Flachzange/FHEM_Agent_Rules/pull/11). The consumer verification workflow needs to be pinned to a central commit containing the registration once that PR is merged.

The existing module expects the FHEM runtime and Perl JSON package. Module and `www/pgm2/alarm.js` depend on each other: change and publish them together.

Tests (Python 3 and, on `testing`, Perl with JSON, e.g. Debian `libjson-perl`):

```sh
python3 -m unittest discover -s tests -v
# On testing (when the module contains the optimization):
prove -v tests/alarm-timers.t
```

The Python checks cover source comparison, SVN keyword and line-ending handling on both branches. The optimization-specific Perl tests are on `testing`; they must not be used to assert the old upstream implementation passes the optimization regressions. The Perl checks exercise actual Alarm_Exec using a static GetTimeSpec model and stubs for FHEM. They do not execute real notifications, actors, timers, persistence or the web interface. Locally these Perl checks passed with a temporary JSON::PP shim (no JSON operations exercised). Real FHEM integration, reentrancy, lifecycle and actual SVN/SSH publication checks remain required before release. See [issue #1](https://github.com/Flachzange/FHEM_Modul_Alarm/issues/1) for the separate time-format modernization.

## Local SVN publication

Requires Git, Python 3 and Subversion's command-line client (`svn` on PATH). On Windows, install TortoiseSVN's optional command-line client tools and configure SSH for the same existing FHEM developer working copy. Verify CLI access with `svn info` first; the GUI's SSH configuration may differ.

Clone the Git repository locally and keep the existing SVN working copy separate. The script stages only the module and `alarm.js`, not unrelated SVN changes or global CHANGED. Use the verified `main` commit matching the published SVN files as the baseline and a specific reviewed `testing` commit as the candidate. If external SVN changes are detected, reconcile them into `main` and review their impact on `testing` before proceeding.

Example in PowerShell. Replace the checkout path with your actual path and review the exact candidate before publishing:

```powershell
git clone https://github.com/Flachzange/FHEM_Modul_Alarm.git
cd FHEM_Modul_Alarm
$base = git rev-parse origin/main
$ref = git rev-parse origin/testing
$svn = "C:\Development\FHEM"
python scripts/publish-svn.py --checkout $svn --base-ref $base --ref $ref
```

The default command updates only these two files, checks SVN HEAD against the baseline, stages the reviewed Git versions and prints the SVN diff. It refuses to overwrite a locally modified file or diverging upstream version, and writes nothing unless both files pass. Review the diff, test in FHEM and prepare applicable official CHANGED and commandref updates separately. No global CHANGED write is automated.

Only after explicit approval, using the same baseline and target:

```powershell
python scripts/publish-svn.py --checkout $svn --base-ref $base --ref $ref --commit --message "95_Alarm: optimize timers and reading updates"
```

The commit step requires already staged, matching files and rechecks the SVN baseline. It commits the changed files among `FHEM/95_Alarm.pm` and `www/pgm2/alarm.js` in one SVN commit. In the FHEM `MAINTAINER.txt`, `alarm.js` currently falls under `www/pgm2/*` (rudolfkoenig): agree on responsibility before the first commit of that file. After a successful release, import the exact resulting SVN files into `main` and record the published Git commit and resulting SVN revision. Use the refreshed `main` as the next publication baseline. No SVN credentials or release automation run on GitHub Actions.
