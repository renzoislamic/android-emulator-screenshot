# android-emulator-screenshot

A real, hardware-accelerated Android emulator on a free GitHub Actions runner.
Boot one AVD, install an APK, launch the app, take screenshots, download them as
an artifact. No paid runners, no larger runners, no card.

Public repo, so Actions minutes are free and unlimited on standard
GitHub-hosted runners.

## Run it

Web: **Actions** -> **android-emulator-screenshot** -> **Run workflow**. Every
input has a default; press the green button for the standard run.

Command line:

```bash
gh workflow run android-emulator-screenshot.yml \
  -R renzoislamic/android-emulator-screenshot \
  -f apk_path=Sherkati-1.0.0.apk \
  -f package_name=com.dianaec.companyboard
```

Install an APK straight from a URL instead of the repo:

```bash
gh workflow run android-emulator-screenshot.yml \
  -R renzoislamic/android-emulator-screenshot \
  -f apk_url=https://example.com/app.apk \
  -f package_name=com.example.app \
  -f activity=.MainActivity
```

## Inputs

| Input | Default | What it does |
| --- | --- | --- |
| `apk_url` | empty | If set, downloads this APK on the runner and installs that instead of `apk_path`. Must be a public https URL. |
| `apk_path` | `Sherkati-1.0.0.apk` | APK committed in this repo. |
| `package_name` | `com.dianaec.companyboard` | Package to launch. |
| `activity` | empty | Activity to launch, e.g. `.MainActivity`. Empty means the app's launcher activity (via `monkey`). |
| `api_level` | `34` | Android API level of the AVD (Android 14), `google_apis`, `x86_64`. |
| `render_wait_seconds` | `45` | Wait after launch before the first screenshot. |
| `shot_count` | `4` | How many screenshots in this one boot. |
| `shot_interval_seconds` | `10` | Seconds between screenshots. |

## Outputs

- Artifact **emulator-screenshot** on the run page: `shot-01.png` ... `shot-NN.png`, `timings.txt`, `logcat.txt`.
- The same files committed to `screenshots/run-<N>-*`, so every frame has a plain public URL, for example
  `https://raw.githubusercontent.com/renzoislamic/android-emulator-screenshot/main/screenshots/run-8-shot-01.png`.
- `timings.txt` records emulator ready, network up, install, launch, and each screenshot with the focused window at that moment.

## What it does, step by step

`.github/workflows/android-emulator-screenshot.yml` does the CI plumbing; all of
the device work is in `scripts/emulator-run.sh`.

1. Enable KVM on the runner (the emulator is hardware accelerated).
2. `reactivecircus/android-emulator-runner` creates the AVD and boots it headless
   (`-no-window -gpu swiftshader_indirect -no-snapshot`), then runs the script.
3. The script waits for the emulator's network before launching anything. The AVD
   boots faster than wifi comes up, and a WebView app launched too early opens
   straight into its offline screen and never retries.
4. It disables the Pixel launcher. On a software-GPU runner the launcher goes
   unresponsive while the app renders and its "isn't responding" dialog lands on
   top of the screenshot.
5. Installs the APK, launches the app, waits `render_wait_seconds`, then takes
   `shot_count` screenshots `shot_interval_seconds` apart, logging which window
   has focus for each one.
6. Uploads the artifact and commits the frames to `screenshots/`.

## Numbers from real runs

- Emulator booted and ready: about 85-100 s after the run starts.
- Install: 2-7 s. Launch: 1-5 s. First paint of the Sherkati WebView: about 2.6 s
  after launch, so `render_wait_seconds=45` is generous.
- Whole run, four screenshots included: about 4-5 minutes wall clock.
- One network hiccup to know about: run 7 needed 137 s for the emulator's network
  to come up. The script waits up to 90 s for `ping 8.8.8.8`, so if a run shows
  `network_up_s` near that ceiling, the emulator's networking was slow, not broken.

## Limits

- 6 hour maximum per job (GitHub-hosted runner limit); this job sets a 30 minute timeout.
- Public repo only. On a private repo the same job would draw on the plan's
  included compute (GitHub Free: $12/month, Linux 2-core at $0.006/min) and then
  bill at that rate, so keep it public.
- `-no-snapshot` means every run is a cold boot; expect the numbers above, not an instant start.
