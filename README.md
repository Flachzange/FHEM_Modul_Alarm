# FHEM Alarm module

Development and maintenance repository for the official FHEM module `95_Alarm.pm`, originally written by Prof. Dr. Peter A. Henning.

**Official installation and updates use [FHEM SVN](https://svn.fhem.de/), not this GitHub repository.** GitHub is used for source development, issues, review and tests. The initial optimization in this repository is a development candidate, not an SVN release.

## Source and release baseline

- Official source: [FHEM/95_Alarm.pm in SVN](https://svn.fhem.de/trac/browser/trunk/fhem/FHEM/95_Alarm.pm).
- Initial import: Git commit `96563429140adfeceb1bbe2ade1e39f7c3c7fe0d`, unmodified SVN file retrieved on 2026-12-28 (SHA-256 `de8e443a88ebe457d00e158d08a6c4e12805509f9df76128fca76c9f24b0933f`).
- Optimization commit: `c7ac322bcb6d41895721ae185425df2f8ad674d8`: named FHEM sleep timers, grouped delayed actor commands, coherent reading updates, corrected auto-cancel time interpretation, compatibility cleanup for legacy at-based actions.
- Current module licensing: GPL-2.0-or-later; see the original module header and [LICENSE](LICENSE). SVN expands the `$Id$` keyword; Git stores its unexpanded form.

## Development

Read [AGENTS.md](AGENTS.md) and [AGENTS-Alarm.md](AGENTS-Alarm.md). The shared rule revision is recorded in [.github/agent-rules.json](.github/agent-rules.json). Central registration is proposed in [FHEM_Agent_Rules PR #11](https://github.com/Flachzange/FHEM_Agent_Rules/pull/11). The consumer verification workflow needs to be pinned to a central commit containing the registration once that PR is merged.

The existing module expects the FHEM runtime and Perl JSON package. The related frontend `www/pgm2/alarm.js` remains in official SVN and is not modified in this repository's initial scope.

Tests (Python 3 and Perl with JSON, e.g. Debian `libjson-perl`):

```sh
python3 -m unittest discover -s tests -v
prove -v tests/alarm-timers.t
```

The Python checks cover source comparison, SVN keyword and line-ending handling. The Perl checks exercise actual Alarm_Exec using a static GetTimeSpec model and stubs for FHEM. They do not execute real notifications, actors, timers, persistence or the web interface. Locally these Perl checks passed with a temporary JSON::PP shim (no JSON operations exercised). Real FHEM integration, reentrancy, lifecycle and actual SVN/SSH publication checks remain required before release. See [issue #1](https://github.com/Flachzange/FHEM_Modul_Alarm/issues/1) for the separate time-format modernization.

## Local SVN publication

Requires Git, Python 3 and Subversion's command-line client (`svn` on PATH). On Windows, install TortoiseSVN's optional command-line client tools and configure SSH for the same existing FHEM developer working copy. Verify CLI access with `svn info` first; the GUI's SSH configuration may differ.

Clone the Git repository locally and keep the existing SVN working copy separate. The script stages only the module, not unrelated SVN changes or global CHANGED. Keep the Git ref corresponding to the last successfully published SVN module as the next baseline. If external SVN changes are detected, reconcile them into Git before proceeding.

Example in PowerShell, with the original import as baseline for the **first** publication only. Replace the checkout path with your actual path and choose the exact reviewed Git commit as the target:

```powershell
git clone https://github.com/Flachzange/FHEM_Modul_Alarm.git
cd FHEM_Modul_Alarm
$base = "96563429140adfeceb1bbe2ade1e39f7c3c7fe0d"
$ref = git rev-parse HEAD
$svn = "C:\Development\FHEM"
python scripts/publish-svn.py --checkout $svn --base-ref $base --ref $ref
```

The default command updates only the clean module, checks SVN HEAD against the baseline, stages the reviewed Git version and prints the SVN diff. It refuses to overwrite a locally modified file or diverging upstream version. Review the diff, test in FHEM and prepare applicable official CHANGED and commandref updates separately. No global CHANGED write is automated.

Only after explicit approval, using the same baseline and target:

```powershell
python scripts/publish-svn.py --checkout $svn --base-ref $base --ref $ref --commit --message "95_Alarm: optimize timers and reading updates"
```

The commit step requires an already staged, matching module and rechecks the SVN baseline. It commits only `FHEM/95_Alarm.pm`. After a successful release, record the published Git commit and resulting SVN revision as the next publication baseline; use it for subsequent releases instead of the original import. No SVN credentials or release automation run on GitHub Actions.
