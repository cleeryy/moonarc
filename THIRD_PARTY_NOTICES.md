# Third-Party Notices

MoonArc is a fork of Moonlight iOS and includes or links against the following components:

| Component | License | Notes |
|---|---|---|
| Moonlight iOS (`moonlight-stream/moonlight-ios`) | GPL-3.0 | Base client (UI, video/audio pipeline, input, pairing) |
| moonlight-common-c (`moonlight-stream/moonlight-common-c`) | GPL-3.0 | Submodule; streaming protocol, FEC, control stream |
| Prebuilt dependencies (`moonlight-mobile-deps` via `setup-deps.py`) | Mixed open-source licenses | FFmpeg, OpenSSL, Opus, libexpat, SDL and related libraries |
| Sunshine / Apollo / Artemis | GPL-3.0 | Host protocol references and feature inspiration; no code copied unless noted in source headers |

MoonArc itself is distributed under the GNU General Public License v3.0; see `LICENSE.txt`.
