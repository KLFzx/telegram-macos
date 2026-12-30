# Full app check

Builds the unchanged app of `packages/TelegramHost` in Debug on Linux and Windows, opens it with the made-up account and an empty folder of samples, and keeps a picture, the tree and the log of each screen. Only for the `ci-` branches of the fork: never merge this branch into a contribution.

## Test a contribution

Push the contribution branch to the fork as usual, without these files. Then start the workflow of the branch `ci-base`, whose caches the run needs:

```sh
gh workflow run full-app.yml -R KLFzx/telegram-macos --ref ci-base -f ref=my-branch -f open="settings.general chat.screen" -f tests="ChatUI SettingsUI:SomeTests"
```

| Input | Meaning |
|---|---|
| `ref`, `repo` | what to test; `ref` alone is looked up in the fork, nothing means the official `loom` |
| `loom_ref`, `loom_repo` | another Loom than the pinned one |
| `gpui_ref`, `gpui_repo` | another gpui than the one Loom names |
| `open` | screen ids for `--open`, separated by spaces, one picture each; empty is the chat list |
| `steps` | options before the picture, such as `--click 60,220 --night` |
| `systems` | `both`, `linux` or `windows` |
| `tests` | packages for `swift test`, or `Package:Filter` |
| `keep_state` | later runs start from the build folders of this one; only for official commits |
| `cold` | uses no cache, and builds everything again |

Without `gh workflow run`, write the same names into `ci/request.json` and push `ci-base`.

A picture that is missing, too small or blank, a window without text, an exit status other than 0, a hang and a test run without tests fail the job.

The official `loom` doesn't build at every commit: its code and the Loom that it names can be out of step for some hours. Then a run of `loom` fails too, and so does each contribution that is based on that commit. Base the check on the last commit that built.

## Caches

- The finished app of the same commits is taken as it is, so another look at it takes a few minutes.
- The build folders of the official `loom` are kept by a run with an empty `ref`, or by one of an official commit with `keep_state`. Runs of contributions start from them and never save theirs. Start such a run when contributions are based on a much newer `loom`.
- GitHub gives a cache only to runs of the same branch, so other `ci-` branches start cold. All caches together may have 10 GB, the ones that were not used for the longest time go first.
- Two saved builds of one system hardly fit. After a newer one is kept, delete the older one: `gh cache list -R KLFzx/telegram-macos`, then `gh cache delete <key> -R KLFzx/telegram-macos`. The build folders also grow with every Loom they were used for, a `cold` run with `keep_state` makes them small again.
