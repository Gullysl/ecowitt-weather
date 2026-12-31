# Contributing

Thanks for considering a contribution! This started as a personal station project, so the
most useful contributions are bug reports, forecast/accuracy improvements and small focused PRs.

## Reporting bugs

Open an issue with:

- what you expected and what happened instead;
- whether it is on the Pi stack or the iOS app (include app version/build);
- relevant logs or API responses **with tokens, station coordinates, keys and database dumps removed**.

Please do not open a public issue for security problems; see [SECURITY.md](SECURITY.md).

## Pull requests

- Keep changes focused and explain the reason in the PR description.
- Match the existing style: Python uses only the standard library (no new runtime dependencies
  without discussion), and the iOS app targets iOS 16 with SwiftUI and Apple's design language.
- Do not commit secrets, `keys.env`, `weather.db`, backups, build products, IPAs or `.deploy.env`.
- Update `CHANGELOG.md` for user-visible changes.
- Run the checks below before submitting.

## Checks

```sh
python3 -m compileall -q api.py forecaster.py logger.py backup.py backfill.py probe_history.py forecast/local_forecast
sh -n app/tools/release.sh
# With a running server:
WEATHER_URL=https://your-server WEATHER_TOKEN=... python3 tests/api_contract.py
```

For app changes, build the Xcode project as described in the README (macOS + XcodeGen required).
CI runs the Python syntax check and shell syntax check on every push and pull request.

## Forecast changes

Forecast changes should be justified with verification numbers against station observations.
Keep the local model free of external model inputs; external providers such as Open-Meteo may
only be stored and scored as a separate benchmark.
