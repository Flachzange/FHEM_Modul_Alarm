# AGENTS-Alarm.md — Alarm module

Read together with the canonical AGENTS.md.

- This repository develops the official FHEM module `FHEM/95_Alarm.pm` and its web frontend `www/pgm2/alarm.js`, originally by Prof. Dr. Peter A. Henning. The distribution channel is exclusively the official FHEM SVN trunk; do not generate GitHub update controls or a competing package.
- Preserve the existing GPL-2.0-or-later notice, UTF-8 BOM, SVN `$Id$` keyword and public interface. SVN expands the keyword; store the unexpanded form in Git.
- Preserve the behavior of existing configured alarm levels, sensor and actor commands, and generated `levelXonact/offact` attributes. No unsolicited actions, automatic regeneration, config migration or global save. Migration requires explicit approval.
- Treat alarm actions and cancellation order as safety-relevant. Test arm, delayed arm, cancel, disarm, auto-cancel and delayed actions, including different alarm levels and existing at-based configurations. Keep current short-format time semantics until an approved compatibility-preserving change.
- Named FHEM command-chain sleep is non-blocking only with a following command and initialized runtime; do not use Perl blocking sleep. Verify timer ownership, reentrancy, ID collisions, lifecycle and cancellation against FHEM core.
- Module and `www/pgm2/alarm.js` depend on each other: change, test and publish them together, and consider a browser or installation that still has the old version of one of them. Do not modify or publish files outside the explicitly approved scope.
- `main` mirrors the officially published SVN module and `alarm.js`; `testing` contains development candidates and their regression tests. Target feature branches at `testing`. After SVN publication, import the exact published files into `main`; never merge unreleased application code into `main`, and do not assume that a normal merge will reapply previously reverted code. Keep shared rules and other infrastructure aligned deliberately.
- Use focused branches for subsequent changes. Before SVN publication, compare the actual SVN version to the last published Git baseline, inspect the exact diff, validate against a real test FHEM and prepare user-facing CHANGED/commandref updates. SVN commit requires explicit maintainer approval; GitHub credentials and SVN SSH keys stay separate. Do not send SVN credentials to GitHub Actions.
- Initial imported optimization has isolated regression evidence only; real FHEM integration and lifecycle checks remain outstanding. See README.
