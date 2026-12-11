# Provenance and license scope

SwiftAttemptFence adapts the request/source/intent comparison approach in
Fotty Sports Hub's `PlaybackAttempt`, developed by the same maintainer,
Jelani Thomas (`jetboss`). The original implementation entered Fotty in commit
`9478a69` and its callback integration continued in `879bf24` in November 2026.

The standalone API uses general resource, intent and side-effect names so it
can be used in search interfaces, players and other asynchronous Swift apps.
The package has new public API documentation and independent regression tests.
It is not yet wired into Fotty as a package dependency; Fotty retains its
existing implementation and behavior.

Only the files published in this repository are offered under its MIT license.
No license is granted here to Fotty's other code, assets, branding, data or
services. No original application repository history is included.
