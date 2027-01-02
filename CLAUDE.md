# CLAUDE.md

Translocator is a dual-pane file manager for macOS and Linux: one Rust core, a native app over it on each system.

## Where things are

- `crates/tl-model`: paths, entries, errors, and the pure halves of compare, sync, multi-rename, transfers and archives. No side effects.
- `crates/tl-app`: the Crux core: all state and behaviour. No files, no clock, no network; it asks for them as effects.
- `crates/tl-runtime`: carries the effects out on worker threads.
- `crates/tl-core`: the file system API that panes talk to, the registry of providers, the transfer engine.
- `crates/tl-local`, `tl-ssh`, `tl-s3`, `tl-webdav`: the providers. `tl-ssh` drives a plain remote shell through the system's OpenSSH client.
- `crates/tl-themes`: the colour schemes, for every shell.
- `crates/tl-ffi`: the bridge to Swift (UniFFI).
- `crates/translocator-gtk`: the Linux app, GTK 4 and libadwaita. `crates/translocator`: the older shell on GPUI, still tested, no longer packaged.
- `macos/`: the Mac app, SwiftUI. `macos/Sources/Islands` is made elsewhere and never edited here; `macos/Sources/Translocator/Core` is generated.

## Building and checking

```sh
macos/build-core.sh                          # the core's Swift side, after any change in crates/
macos/bundle.sh --release                    # the Mac app → target/Translocator.app
cargo build --release -p translocator-gtk    # the Linux app; scripts/linux-deps.sh build, once
cargo test --workspace                       # everything that needs no server
```

The tests of S3 and WebDAV skip themselves without a server: `scripts/s3-test-server.sh` and `scripts/webdav-test-server.sh` start one in Docker and print what the tests read; `--stop` ends it. For SSH there is `scripts/ssh-test-servers.sh` with `up`, `test` and `down`.

## Rules

- What both apps do is in `crates/tl-app`; a shell only shows it.
- Never try anything on real files, servers or bookmarks: give the app a home folder of its own.
