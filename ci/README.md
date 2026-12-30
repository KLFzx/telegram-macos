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
| `ios_ref` | a commit of the public Telegram-iOS, whose branch `loom-macos-pin` moves. The job `plan` prints it as `ios_sha`. Give the one of an earlier run to find its finished app again and to compare two commits with the same engine |
| `open` | screen ids for `--open`, separated by spaces, one picture each; empty is the chat list. `chat.screen@7770002` opens it with `--peer 7770002` |
| `steps` | options before the picture, such as `--click 60,220 --night` |
| `systems` | `both`, `linux` or `windows` |
| `tests` | packages for `swift test`, or `Package:Filter` |
| `keep_state` | later runs start from the build folders of this one; only for official commits |
| `survey` | `report` runs `packages/TelegramHost/pages.py` of the tested commit over all pages, `pictures` also takes a picture by day of each page that opened, in 8 parallel jobs for each system |
| `cold` | uses no cache, and builds everything again |

Without `gh workflow run`, write the same names into `ci/request.json` and push `ci-base`.

A picture that is missing, too small or blank, a window without text, an exit status other than 0, a hang and a test run without tests fail the job.

The official `loom` doesn't build at every commit: its code and the Loom that it names can be out of step for some hours. Then a run of `loom` fails too, and so does each contribution that is based on that commit. Base the check on the last commit that built.

## All pages

```sh
gh workflow run full-app.yml -R KLFzx/telegram-macos --ref ci-base -f repo=TelegramMessenger/telegram-macos -f ref=<commit> -f systems=linux -f survey=pictures
```

The jobs start after the app is there and build nothing. The artifact `survey-<system>` has the table `pages.md` and the messages of `pages.py`, `pictures-<system>-<n>` the pictures and `index-<n>.tsv`, which says how each page was opened. Pages that need more than a chat are opened with `--pages`, where a page closes after a moment, so their pictures can show an animation that has not ended. A page that crashes or hangs is a line of the table and not a failed job. A page without a picture fails its job.

## Caches

- The finished app of the same commits is taken as it is, so another look at it takes a few minutes.
- The build folders are kept only by a run with `keep_state`, never by one of a contribution. All other runs start from the newest kept ones. Make new ones with `cold` and `keep_state` when contributions are based on a much newer `loom`: about 1 hour on Linux and 2 on Windows.
- GitHub gives a cache only to runs of the same branch, so other `ci-` branches start cold. All caches together may have 10 GB, the ones that were not used for the longest time go first.
- The kept build folders take about 4 GB for each system and a finished app 0.7 GB, so one set for each system and three apps fit. More push out other caches, also those of other `ci-` branches. Before a run with `keep_state`, delete the older set of that system: `gh cache list -R KLFzx/telegram-macos`, then `gh cache delete <key> -R KLFzx/telegram-macos`. Its runs start cold until the new set is there.
