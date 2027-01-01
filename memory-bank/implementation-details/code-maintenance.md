# Code hygiene and maintenance (META-2)

META-1 records read-only audits. META-2 owns implementation and regression testing of maintenance findings across the existing game. Keep feature-specific physics and navigation decisions in T27b and T23a.

## Review practice

Trace scene resources, string-based calls, tests and tool entry points before removing code. Check saved games from earlier versions. Keep deliberate asset sources and separate local Blender backups from commits. Run affected Godot suites headlessly at 90 Hz and check the logs for script errors as well as exit codes.
