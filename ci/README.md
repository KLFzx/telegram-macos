# Mac check

Runs `swift test` for chosen packages on macOS, and builds the unchanged Mac app (`Telegram-Mac.xcworkspace`, scheme `Telegram`, Debug, Core Animation), opens it with the made-up account of `TG_OFFLINE_SEED` and keeps pictures, trees and logs. Only for the `ci-macos` branches of the fork: never merge this branch into a contribution.

## Test a contribution

Push the contribution branch to the fork as usual, without these files. Then start the workflow of the branch `ci-macos`, whose caches the run needs:

```sh
gh workflow run mac.yml -R KLFzx/telegram-macos --ref ci-macos -f ref=my-branch -f tests="Strings ChatUI:SomeTests" -f app=true -f open="settings"
```

| Input | Meaning |
|---|---|
| `ref`, `repo` | what to test; `ref` alone is looked up in the fork, nothing means the official `loom` |
| `tests` | packages for `swift test`, or `Package:Filter` |
| `app` | build the app and take pictures |
| `open` | routes of `tools/tgdev/tgdev open`, separated by spaces, one more picture each |

After a push of `ci-macos` the run takes the same names from `request.json`.

A test that fails twice, a test run without tests, an app that ends or doesn't answer, a window without the sample chat, and a picture that is missing, too small or blank fail the job.

## How it works

- `plan.py` resolves the commits and sorts the packages. One that names only folders in `packages/` needs no native library and starts at once.
- `native.sh` builds the libraries of `core-xprojects` in four groups with the maintainers' `scripts/configure_frameworks.sh`. Each group has its own cache, whose key covers its sources. libvpx, FFmpeg, OpenSSL, Opus, OpenH264, WebP and WebRTC are built for arm64 only.
- GitHub drops a job that finds no free macOS runner within 15 minutes ("The job was not acquired by Runner of type hosted"). That says nothing about the contribution: start it again with `gh run rerun <run> --failed`.
- The pinned commit of `submodules/telegram-ios` is not public, so the head of `loom-macos-pin` is used, as INSTALL.md says. `scripts/xcode27.sh apply` makes the local changes of XCODE27.md.
