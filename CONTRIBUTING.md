# Contributing to MoonArc

Thanks for your interest! A few simple guidelines:

1. **Open an issue first** for large features or architectural changes, describing the use case and the host used (Sunshine or Apollo).
2. **Follow the neutral Apple design system**: system light/dark surfaces, one system blue accent, SF Rounded typography by default, native SF Symbols and standard controls. Use `MoonArcColorForToken(...)` dynamic tokens (light/dark/high contrast), `MoonArcLocalized(...)` for strings, and add both English and French keys to `Localizable.strings`. On macOS, keep `MoonArcMac/Sources/UI/Theme.swift` tokens in sync.
3. **Accessibility**: every new control needs an accessibility label/identifier, Dynamic Type support, Reduce Motion and VoiceOver-friendly traits.
4. **Tests**: run the relevant self-test harnesses (`MOONARC_SELFTEST=<mode>`), `scripts/run_selftests.sh`, `scripts/run_tv_selftests.sh` or `MoonArc --selftest` before submitting a PR, and mention which modes you ran.
5. **Secrets**: never commit credentials, certificates, provisioning profiles or personal host addresses. Use RFC 5737 documentation addresses (`192.0.2.x`, `198.51.100.x`) in fixtures.
6. **Commits/PRs**: keep changes focused and describe the user-visible behavior and test evidence.

By contributing, you agree that your contributions are licensed under the GNU GPL v3.0.
