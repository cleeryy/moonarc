# Contributing to MoonArc

Thanks for your interest! A few simple guidelines:

1. **Open an issue first** for large features or architectural changes, describing the use case and the host used (Sunshine or Apollo).
2. **Keep the monochrome design**: the interface is intentionally black/white/gray only. Use `MoonArcColorForToken(...)` dynamic tokens (light/dark/high contrast), `MoonArcLocalized(...)` for strings, and add both English and French keys to `Localizable.strings`.
3. **Accessibility**: every new control needs an accessibility label/identifier, Dynamic Type support and VoiceOver-friendly traits.
4. **Tests**: run the relevant self-test harnesses (`SHADOW_SELFTEST=<mode>`) or `scripts/run_selftests.sh` before submitting a PR, and mention which modes you ran.
5. **Secrets**: never commit credentials, certificates, provisioning profiles or personal host addresses. Use RFC 5737 documentation addresses (`192.0.2.x`, `198.51.100.x`) in fixtures.
6. **Commits/PRs**: keep changes focused and describe the user-visible behavior and test evidence.

By contributing, you agree that your contributions are licensed under the GNU GPL v3.0.
