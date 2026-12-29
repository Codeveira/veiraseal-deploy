# Changelog

All notable changes to this deployment stack are documented here. See
`../veiraseal` for the application's own release notes.

## [Unreleased]

### Added
- Logging out of a session that came from VeiraHub sends the hub the login's ID token (`id_token_hint`), which VeiraHub v0.77+ needs to log out at once; without it the hub asks "Log out of VeiraHub?" first.
- Dynamic secrets: Cassandra connections can use TLS (`cassandra://...?tls=true`, `&insecure=true` for a self-signed node), and `veira attention` lists a role whose connection to another machine is unencrypted (MySQL without `tls=true`, MongoDB without `tls=true`, Postgres `sslmode=disable`, Elasticsearch `scheme=http`, Cassandra without `tls=true`) or skips the certificate check.
- `veira attention` lists a Postgres database on another machine reached without TLS (not a compose `postgres`/`db` service or localhost).
- New installs back up on a schedule: `.env.example` now sets `VEIRA_BACKUP_DIR=/data/backups` (daily, 7 kept). An existing `.env` without it is unchanged; add the line to turn it on.
- `veira attention` lists VeiraHub reached over plain http to another machine (the vault's hub token would cross the network unencrypted).
- `veira attention` lists SIEM forwarding over TLS set with `-insecure` (the collector's certificate unchecked: the audit log and its token could be read on the way).
- `make doctor` warns when `VEIRA_TRUST_PROXY` is off while the compose file publishes 8200 on 127.0.0.1 only (everyone then shares the proxy's address and login limit), when Docker keeps container logs without a size limit, and when `.env` can be read by other users of the host (the README now says `chmod 600 .env`).
- `veira server doctor` (`make doctor`) warns when a SQLite vault has no scheduled backups (`VEIRA_BACKUP_DIR` empty): losing the database file loses every secret.
- `veira veirahub connect -token -` reads the enrollment token from stdin (or `VEIRA_HUB_TOKEN`), keeping it out of the process list and shell history.
- `veira attention` says when LDAP is used without TLS, or with the directory's certificate unchecked.
- `veira attention` (and the web UI's Needs attention) says when the server runs in dev mode, its master key stored next to the database; `veira server doctor -dev` warns too.
- `make rotate-master-key`: backs up, stops the vault, re-encrypts everything under a fresh master key offline, swaps the key file and starts again, printing the new recovery key (key-file setup).
- `make doctor` runs `veira server doctor` in the running container.

### Security
- After 30 failed bearer tokens in 5 minutes from one address (its /64 for IPv6), the API answers 429 until the window ends. A good token is never counted.
- `make init` (and any new password) refuses the placeholders the examples ship, such as `.env.example`'s `VEIRA_ADMIN_PASSWORD=change-me-before-first-run`: left in place, it made an admin anyone who read the example could sign in as.
- Boolean `VEIRA_*` settings read `0`, `false`, `no` and `off` as off. Before, any non-empty value meant on, so `VEIRA_TRUST_PROXY=false` trusted X-Forwarded-For (letting a client set its own address past rate limits and a token's allowed networks) and `VEIRA_DEV=0` started the server with the insecure dev key.
- The per-address limits (logins, unseal, share links, public PKI) count an IPv6 address by its /64, so taking a fresh address of one's /64 for every try no longer gives a fresh allowance; and a limiter full of addresses within its window starts over instead of growing without bound.
- Webhooks, SIEM forwarding and OIDC fetches also refuse Alibaba Cloud's metadata address, 100.100.100.200 (not link-local, so not caught before).
- SIEM forwarding to an HTTP collector, and OIDC discovery and key fetches (CI trust rules, SSO), refuse link-local addresses (the cloud metadata service), as webhooks already did.
- On Postgres, `veira attention` (and the web UI's settings) and `veira server doctor` say when the vault connects as a superuser.
- `veira run` also refuses, unless `-allow-env` names them, variables that load or run code before the command: `GCONV_PATH`, `OPENSSL_CONF`, `GLIBC_TUNABLES`, `DOTNET_STARTUP_HOOKS`, the CLR profiler ones, `LUA_INIT`, `PHPRC`, `PHP_INI_SCAN_DIR`, `GIT_CONFIG*`, `GIT_EXTERNAL_DIFF` and other git helpers, `SHELLOPTS`/`PS4`, `ZDOTDIR`, `NODE_PATH`, `PERL5DB`, `PYTHONBREAKPOINT`, `SSH_ASKPASS`.
- **Breaking, as announced in v0.1.196:** `/metrics` is off unless `VEIRA_METRICS_TOKEN` is set (it answers `404`); with it, scrape with `Authorization: Bearer <token>`. The monitoring overlay now reads the token from `monitoring/metrics-token`.
- PKI: a CA can be limited to domains (`veira pki domains set`, `PUT .../pki/ca/allowed-domains`, `.../intermediates/{ca}/allowed-domains`): issue and sign under it then refuse other names and IP addresses. `-domains` / `permitted_domains` on creating a CA also writes them into its certificate as critical name constraints, kept on renew and rotate. CAs without a list issue for any name, as before.
- Coming in the next version: with no `VEIRA_METRICS_TOKEN` (`-metrics-token`) set, `/metrics` will be off, as in VeiraForge and VeiraHub, instead of answering anyone with project names and user counts. Set a token now and give it to your Prometheus scrape (`authorization: credentials: ...`) to keep metrics working.
- `veira run` refuses to start when the environment sets a variable that changes what a program runs before its own code (`LD_PRELOAD` and other `LD_*`/`DYLD_*`, `BASH_ENV`, `PATH`, `NODE_OPTIONS`, `PYTHONPATH`, `JAVA_TOOL_OPTIONS` and the like): whoever can write an environment could otherwise run code on the machine of everyone who runs a command with it. **If you keep such a variable on purpose** (e.g. `NODE_OPTIONS=--max-old-space-size=4096`), add `-allow-env NODE_OPTIONS` to the `veira run` command; the error names the flag to use.
- `nginx.conf.example` sets TLS 1.2 ciphers with forward secrecy only (Mozilla's "intermediate" set). nginx's default still allows RSA key exchange, where whoever later gets the certificate's key decrypts recorded traffic: worth copying into an existing proxy config.
- Responses carry `Cross-Origin-Opener-Policy: same-origin`: a site the web UI links to, or that opened it, gets no handle on its window (no swapping the tab for a look-alike login page).
- Compose: the vault container runs with a read-only root filesystem (`read_only: true`, `/tmp` in memory). It writes only to `/data`, so whatever got into it can't change its own binary or leave files elsewhere.
- Password checks no longer pile up in memory. Each Argon2 hash takes 64 MiB, and the login limit is per address, so logins from many addresses at once could add up until the vault was killed for lack of memory. Now at most one hash per CPU runs at a time (two at least), and the rest wait their turn.
- `.env.example` and the README explain what an empty `VEIRA_TRUST_PROXY` costs behind the local proxy: everyone shares the proxy's address and its limit of 10 logins a minute, so one client can hold up everybody's logins. Set it to 1 when the proxy is the only way in (the compose file publishes 8200 on 127.0.0.1 only).
- docker-compose.monitoring.yml: Prometheus and Grafana listen on 127.0.0.1 only (`MONITORING_BIND` to change it). Prometheus has no login, so on every interface it handed anyone the metrics `VEIRA_METRICS_TOKEN` keeps private.
- docker-compose.yml: `veira` and `veira-init` run with `no-new-privileges` and every capability dropped (the image is a non-root static binary that needs none).
- `/metrics` answered anyone. It names projects (per-project series) and counts users without a second factor. New `VEIRA_METRICS_TOKEN` (`-metrics-token`, 16+ characters): with it set, `/metrics` answers only `Authorization: Bearer <token>`. Without it, nothing changes (existing scrapes keep working) and the server logs a warning at startup. The monitoring stack shows where to put the token for Prometheus.
- Kerberos login with no accepted realm set took a ticket from any realm the KDC trusts, so in a forest or a domain with a trust, whoever runs the other domain could make an "alice" there and log in as this directory's alice. Empty now means the keytab's own realm. To let in more, list them (`-accepted-realm CORP.EXAMPLE,CHILD.CORP.EXAMPLE`).
- A CI/OIDC trust rule for your own issuer (a self-hosted GitLab, VeiraForge, a cluster) counted `ref=refs/heads/main` as pinning the source. Such an issuer serves many projects too, so a rule naming only a branch or environment let every project on it in. Generic claims (`ref`, `environment`, `sha`, run and pipeline IDs and the like) no longer count: a rule needs a claim on whose job it is (`project_path`, `project_id`, `sub`, …). Existing rules like that are listed under Needs attention.
- The live streams (`/v1/projects/…/secrets/stream`, which the agent uses, and `/v1/audit/stream`) checked the token once, when they opened. A token revoked or expired later, or a user disabled later, kept getting events, and a demoted admin kept the audit stream. The token is now checked again on every poll, and the stream ends with an error event once it is no longer valid.
- `veira run` passed `VEIRA_TOKEN` on to the command along with its secrets. If the app leaked its environment (a debug page, a crash report, `/proc/self/environ`), it gave away a token that outlives the app and may reach other environments or write. The command now gets the secrets only. `-pass-token` keeps the old behaviour for a command that calls `veira` itself (a token stored by `veira login` is unaffected).
- `.env` output (`pull`, `run`, the agent) double-quotes a value that contains a `'`, and in that case left backquotes unescaped. A secret such as ``it's `curl …|sh` `` then ran as a command when a shell loaded the file (`set -a; . ./.env`). Backquotes are now escaped like `$` (`` \` ``), and `veira`'s own `.env` reader takes them back.
- With `-trust-proxy`, the client address was the *first* `X-Forwarded-For` entry. The client writes that entry itself: proxies (nginx, Caddy, load balancers) append the address they saw, and HAProxy adds its own header line. Anyone could therefore pick their address, and get past a machine token's allowed networks (`-allowed-cidrs`) and the per-address login and rate limits, and into the audit log under any address. It is now counted from the right: the last address (the one your proxy added) by default, or with `-trust-proxy-hops N` (`VEIRA_TRUST_PROXY_HOPS`) the N-th from the right, for N proxies that each add one (a CDN in front of nginx is 2). A shorter chain falls back to the connecting address.
- `POST /v1/oidc/token` (unauthenticated) fetched the OpenID configuration of whatever issuer the not-yet-verified token named, before looking for a trust rule with that issuer. Anyone who could reach the vault could make it send GET requests to any address it can reach (an internal service, a cloud metadata endpoint; the path was theirs to choose too) and grow its issuer cache without limit. An issuer no trust rule names is now refused without being contacted.
- One-time share links are no longer used up by a link preview. The web UI handed out `…/v1/share/TOKEN`, which a single GET redeems, so pasting it into Slack, Teams or an Outlook mail (link previews, Safe Links scanning) burned the secret and handed its value to that service. Links are now `…/share/#TOKEN`: a page whose "Show the secret" button redeems it with a POST, and the token sits after the `#`, which browsers never send. `veira share create` also prints this link on stderr. `GET`/`POST /v1/share/{token}` still work for scripts.
- A CI/OIDC trust rule must now pin whose workflow it is: a claim rule whose value starts with a literal owner (`repository=acme/*`, not `*/shop` or none at all). For GitHub's and GitLab.com's shared issuers it must be on an owner claim (`repository`, `repository_owner`, `sub`; GitLab `project_path`, `namespace_path`, `sub`), since anyone there can get a token with any audience. `job_workflow_ref` doesn't count (anyone may call a public reusable workflow), nor does a GitHub `sub` that doesn't start with `repo:`/`repository_owner:` (an organisation picks its own sub layout, e.g. `workflow:deploy`). Existing rules are left as they are, and `veira attention` lists the ones that pin no owner. The docs' example used a `repo` claim, which GitHub tokens don't have, so the rule could never match; it now shows `repository`.
- Four-eyes could be passed by one person: a change requested as yourself could be approved with a write token you had made, and a change made through your token could be approved by you. Change requests are now approved or rejected only by a logged-in person who is neither the requester nor the maker of the token the request came from.
- Generated values have upper limits: at most 4096 characters, and RSA keys at most 8192 bits. A schema's generated keys are made on the server, where a huge length could take its memory or keep a CPU busy for hours.
- A `config.tpl` template rendered by the server (`render/template`, `veira pull -template`) could be written to run without end or fill the server's memory (`{{range 1000000000}}`, templates calling templates), by anyone allowed to read the secrets. `range`, `define` and `template` are now refused (a config file has nothing to loop over) and the output is capped at 8 MiB. Functions that make strings (`printf`, `print`, `html`, `js`, `urlquery`, `base64`, `urlencode`, `dsn`) are capped the same way, so nesting them (`urlquery (urlquery ...)`) or a huge `printf` width can't build gigabytes before anything is written. `printf` widths taken from an argument (`%*d`) are refused.
- A failed webhook or SIEM delivery no longer shows its URL in the error ("send a test event", the webhook's last result, the server log): a Slack-style webhook keeps its token in the path.
- Sync connectors (GitHub, GitLab, Gitea, Jenkins, Vercel, Heroku, Kubernetes, VeiraForge, AWS, Azure) no longer follow a redirect to another host or from https to http. Go's HTTP client carried GitLab's token header to any host and, on a 307/308, re-sent the request body with the secret values to wherever the redirect pointed; such a sync now fails asking for the new address. Redirects on the same host (also from http to https) still work, and the `veira` CLI follows the same rule for its own server.
- `veira push -prune` no longer sends a name the target wouldn't take: the list of what was pushed lives on the server, where anyone who may write the environment can add to it, so a name with a `/` or `..` could have made a prune reach another API path with the pusher's GitHub token. Such names are reported and skipped, and the GitHub connector escapes the owner, repository and secret name in its paths.

### Added
- `veira user breached-passwords [on|off]`: the breached-password check from the CLI, as the other sign-in settings already were.

### Fixed
- `GET /v1/audit/export` streams the log a page at a time instead of reading it all into memory first, so a long audit log no longer needs its whole size in RAM. Output is unchanged.
- `veira run` with a secret over 128 KiB (Seal allows 256 KiB) said only "argument list too long"; it now names the secret and says to read it into a file with `veira get`.
- `veira set -binary` into an environment with four-eyes approval: once approved, the value was saved as plain text, so `get -binary` and the Kubernetes format treated its base64 as literal text. The change request now keeps the encoding (a database migration adds the column).
- Once a login lockout has run out, the count of wrong passwords or codes starts over. Before, the first wrong one after it locked the account for another hour, without the lockout being audited or notified again.
- `veira login` (and the LDAP, Kerberos, SSH-key and device logins) warn when `-addr` is plain http to another machine, as the other commands already did: the password and the token it gets back cross the network readable. The check that tells this machine from another one now looks at the whole host, so `http://localhost.example.com` no longer counts as local.
- `veira login` asking again for a two-factor code after a wrong one gave up after 5 tries as meant only in the LDAP, Kerberos and SSH-key logins: the password login's counter ran backwards and never stopped. A code from `VEIRA_TOTP_CODE` that's refused is no longer sent again and again (until the account locked) in any of them.
- Live streams no longer break off after a minute: the server's 60-second write timeout ended every one of them, so `veira audit stream` stopped and `veira agent -stream` kept reconnecting. `GET /v1/audit/stream` and `.../secrets/stream` now last as long as the client reads them.
- `veira login` (and the other ways of logging in from the CLI) makes the stored token file readable by its owner only even when one already existed with wider permissions.
- The rsync backup mirror refuses a destination whose host or path starts with "-" (ssh would take it as an option) and ends rsync's options with "--".
- `veira token max-days`, `veira user inactive-days`, `veira user idle-logout` and `veira 2fa require` show what applies, VeiraHub's stricter baseline included (they showed only the setting here, so could say "no limit" while the hub set one).

### Added
- Monitoring: `VeiraUnusualRead` alert as soon as `veira attention` lists an unusual secret read.

- Unusual reads (v0.1.195): a person or token reading an environment or group it hadn't read in over 30 days is audited (`secret.unusual_read`), sent to webhooks subscribed to that event and listed under `veira attention` for 7 days. AppRole and CI OIDC tokens count as their role, a new reader learns for a day, and the first check after the upgrade learns the last 30 days from the audit log.

- VeiraHub: when the hub replaces its configuration signing key, the vault pins the new one from the hub's handover (signed by the key pinned at connecting) at the next sync, without connecting again; one the pinned key didn't sign is refused. Audited as `veirahub.signing_key_replaced`.

- Audit log anchor: after each daily check that passes, the server records an `audit.anchor` entry with the chain's newest entry and its hash, so SIEM forwarding holds the head even on a quiet day.

- Needs attention: put an item off for 7 days (the web UI's button, `veira attention snooze KEY`, `POST /v1/attention/snooze`), so an accepted one doesn't hide new ones; it comes back after the week or at once if its text changes. Audited as `attention.snooze` / `attention.unsnooze`.

- With VeiraHub v0.70+, the hub's saved baseline (What each tool should ask) applies wherever it's stricter than the settings here: two-factor login, idle logout, locking unused accounts, the machine token limit, the access review interval and the Have I Been Pwned check. Settings → Users shows what the hub sets.
- Settings → Users → breached passwords (`PUT /v1/breached-passwords`): optionally refuse a new password that's in a known data breach, by asking Have I Been Pwned with k-anonymity. Off by default; if the service can't be reached the password goes through. Audited as `user.check_breached_passwords`.

- `veira recipient keygen` notes that an e2ee recipient key is X25519, which isn't post-quantum (a hybrid X25519 + ML-KEM key is planned).

- `backup.sh` removes a snapshot a killed run left in `./data` (over an hour old).

- A scheduled backup gets its name only once written whole and synced, so a disk filling up or a crash halfway no longer leaves a cut-off file that pruning counts as a backup. Temp files a backup killed halfway left (an unencrypted snapshot among them) are removed by the next one once an hour old.

- `veira server doctor` reports the free disk space where an SQLite database is, warning on the same rule as `veira attention` (under 2 GB or a twentieth free).

- `veira doctor` says until when the server's HTTPS certificate is valid, and warns with under two weeks left (whoever terminates TLS: `-tls-domain` or a reverse proxy).

- `/metrics` gets `veira_database_size_bytes`, and on Postgres `veira_database_table_size_bytes{table}` (the 8 largest).

- With `-tls-domain`, `veira attention` points out an HTTPS certificate that hasn't been renewed (under 14 days left; Let's Encrypt renews 30 days ahead) or has expired. `/metrics` gets `veira_tls_certificate_expiry_timestamp_seconds{name}`, and the alert rules `VeiraTLSCertificateNotRenewed`.
- Fixed (v0.1.186): only a changed SIEM destination clears the old failure; setting the same one again keeps it.
- The server checks the audit log's hash chain and signatures daily on its own (a few minutes after start, then every 24 hours); one that doesn't check out is in `veira attention` (new kind `audit`), with metrics `veira_audit_check_ok` and `veira_audit_check_timestamp_seconds` and alert VeiraAuditLogTampered.
- `veira attention` (kind backup) points out the SQLite database's or `-backup-dir`'s file system running out of space (under 2 GB or a twentieth of the disk); metrics `veira_disk_free_bytes{what}` and `veira_disk_total_bytes{what}`, and alert VeiraDiskLow.
- A new SIEM destination drops the old one's failure from `veira attention` right away.

- `veira attention` (kind `pki`) also warns 30 days before the CA certificate LDAP's TLS is checked against runs out. `ldap set`'s `-ca-cert-file` is now in the usage.

- `veira attention` (kind `pki`) warns 30 days before the CA certificate an enabled mTLS login rule checks client certificates against runs out.

- `veira attention` (and Settings → Needs attention) lists a dynamic secret's credential that expired over 15 minutes ago but couldn't be dropped from its database, where it still works, with the `veira dynamic revoke` to retry.
- Web UI: a global admin sees how many things `veira attention` lists next to Settings.
- `veira attention` and `veira_attention_items{kind="pki"}`: a project's root or intermediate CA expiring within 30 days, or expired.
- The sign-in settings reported to VeiraHub carry what `veira attention` lists, by kind; VeiraHub v0.59+ shows it.
- `veira attention` and `veira_attention_items{kind="backup"}`: a failed scheduled backup, restore drill or mirror copy.
- `veira attention` (and `veira_attention_items{kind="integration"}`): forwarding to the SIEM failing, or a webhook whose last delivery failed.
- `veira expires PROJECT/ENV KEY DATE|-clear` (`PUT .../secrets/{name}/expiry`): when a secret's value stops working outside the vault; rotation-status, the rotation_due webhook, the overdue metric and `veira attention` use it as the deadline, attention warns 14 days ahead.
- Metric `veira_attention_items{kind}` and alert VeiraNeedsAttention: what `veira attention` lists, for one alert.
- `veira attention` says when the last 3 or more calls to VeiraHub failed, and why.
- `veira token max-days -apply` / `POST /v1/token-policy/apply`: shorten machine tokens already made that outlive the limit.
- Connected to VeiraHub v0.54.0 or later, Veira Seal replaces its Tool API token about every 90 days on its own (the old one works for another hour).
- `veira attention` lists machine tokens in use that stop working within 7 days, with the rotate command.
- `veira attention` lists machine tokens made before the lifetime limit that outlive it; the settings page has the limit too.
- The sign-in settings reported to VeiraHub include the machine token lifetime limit.
- `veira token max-days [DAYS]` / `GET|PUT /v1/token-policy`: the longest a machine token made or rotated by hand may work ("never" included); tokens already made keep their expiry.
- `veira attention` also lists machine tokens that still work but haven't been used for 90 days, with the command to revoke each.
- `veira attention` also lists admins without a second factor.
- The sign-in settings reported to VeiraHub include how many admins have no second factor (break-glass accounts left out).
- Metric `veira_secrets_rotation_overdue{project}` and alert VeiraSecretRotationOverdue.
- `veira attention` / `GET /v1/attention` and a box in the web UI settings: projects whose access review is over 90 days old, overdue secret rotations, and licence notices, in one list.
- pgx v5.14.0.
- Connected to VeiraHub v0.45 or newer, Veira Seal reports its own sign-in settings to the hub when they change, and hourly: required 2FA, idle logout, locking unused accounts, and the oldest of the projects' last access reviews. The hub shows them on its page. An older hub is left alone.
- Web UI: Settings → Users has a sign-in policy section: require two-factor login, log out after minutes without use, lock accounts unused for days. Before, these were only in the CLI and API.
- `veira user idle-logout MINUTES` (GET/PUT /v1/idle-logout): a login ends after that many minutes without a request (15 to 720; 0, the default, is off). Logins already made follow it, and machine tokens aren't affected. Audited as user.idle_logout.
- A login through VeiraHub now also ends after the hub's idle time (session.idle_minutes in its pushed configuration), not only after its maximum length.
- New passwords that are too easy to guess are refused: common ones, simple patterns, or the account's own name with digits around it (NIST SP 800-63B). Checked locally. Existing passwords keep working.
- `veira 2fa require on` (`PUT /v1/require-2fa`): every account that logs in with a password (local or LDAP) must set up an authenticator app or a passkey first. Until then other calls get 403 `2fa_setup_required` and the web UI opens Account security. The last second factor can't be turned off. SSO accounts and machine tokens aren't affected.
- `veira user inactive-days DAYS` (`PUT /v1/inactive-policy`): lock an account with no login and no use of its login tokens for 30–3650 days and revoke its tokens. Global admins and break-glass accounts are left out. It stays locked through VeiraHub until `veira user unlock`, which restarts the count. `veira user list` marks who goes within a week. Audited as `user.disabled_inactive` and sent to `account.security` webhooks; metric `veira_users_soon_disabled`.
- Metric `veira_access_review_last_timestamp_seconds{project}` and alert VeiraAccessReviewOverdue (90 days by default).
- Metric `veira_leakcheck_queries_total{outcome}`: leak-check queries by clean, leak_detected and old_value_leaked.
- The leak check reuses each key's HMAC index for a minute instead of decrypting the whole vault on every call.
- Leak-check keys can be made, listed and revoked in the web UI too (Settings → Leak check, global admins).
- MCP tools `secret_activity` (who read or wrote a secret), `unused_secrets` (keys nobody read lately) and `who_has_access` (members, roles, last access review; project-wide metadata tokens only).
- Leak check for code review (`POST /v1/leak-check`). A tool like Codeveira sends HMACs of the credentials its secret scanning found, keyed with a leak-check key (`veira leakcheck create NAME`). It learns which secret each one is, current or rotated away from, and never a value. Limited to 60 calls a minute per key (120 per address), audited as `leakcheck.query`, and a current match fires `secret.leaked`.
- An MCP server for AI assistants (`POST /v1/mcp`). It shows environments, secret names, versions, who changed what and rotation status, and never a value. It takes only a new metadata token (`veira token create -perm metadata`), which reaches nothing else in the API. Calls are audited as `mcp.call`.
- `veira push -prune` deletes in the target the names Seal pushed there before that the environment no longer has, never a secret set there by hand. `-prune -dry-run` lists them first. It works for every target (Vercel since v0.1.148). Seal now notes what each push put where (`/v1/projects/{p}/envs/{e}/pushed-names`), so names pushed before this version are left alone.
- The audit log page shows the newest 200 entries on every licence (`GET /v1/audit/recent`, global admins only). Export, SIEM forwarding and the live tail stay Enterprise.
- Account security has a "Recent security activity" table: your own logins, failed attempts and security changes from the last 90 days (`GET /v1/whoami/activity`), on every licence.
- The breakglass account is no longer locked for an hour after ten wrong passwords or codes. Each further failure only holds it for a pause that doubles up to one minute, still far too slow to guess a code. That way nobody who knows its name can shut it while single sign-on is down. The `user.locked_out` alarm still fires.
- Fixed: the audit CSV export also neutralizes a cell starting with a line feed or a full-width ＝＋－＠, which some locales read as a formula.
- Fixed, security: audit webhooks no longer follow a receiver's redirect, which used to carry the signed event to a host the admin never configured. They also refuse link-local addresses, which include the cloud metadata service. The check runs on the address actually dialed.
- Fixed, security: `veira github-actions-env` (the GitHub Action) wrote each secret line to `::add-mask::` unescaped. The runner decodes `%25`, `%0D` and `%0A` in a command's value, so a secret containing `%25` was masked as a different string and stayed readable in the job log. `%` and CR are now escaped the way actions/toolkit does.
- Fixed (found by fuzzing): `-format env` wrote a value that starts or ends with a vertical tab, form feed or no-break space without quotes, and reading it back (`veira push`/import, dotenv libraries) lost that character. Such values are quoted now. `-format yaml`, `compose` and `helm` wrote DEL and C1 control characters raw, so YAML readers refused the whole file; they also wrote NEL, U+2028 and U+2029 raw, which readers turned into a space. All of these are escaped now. `-format shell` was fuzzed too: sourcing it never runs anything a value contains.

- `server serve` with `-backup-dir` / `VEIRA_BACKUP_DIR` on Postgres now refuses to start and tells you why. Scheduled backups copy the SQLite file, so before, every backup failed later, on every replica. On Postgres, use pg_dump, pg_basebackup or snapshots.

- Ten wrong passwords or second-factor codes in a row lock the account for an hour, even against the right ones. The count is stored in the database, so all replicas share it, and only a complete sign-in clears it. The lock is audited as `user.locked_out` and sent to `account.security` webhooks; `veira user unlock` ends it early. Before, the only limit was 10 attempts per minute per IP, kept in each replica's memory.

- CI tests the PKCS#11 sealer (veira-pkcs11) against a real SoftHSM2 token, including a wrong PIN.

- CI runs the tests that need real services against Postgres, MySQL and OpenLDAP; before, they were skipped. This includes a new test of two replicas on one Postgres database.

- Helm chart 0.1.2: `database.existingSecret` (a Postgres DSN from a Secret), and `replicaCount > 1` with Postgres plus the key from a Secret; the chart refuses other combinations. Fixed: with `sealer.existingSecret`, the key file was mounted 0644 at a path where veira refuses a key readable by others, so the vault started sealed. It is now mounted under `/run/secrets/sealer`. Checked on k3s with two replicas on Postgres: both unseal, one runs the background jobs, and a token and data from one replica work on the other.

- Postgres: replicas starting at once no longer race through the same migrations, where one failed on `schema_migrations`. Migrations now run under an advisory lock.

- Postgres: `veira server init` failed with `syntax error at or near "OR"`. Initialization used SQLite's `INSERT OR IGNORE`, so a Postgres-backed vault could not be created at all. Device login (`veira login -device`) and the scheduler's sweep of it also failed, because millisecond timestamps overflowed `int4` columns; migration 44 widens them. The vault and server test suites now also pass with Postgres as the backend.
- Several replicas on one Postgres database: the background scheduler runs on one replica only, the one holding a Postgres advisory lock, and another takes over if it stops. Checked live with two replicas and a killed leader. Before, every replica ran every job, so key rotations and expiry webhooks happened once per replica.

- Web UI: below Enterprise, the **Audit log** page (which reads through the Enterprise-only export) now has an Enterprise+ badge like Export audit log and explains itself in the table. Before, it showed the server's 403 as an error banner. Smoke-tested in Chromium: project, environment, secret, machine token, user, TOTP setup and login with the code, password change, audit page; no JavaScript errors.

- Two-factor login: an authenticator code works once. The same code a second time is refused, even within the roughly 90 seconds it stays valid, and so is an older one, per RFC 6238 section 5.2. This covers a code seen over a shoulder or caught in a proxy log. Migration 43 adds `users.totp_step` (SQLite and Postgres). Confirming 2FA setup only checks the code, so it can still be used for the login right after.

- Web UI: an account with two-factor login could not log in from the browser. The UI took every 401 for an expired session, including `/v1/login`'s own `totp_required`/`webauthn_required` answers, so it showed "session expired" and never offered the code field or the passkey button. A wrong password showed the same message. Only a request that carried a session now counts as expired. Checked in Chromium with a virtual authenticator: adding a passkey, logging in with it, and refusing a copied key.

- Passkey login refuses a key whose signature counter went back. That is the WebAuthn sign of a copied key; the library flagged it, but the login went through anyway. Synced passkeys, which always report 0, are not affected. The refusal is audited as `denied: key counter went back (possible copy)`. The same check is in VeiraHub, where it was verified live in Chromium with a virtual authenticator.

- `veira run`: when the command is killed by a signal, veira now exits with 128+N, as a shell does: 137 for SIGKILL (an OOM kill, say) and 143 for SIGTERM. It exited 255 before, which a CI system or systemd couldn't tell apart from a failure. Exit codes, stdin, environment and SIGTERM forwarding were checked against a real server.

- GitLab CI template: the `veira.env` dotenv artifact holding the fetched secrets now has `artifacts: access: developer` (GitLab 16.11 or later). Before, anyone who could see the pipeline could download it for its hour, and on a public project that is everyone. The template README now says what GitLab does with the values: dotenv variables are not masked; limits are 5 KB and, by default, 20 variables; there are no line breaks. It recommends `veira run` inside each job for anything sensitive.

- Jenkins plugin 0.1.1 (`withVeiraSecrets`): fetched values were printed as they are in the console log (`sh 'echo $DB_PASS'` showed the secret), and were written as plain text into the build's saved pipeline state (`program.dat`) whenever the build paused or the controller restarted. They are now masked as `****` by the same matcher `withCredentials` uses, and kept as Jenkins `Secret`s, so program.dat holds them encrypted. Checked on a real Jenkins LTS (jdk21) with a Seal server: values reach `sh`, are masked, are absent from program.dat at an `input` step, and still work after a controller restart mid-block. Now needs the credentials-binding plugin.

- Helm chart 0.1.1: every pod restart after the first left the vault sealed. The kubelet's default `fsGroupChangePolicy` made `/data/veira.key` group-readable on each start, and veira refuses such a key file. The chart now sets `OnRootMismatch`, also for releases upgraded with `--reuse-values`. An install from chart 0.1.0 needs the key file's mode put back once; the chart README has the one-line fix. Found on k3s with the local-path provisioner. The error now names the file, its mode and the fix.

- SSO login with Keycloak: a group rule for `devops` now also matches `/devops`, which Keycloak sends when its mapper's "Full group path" is on (the default in its console); before, nobody got the rule's role. A nested group is matched by its whole path (`/eng/devops`). Checked end to end against Keycloak 26.4: PKCE S256, admin by group, no role without it, role gone after leaving the group, disabled user stopped at the IdP.

- S3 backup mirror: a `-backup-mirror-s3-prefix` (or object name) with a space, `+`, `&`, `=` or other characters outside SigV4's unreserved set now works; the request was signed over a differently encoded path than S3 checks, so every upload failed with `SignatureDoesNotMatch`. Checked against SeaweedFS (which validates SigV4) with boto3 as the reference: 1000+ objects listed across pages, a 6 MB backup, prefixes with spaces and UTF-8.

- The audit log's CSV export guards against formula injection: a cell starting with `=`, `+`, `-`, `@`, a tab or a carriage return (a failed login's typed name, a secret's path) gets a leading `'`, so a spreadsheet shows it rather than running it. The JSON export keeps every value as it is, for checking the chain.

- The `swarm` script no longer stops at an empty secret. Docker refuses one ("data is empty"), and with `set -e` the script ended there, every later secret left uncreated; it now skips it, saying so on stderr. Checked on Docker 29 in swarm mode, the values read back byte-for-byte from `/run/secrets`.

- The `k8s` format keeps an empty secret: it wrote `KEY:` with nothing after it, which YAML reads as null and `kubectl apply` as "remove this key", so the variable was missing from the Secret. It is now `KEY: ""` (checked on k3s, with every other value byte-for-byte).

- The `properties` format writes a character past the BMP (an emoji, some CJK) as a UTF-16 surrogate pair: it wrote `\u1f511`, which Java reads as four digits and a stray `1`. Checked with `java.util.Properties.load` (JDK 21).

- The `systemd` format works with `EnvironmentFile=`. It wrote every value as `$'...'`, which systemd doesn't parse (that's bash), so a service got `$'value'` with the dollar and quotes in every variable. It now uses single quotes, and double quotes with `\" \\ \` \$` escapes for a value with a `'`; checked against systemd 257 with line breaks, tabs, carriage returns, quotes and `$`.

- The `env` format reads back right in the common dotenv parsers. It double-quoted with backslash escapes, which Node's `dotenv` keeps as they are (`say \"hi\"`, `\$`, `\t` arrived with the backslashes), Ruby's `dotenv` 3 keeps `\n` literal in (a multi-line value or a key in PEM became one line), and godotenv cut at an escaped quote. A value now goes in single quotes, read literally by python-dotenv, Node's and Ruby's dotenv, godotenv, Docker Compose and a POSIX shell (checked against each); only one with a `'` (or a carriage return) is double-quoted. `veira import` now also reads quoted values that run over several lines, as those tools write them.

- Render format `gitlab` (`pull -format gitlab`, `render?format=gitlab`): a GitLab CI dotenv report written as GitLab parses it. GitLab keeps everything after `=` literally and expands `$NAME`, so the GitLab CI template (which used `format=env`) passed any value with a space, quote, `#` or `$` on with the quotes and backslashes the env format adds; the template now uses `gitlab`. A value GitLab can't carry (a line break, whitespace at either end) fails the job by name.

- The packaged GitHub Action works: it pointed at `uses: codeveira/veiraseal@v1` and the image `:v1`, neither of which exists while releases are 0.x, so every job using it failed to start. It is now `uses: codeveira/veiraseal@v0` (or a release, `@v0.1.128`); each stable release moves the image tag and the git tag `v0`.

- `import -from infisical` reads secrets as Infisical's own CLI and SDKs see them: `${OTHER}` references expanded (a `DATABASE_URL` built from references used to arrive as the literal `${...}` text) and secret imports included, the path's own secrets winning over imports and a later import over an earlier one. Checked against `infisical export` on a self-hosted Infisical v0.167.

- Event webhooks to Microsoft Teams and Mattermost: a Teams workflow address (`…logic.azure.com/workflows/…` or `…powerplatform.com/…/workflows/…`, which took over from the retired Office 365 connectors) gets each event as an Adaptive Card, and a Mattermost `/hooks/ID` as a chat line, instead of the JSON body they would refuse. In Mattermost and Slack a name can't ping `@channel` or show a link under a false name.
- README: pulling secrets into Kubernetes with External Secrets Operator's `webhook` provider and a read-only machine token (single keys or a whole environment), checked against ESO 3.0 on k3s. No new version needed.
- Seal v0.1.125: an LDAP server whose certificate names it only in its Common Name (Samba's self-made one) fails with an explanation of what to reissue, not just Go's x509 error.
- Seal v0.1.124: LDAP can count groups in groups, as Active Directory nests them (`veira ldap set -nested-groups`, or VeiraHub's "Count groups in groups"), so a group mapping for `devops` also covers people in a group inside it. Off by default.
- Seal v0.1.123: Kerberos login takes tickets from an MIT KDC (1.20 and later); they were refused because their PAC lacks the Windows logon info, which Seal doesn't use. Checked against a real MIT KDC.
- Seal v0.1.122: the licence notice says "1 day left" or "less than a day left" on the last days (it said "1 days left" / "0 days left"); `import` and `check` count in the singular for one secret or key.
- Seal v0.1.121: the Azure Key Vault sealer records which key version wrapped the master key and unwraps with it, so rotating the key in Key Vault no longer stops the server from unsealing. The service principal now also needs `get` on the key (the "Key Vault Crypto Service Encryption User" role has it). Checked against lowkey-vault, including a real rotation.
- Seal v0.1.120: the SIEM syslog sink can send over TLS (RFC 5425, `-network tls`, usually port 6514), on every platform; checked against syslog-ng.
- Seal v0.1.119 (Terraform provider): an environment without a parent no longer plans a replacement on every run; new `veiraseal_project_feature` resource; `terraform import` for environments, groups and group mounts.
- Seal v0.1.116–v0.1.118: the SFTP backup mirror works with a known_hosts written by OpenSSH (it used to fail with "key mismatch" when the server also had an ECDSA key) and names a missing directory; S3 mirror errors show the S3 code and message; PKI common names may contain spaces; `pki revoke` accepts a serial as OpenSSL prints it.
- `.env` now reaches the server for scheduled backups (`VEIRA_BACKUP_DIR`,
  `_EVERY`, `_KEEP`), passkeys (`VEIRA_WEBAUTHN_RP_ID`, `_ORIGIN`) and the
  public address SSO and PKI need. Setting them in `.env` used to have no
  effect, because the compose file didn't pass them to the container.
- Monitoring: alert rules in `monitoring/alerts.yml` (vault sealed, failed
  scheduled backup, backup that fails its restore check, failed mirror copy,
  backup overdue) and three backup panels on the Grafana dashboard. Needs
  Veira Seal v0.1.52 or later for the backup series.

### Changed
- `docker-compose.monitoring.yml`: Prometheus 3.17.0 and Grafana 12.4.17
  (security and bug-fix releases).

### Added
- `Makefile`: `deploy` target — the one command for the whole deploy
  operation (backup, pull `IMAGE_TAG`, recreate, wait for healthy), so the
  steps don't have to be assembled by hand or by a CI/CD job. `upgrade` is
  kept as an alias of `deploy`.
- README: "Alternative master-key sealers" section — how to switch
  `veira-init`/`veira` from the default `-keyfile` to AWS KMS, GCP KMS,
  Azure Key Vault, PKCS#11, TPM, age or Shamir (including Shamir's
  always-sealed-at-startup, manual-`veira unseal -share`-per-holder
  behaviour, which has no unattended-restart story by design).
- README: "Configuring LDAP, Kerberos, e2ee and dynamic secrets" section
  pointing at `../veiraseal/docs/api.md` — these are post-init HTTP
  API/CLI operations, not Compose/env-var options, so there was nothing
  to add to `.env.example` or `docker-compose.yml` for them.
- Initial Compose stack: `veira-init` (one-shot vault creation) + `veira`
  (long-running server), bound to `127.0.0.1:8200` by default.
- `nginx.conf.example` for TLS termination in front of the vault.
- `backup.sh` — on-demand encrypted snapshot into `./backup/`.
- `upgrade.sh` — backup-then-pull-then-recreate, fails safe (never touches
  the running container if the backup step fails).
- `Makefile` with `init`/`up`/`down`/`backup`/`upgrade`/`logs`/`ps` targets.
- `check.sh` — validates `backup.sh`/`upgrade.sh` syntax and
  `docker-compose.yml`, no Docker daemon needed (`make check`).
- `deploy.lock` guard (flock) in `backup.sh`/`upgrade.sh` — refuses to run
  a second deploy operation concurrently instead of racing the same
  `./data` bind mount (e.g. a cron backup firing mid-upgrade).
- `docker-compose.monitoring.yml` — optional Prometheus + Grafana overlay
  scraping the server's `/metrics` endpoint (Extended+ licence), with a
  provisioned "Veira Seal — Overview" dashboard. `make monitoring-up` /
  `make monitoring-down`.
