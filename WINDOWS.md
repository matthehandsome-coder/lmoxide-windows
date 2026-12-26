# LMOxide for Windows (Matt's build)

A copy of [LMOxide](https://github.com/LMOxide/lmoxide) v0.1.9 (commit 5375d41, MIT licence, all credit to its
authors) with its game content (LMOxide/lmoxide-content, commit 5f6c2c3) included, built as a Windows program by
`.github/workflows/windows.yml`, plus a one-click launcher in `windows/`:

- **Play LMO.bat** starts the server hidden, patches `LMO.exe` with the server's login key and points
  `LocalConfig.xml` at it (keeping the originals), opens `Launcher.exe`, and stops the server when the game closes.

Each push builds `LMOxide-Windows.zip` and attaches it to a release.
