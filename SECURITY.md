# Security

## Reporting a vulnerability

Please report security issues privately using GitHub's **Security → Report a vulnerability**
(Private Vulnerability Reporting) on this repository, rather than opening a public issue.
Include steps to reproduce and affected versions. Please do not include live tokens, keys,
station coordinates or database contents in reports.

## Supported versions

Security fixes are applied to the latest released version on `master`.

## Secrets and deployment

- Secrets live only on the Pi in `keys.env` (mode `600`) and in the app's settings; they are
  never committed.
- `weather.db`, `forecast_state.json`, `keys.env`, backups, IPAs and `.deploy.env` are ignored by git.
- The API binds to `127.0.0.1` and is intended to be reached through an authenticated reverse proxy
  or tunnel. Requests need the `X-Token` header.
- Keep SSH key-only, use a host firewall where appropriate, and rotate any token that has been
  shared or logged.

## Revoking credentials

Rotate your Ecowitt API keys, app token and tunnel credentials if a secret is exposed. Existing app
installations will need the new token entered in Settings.
