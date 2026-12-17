#!/usr/bin/env python3
"""Changes a Horizon checkout so it builds as a library for iPhone. Run from the checkout's root.

Each change is small and named here, so updating to a newer Horizon shows what still applies.
"""
import pathlib, re, shutil, sys

here = pathlib.Path(__file__).resolve().parent
root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
failed = []

def change(path, old, new, why):
    p = root / path
    text = p.read_text()
    if new in text:
        return
    if old not in text:
        failed.append(f"{path}: {why}")
        return
    p.write_text(text.replace(old, new, 1))
    print(f"patched {path}: {why}")

# Our library joins Horizon's workspace, so Horizon's own [patch] fixes (wgpu-hal) apply to it.
shutil.copytree(here / "lodestone-horizon", root / "crates/lodestone-horizon", dirs_exist_ok=True)
change("Cargo.toml", "members = [", 'members = [\n    "crates/lodestone-horizon",', "add lodestone-horizon to the workspace")

# iOS gives the main thread 1 MiB; Horizon needs its guest stack, as under Rosetta 2.
change(
    "crates/horizon-guest-stack/src/lib.rs",
    '#[cfg(all(target_vendor = "apple", target_arch = "x86_64"))]\n    {\n        // SAFETY: pthread_main_np',
    '#[cfg(any(all(target_vendor = "apple", target_arch = "x86_64"), target_os = "ios"))]\n    {\n        // SAFETY: pthread_main_np',
    "run the game on a big enough stack on iOS",
)

if failed:
    print("These changes no longer apply to this Horizon:", *failed, sep="\n  ")
    sys.exit(1)
