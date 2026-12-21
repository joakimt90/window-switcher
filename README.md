# WindowSwitcher

Native macOS menu-bar app and window switcher (AltTab-style), with trackpad gesture support. Written in Swift; no third-party dependencies.

## Requirements

- macOS 15 (Sequoia) or later
- Apple Silicon (`arm64`)

## Build

```bash
./build.sh
```

Compiles the Release binary for `arm64`, packages the menu-bar app with its icon, and verifies the ad-hoc signature. A successful build replaces the previous project-local bundle.

## Install

Quit any running WindowSwitcher copy first, then copy the packaged `WindowSwitcher.app` to `/Applications`.

## Status

Early build candidate; the feature set is still evolving.

## License

MIT — see [LICENSE](LICENSE).
