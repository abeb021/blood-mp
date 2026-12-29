# Building and developing blood-mp

`blood-mp` builds from pure Blood plus a direct libmpv FFI:

- **Blood 0.0.26** (pinned in `workspace.blood`; do not float `main`)
- **Clang + LLD ≥ 16** (Blood's C compiler toolchain; `BLOOD_CC` points at clang)
- **libmpv** at link time (`-lmpv`) and `libmpv.so.2` at runtime
- **No C bridge, no C headers, no external Blood dependencies.** `src/mpv.blood` declares the
  libmpv C ABI directly and `package.blood` lists the exact symbols; only the shared library is
  needed to link/run.

There are two supported setups: the Nix flake (recommended; exact pinned toolchain and libmpv)
and a local distro toolchain.

## Nix (flake)

The flake provides the package, a dev shell, and a formatter for `x86_64-linux` and
`aarch64-linux`:

```sh
# Development shell: Blood 0.0.26, clang, lld, mpv/libmpv, ffmpeg, git, python3
nix develop

# Inside the shell
blood check
blood lint
blood test
blood build -o build/blood-mp
./build/blood-mp
```

Outside the shell:

```sh
nix build            # result/bin/blood-mp, with a Nix RPATH to libmpv.so.2
./result/bin/blood-mp
nix run              # build and run directly
nix fmt              # format Nix files
nix flake check      # evaluate packages, devShell and formatter
```

How the flake works:

- `nix/blood.nix` downloads the official Blood release tarball for the version in
  `workspace.blood` and verifies its SHA-256. The compiler is a prebuilt binary that requires its
  original glibc loader, so the `blood` wrapper runs it through `proot` with the Nix glibc loader
  bound at `/lib64` (`/lib` on aarch64), the same pattern as
  [`bloodshell`](https://github.com/NachoOsella/bloodshell).
- `nix/devshell.nix` sets `BLOOD_CC` to Nix's clang, adds libmpv's `lib/` to `LIBRARY_PATH`
  (link time) and `LD_LIBRARY_PATH` (runtime), and puts `clang`, `ld.lld`, `ffmpeg`, `python3`
  and `git` on `PATH`.
- `nix/package.nix` builds from a `lib.fileset` source containing `src/`, `package.blood`,
  `workspace.blood`, `LICENSE`, `README.md` and `docs/`. It runs `blood check` and
  `blood build -o build/blood-mp`, installs `$out/bin/blood-mp`, and uses `autoPatchelfHook` +
  `runtimeDependencies` so `libmpv.so.2` resolves from the Nix store without
  `LD_LIBRARY_PATH`.

NixOS/Home Manager modules are planned for a later milestone (M2); the flake currently exports
only packages, devShells and the formatter.

## Local toolchain (without Nix)

### 1. Install Blood 0.0.26

Download the release tarball for your architecture from
[`anomalyco/blood` releases](https://github.com/anomalyco/blood/releases/tag/v0.0.26)
(`blood-0.0.26-linux-x86_64.tar.gz` or `blood-0.0.26-linux-arm64.tar.gz`), extract it, and put
the `blood` binary on `PATH`:

```sh
mkdir -p "$HOME/.local/share/blood-0.0.26" "$HOME/.local/bin"
tar -xzf blood-0.0.26-linux-x86_64.tar.gz -C "$HOME/.local/share/blood-0.0.26"
ln -sf "$HOME/.local/share/blood-0.0.26/blood" "$HOME/.local/bin/blood"
blood --version   # blood 0.0.26 (...)
```

The `blood` binary expects the standard glibc loader at `/lib64/ld-linux-x86-64.so.2` (on
non-Nix distros this is already present; on NixOS use `nix develop` or the `nix/blood.nix`
wrapper).

### 2. Install compiler and libmpv

Blood shells out to clang/lld, and the app links `-lmpv`:

- **Ubuntu/Debian:**

  ```sh
  sudo apt-get install -y clang lld libmpv-dev ffmpeg git python3
  ```

  `libmpv-dev` provides `/usr/lib/x86_64-linux-gnu/libmpv.so` (link) and the runtime
  `libmpv.so.2`; `/usr/lib/x86_64-linux-gnu` is in the default loader path. If you only have
  `libmpv2`/`mpv` and no `-dev` package, `-lmpv` needs a `libmpv.so` symlink or use the Nix
  devShell.

- **Arch Linux:**

  ```sh
  sudo pacman -S clang lld mpv ffmpeg git python3
  ```

  `mpv` provides `libmpv.so` and `libmpv.so.2` under `/usr/lib`.

- **Fedora:**

  ```sh
  sudo dnf install clang lld mpv-libs-devel ffmpeg git python3
  ```

- **NixOS:** use `nix develop` (or `nix shell` with the flake's devShell); the system profile's
  `mpv` only provides the runtime library, not the linker-facing `libmpv.so`.

### 3. Check, test and build

```sh
export BLOOD_CC=$(command -v clang)
# Only needed when libmpv.so is not in a default linker directory (e.g. NixOS or /usr/local):
# export LIBRARY_PATH=/usr/lib/x86_64-linux-gnu

blood check
blood lint
blood test
mkdir -p build
blood build -o build/blood-mp
./build/blood-mp
```

`blood build` links with `-lmpv` (from `package.blood`'s `Link { libs: ["mpv"] }`), so the linker
must find `libmpv.so` via its default search path or `LIBRARY_PATH`. At runtime the binary needs
`libmpv.so.2`; if the loader cannot find it:

```sh
LD_LIBRARY_PATH=/usr/lib/x86_64-linux-gnu ./build/blood-mp
```

Headless checks and CI should avoid opening a GUI window in a live Wayland session; use
`vo=null`/`ao=null` (or a nested/headless compositor) for automated playback tests. The current
scaffold binary only creates and destroys a libmpv handle and prints the client API version, so
it runs without a display.

## CI

`.github/workflows/ci.yml` runs on pull requests, pushes to `main`, and manual dispatch:

1. `ubuntu-24.04` installs `clang`, `lld`, `libmpv-dev` and `ffmpeg`.
2. `anomalyco/blood/.github/actions/setup-blood@v0.0.26` installs Blood 0.0.26 (the version is
   also read from `workspace.blood`).
3. Runs `blood check`, `blood lint`, `blood test`, `blood build -o build/blood-mp`, and a
   bounded smoke run (`./build/blood-mp --version`).
4. While the workspace has no tests, `blood test` refuses with exit code 2 and the CI step
   treats that specific "no matching tests" result as a skip; any real test failure fails CI.

The Nix package is verified locally with `nix build` / `nix flake check`; CI does not run Nix
yet (a Nix job can be added once the build closure is cached in CI).

## Troubleshooting

| Symptom | Cause / fix |
| --- | --- |
| `cannot find -lmpv` | `libmpv.so` is not on the linker path. Install `libmpv-dev`/`mpv-libs-devel` or set `LIBRARY_PATH` to the directory containing `libmpv.so` (in `nix develop` this is done for you). |
| `error while loading shared libraries: libmpv.so.2` | Runtime library is not in the loader path. Use the Nix package (RPATH via `autoPatchelfHook`) or set `LD_LIBRARY_PATH` to the directory containing `libmpv.so.2`. |
| `blood: 0.0.25` or another version | `workspace.blood` pins `0.0.26`; make sure the 0.0.26 `blood` is first on `PATH` and matches `blood --version`. |
| `blood test` exits 2 with `refused : no matching tests` | There are no tests in the workspace yet; this is expected on the scaffold commit. |
| Blood compiler fails to start on NixOS | The prebuilt compiler needs the glibc loader it was built with; use the flake devShell / `nix/blood.nix` proot wrapper rather than running the tarball binary directly. |
