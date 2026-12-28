# FHEM Alarm module

Development and maintenance repository for the official FHEM module `95_Alarm.pm`, originally written by Prof. Dr. Peter A. Henning.

**Official installation and updates use [FHEM SVN](https://svn.fhem.de/), not this GitHub repository.** GitHub is used for source development, issues, review and tests. The only exception is an [update source for testers](#test-version-through-fhem-update). The initial optimization on `testing` is a development candidate, not an SVN release.

## Branch strategy

- `main`: the module must match the current officially published SVN source (with the SVN Id keyword unexpanded). No unreleased module changes.
- `testing`: integration branch for unreleased development and regression tests; feature branches target it.
- After an explicitly approved publication, import the exact resulting SVN module into `main` and record the published Git revision and SVN revision. Do not merge development code into `main` before publication. Keep the GitHub infrastructure and adopted agent rules synchronized deliberately across branches. Because the original optimization was reverted on `main`, do not rely on a plain branch merge to reconstruct the published module; import and verify the SVN source.

## Test version through FHEM update

For testers only. This is **not an official distribution**: `testing` contains unreleased changes that may affect alarm behavior. The update source offers only `FHEM/95_Alarm.pm`; `www/pgm2/alarm.js` keeps coming from the official source.

Enter all commands one at a time in the FHEM command line. `update` runs in the background by default, so wait for it to finish before the next command.

**Before you start**, back up your configuration (`fhem.cfg`, or your configDB). Returning replaces only the module, not the configuration.

Set up:

```text
attr -a global exclude_from_update fhem.de.*:FHEM/95_Alarm.pm
update add https://raw.githubusercontent.com/Flachzange/FHEM_Modul_Alarm/testing/controls_alarm.txt
update force alarm
shutdown restart
```

The exclusion is required. Without it, every `update` first installs the official module and then the test version again. `attr -a` keeps existing exclusions. Afterwards a normal `update` also fetches new test versions. Whenever there is a new one, `update` and `update check` list all changes compared to the official version, taken from [CHANGED](CHANGED).

Show timestamp (UTC) and size of the test version fetched last. `main` and `testing` both report version `5.0`, so the version number does not tell them apart:

```text
{ (FileRead({FileName=>"./FHEM/controls_alarm.txt", ForceType=>"file"}))[1] }
```

Return to the official version:

```text
update delete https://raw.githubusercontent.com/Flachzange/FHEM_Modul_Alarm/testing/controls_alarm.txt
attr -r global exclude_from_update fhem.de.*:FHEM/95_Alarm.pm
update 95_Alarm.pm fhem
shutdown restart
```

Then restore your configuration backup, or check all time fields: the published module misreads three-part times such as `00:00:30` saved by the test version, so a level may never be armed. See [issue #1](https://github.com/Flachzange/FHEM_Modul_Alarm/issues/1).

Known limits:

- `update 95_Alarm.pm` without a source name ignores the exclusion and downloads both versions. Use `update force alarm` for the test version and `update 95_Alarm.pm fhem` for the official one.
- Do not rely on `restore`: FHEM keeps one restore directory per day, so a second update on the same day overwrites the saved module.
- GitHub caches files for up to 5 minutes. If `update` reports an unexpected size shortly after a change, the installed file stays; repeat the update later.

## Source and release baseline

- Official source: [FHEM/95_Alarm.pm in SVN](https://svn.fhem.de/trac/browser/trunk/fhem/FHEM/95_Alarm.pm).
- Initial import: Git commit `96563429140adfeceb1bbe2ade1e39f7c3c7fe0d`, unmodified SVN file retrieved on 2026-12-28 (SHA-256 `de8e443a88ebe457d00e158d08a6c4e12805509f9df76128fca76c9f24b0933f`).
- Optimization commit on `testing`: `c7ac322bcb6d41895721ae185425df2f8ad674d8`: named FHEM sleep timers, grouped delayed actor commands, coherent reading updates, corrected auto-cancel time interpretation, compatibility cleanup for legacy at-based actions.
- Current module licensing: GPL-2.0-or-later; see the original module header and [LICENSE](LICENSE). SVN expands the `$Id$` keyword; Git stores its unexpanded form.

## Development

Read [AGENTS.md](AGENTS.md) and [AGENTS-Alarm.md](AGENTS-Alarm.md). The shared rule revision is recorded in [.github/agent-rules.json](.github/agent-rules.json). Central registration is proposed in [FHEM_Agent_Rules PR #11](https://github.com/Flachzange/FHEM_Agent_Rules/pull/11). The consumer verification workflow needs to be pinned to a central commit containing the registration once that PR is merged.

The existing module expects the FHEM runtime and Perl JSON package. The related frontend `www/pgm2/alarm.js` remains in official SVN and is not modified in this repository's initial scope.

Tests (Python 3 and, on `testing`, Perl with JSON, e.g. Debian `libjson-perl`):

```sh
python3 -m unittest discover -s tests -v
# On testing (when the module contains the optimization):
prove -v tests/
```

The Python checks cover source comparison, SVN keyword and line-ending handling on both branches. The optimization-specific Perl tests are on `testing`; they must not be used to assert the old upstream implementation passes the optimization regressions. The Perl checks exercise the actual `Alarm_Exec`, `Alarm_Arm`, `Alarm_CreateNotifiers` and `Alarm_getsettings` with stubs for FHEM. `tests/alarm-config.t` runs them on a complete synthetic configuration (`tests/fixtures/alarm-config.cfg`) before and after saving the displayed values. They do not execute real notifications, actors, timers, persistence or the web interface. Locally these Perl checks passed with a temporary JSON::PP shim (no JSON operations exercised). Real FHEM integration, reentrancy, lifecycle and actual SVN/SSH publication checks remain required before release. See [issue #1](https://github.com/Flachzange/FHEM_Modul_Alarm/issues/1) for the separate time-format modernization.

Every change to the module must also update the source for testers:

```sh
python3 scripts/update-controls.py
```

Commit the resulting `controls_alarm.txt` with the module, and describe user-visible changes in [CHANGED](CHANGED). CI only checks it: the size must match, and in pull requests the timestamp must be newer if the module changed.

## Local SVN publication

Requires Git, Python 3 and Subversion's command-line client (`svn` on PATH). On Windows, install TortoiseSVN's optional command-line client tools and configure SSH for the same existing FHEM developer working copy. Verify CLI access with `svn info` first; the GUI's SSH configuration may differ.

Clone the Git repository locally and keep the existing SVN working copy separate. The script stages only the module, not unrelated SVN changes or global CHANGED. Use the verified `main` commit matching the published SVN module as the baseline and a specific reviewed `testing` commit as the candidate. If external SVN changes are detected, reconcile them into `main` and review their impact on `testing` before proceeding.

Example in PowerShell. Replace the checkout path with your actual path and review the exact candidate before publishing:

```powershell
git clone https://github.com/Flachzange/FHEM_Modul_Alarm.git
cd FHEM_Modul_Alarm
$base = git rev-parse origin/main
$ref = git rev-parse origin/testing
$svn = "C:\Development\FHEM"
python scripts/publish-svn.py --checkout $svn --base-ref $base --ref $ref
```

The default command updates only the clean module, checks SVN HEAD against the baseline, stages the reviewed Git version and prints the SVN diff. It refuses to overwrite a locally modified file or diverging upstream version. Review the diff, test in FHEM and prepare applicable official CHANGED and commandref updates separately. No global CHANGED write is automated.

Only after explicit approval, using the same baseline and target:

```powershell
python scripts/publish-svn.py --checkout $svn --base-ref $base --ref $ref --commit --message "95_Alarm: optimize timers and reading updates"
```

The commit step requires an already staged, matching module and rechecks the SVN baseline. It commits only `FHEM/95_Alarm.pm`. After a successful release, import the exact resulting SVN module into `main` and record the published Git commit and resulting SVN revision. Use the refreshed `main` as the next publication baseline. Make sure that `testing` contains at least the published state, so that the update source for testers never offers an older module than the official one, and remove the published entries from `CHANGED`. No SVN credentials or release automation run on GitHub Actions.
