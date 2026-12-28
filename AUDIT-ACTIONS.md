# Audit log actions

Every entry in Veira Seal's audit log has an actor (`user:NAME`, `token:ID`,
`system` for the scheduler), an action from the list below, the object it was
done to (e.g. `shop/prod/STRIPE_KEY`; never a secret's value), the client's
address, an outcome and the request id. Entries are hash-chained and signed:
`veira audit verify` finds any that were changed or removed.

The outcome is `ok`, or why it didn't go through: `denied` (no permission, a
wrong password or code), `notfound`, `expired`, `conflict`, `error`, `failed`;
for sign-ins also `totp_required` / `webauthn_required` (the password was right,
the second factor is next), `key_required` and `no_hub_role`. A refused action
is recorded under the action that was attempted.

Reads are recorded as well as changes, so a SIEM can alert on, say, a token
reading secrets it never read before. `veira audit export` writes the log as
JSON or CSV, and the same entries go to a SIEM when one is set up
(both Enterprise). A test keeps this list in step with the code.

## Secrets

| Action | When |
|---|---|
| `secret.get` | A secret's value read (one key, or each key of a bulk read) |
| `env.read` | A whole environment read at once (`veira run`, `export`, `.env` download) |
| `secret.unusual_read` | Someone read an environment (PROJECT/ENV) or a group (`group NAME`) they hadn't read in over 30 days (actor: who read; AppRole and CI OIDC tokens count as their role). Also sent to `secret.unusual_read` webhooks and listed under Needs attention for 7 days |
| `secret.set` | A secret written or changed |
| `secret.delete` | A secret deleted (it stays in history) |
| `secret.harddelete.request` | A request to erase a secret and its history for good, waiting for a second admin |
| `secret.harddelete` | A secret and its history erased for good |
| `secret.list` | The keys of an environment listed (names only, no values) |
| `secret.history` | A secret's earlier versions listed |
| `secret.stream` | Someone followed an environment's changes live (`watch`) |
| `secret.kind.set` | A secret's kind (password, certificate, ...) set |
| `secret.protect.set` | A secret marked protected (changes need a change request) or unmarked |
| `secret.rotation_policy.set` | How often a secret has to be rotated set or cleared |
| `secret.expiry.set` | When a secret's current value stops working outside the vault set or cleared |
| `secret.rotation_status` | The rotation status report of an environment read |
| `secret.rotation_due` | The scheduler found a secret overdue for rotation (actor `system`) |
| `secret.mirror.create` | A secret copied into a mirroring environment |
| `secret.orphans` | The report of secrets nobody read for N days run |
| `secret.where` | The report of where one secret is used (reads by token and person) run |
| `secret.scan` | Hashes of found strings checked against the vault (`veira scan`), never the strings themselves |

## Projects and environments

| Action | When |
|---|---|
| `project.create` | A project created |
| `project.delete` | A project deleted |
| `project.get` | A project's details read |
| `project.parent.set` | A project made to inherit from another |
| `project.parent.unset` | A project's inheritance removed |
| `env.create` | An environment created |
| `env.delete` | An environment deleted |
| `env.list` | A project's environments listed |
| `env.approval.set` | Whether an environment's changes need approval set |
| `env.mirror.set` | An environment set to mirror another, or no longer |
| `env.mirror.backfill` | A new mirroring environment filled with its source's secrets |
| `env.rotate_key` | An environment's data key replaced |
| `scope.rotate_key.auto` | The scheduler replaced a data key that reached its rotation age (actor `system`) |
| `schema.set` | An environment's schema (required keys, formats) set |
| `schema.get` | An environment's schema read |
| `schema.delete` | An environment's schema removed |
| `schema.apply` | An environment checked against its schema |

## Members, access reviews and access requests

| Action | When |
|---|---|
| `member.grant` | Someone given a role in a project (or their role changed) |
| `member.revoke` | Someone's role in a project removed |
| `member.expired` | A time-limited membership ended by itself (actor `system`) |
| `access_review.report` | A project's access review report (who can do what) read |
| `access_review.confirm` | An access review confirmed as done, with a note |
| `accessrequest.create` | Someone asked for a role in a project |
| `accessrequest.list` | Access requests listed |
| `accessrequest.approve` | An access request approved |
| `accessrequest.reject` | An access request rejected |
| `accessrequest.cancel` | An access request withdrawn by whoever asked |

## Change requests

| Action | When |
|---|---|
| `changerequest.create` | A change to a protected secret or approval-gated environment proposed |
| `changerequest.list` | Change requests listed |
| `changerequest.review` | A change request's proposed change opened for review |
| `changerequest.approve` | A change request approved (and applied once it has enough approvals) |
| `changerequest.reject` | A change request rejected |
| `changerequest.cancel` | A change request withdrawn |

## Users and sign-in

| Action | When |
|---|---|
| `user.create` | An account created |
| `user.list` | Accounts listed (admins) |
| `user.login` | A sign-in with a password; `denied` when it failed, `locked` when refused because the account is locked for failed attempts, `totp_required` / `webauthn_required` when the second factor is next |
| `user.login.ldap` | A sign-in through LDAP |
| `user.login.kerberos` | A sign-in through Kerberos |
| `user.login.sso` | A sign-in through SSO (OpenID Connect) |
| `user.login.veirahub` | A sign-in through VeiraHub; `no_hub_role` when the hub gives the person no role here |
| `user.sshlogin` | A sign-in by signing a challenge with an SSH key |
| `user.webauthn.login` | A security key or passkey used to sign in |
| `user.devicelogin` | A device code exchanged for a session (`veira login -device`) |
| `user.devicelogin.approve` | A device login approved in the browser |
| `user.devicelogin.deny` | A device login denied in the browser |
| `user.logout` | A session signed out |
| `user.logout_everywhere` | Someone signed out all their sessions |
| `user.logout_by_admin` | An admin signed someone out of every session |
| `user.password.change` | Someone changed their own password, with the current one; `denied` when that was wrong |
| `user.password.set_by_admin` | An admin set someone else's password, signing them out everywhere |
| `user.password.reset_offline` | A password set on the server with the recovery key (`veira server reset-password`, actor `cli`), signing the account out everywhere |
| `user.logout.veirahub` | VeiraHub ended someone's sessions (back-channel logout) |
| `user.session_ended` | One of someone's sessions ended from the sessions list |
| `user.lock` | An admin locked an account |
| `user.unlock` | An admin unlocked an account (also ending a lock for failed attempts) |
| `user.require_two_factor` | An admin turned requiring two-factor login on or off (`veira 2fa require`); on/off is in the outcome |
| `audit.anchor` | The server, after a scheduled check of the audit log that passed: the chain's newest entry and its hash, in the outcome, so SIEM forwarding holds the head even on a quiet day |
| `attention.snooze` | An admin put a Needs attention item off for 7 days; the object is the item's, its text is in the outcome |
| `attention.unsnooze` | An admin showed a put-off Needs attention item again |
| `user.check_breached_passwords` | An admin turned looking new passwords up in Have I Been Pwned on or off (Settings → Users); on/off is in the outcome |
| `vault.attention` | Someone other than a global admin asked what needs attention (`veira attention`); only refusals are recorded |
| `user.idle_logout` | An admin set after how many minutes without use a login stops working (`veira user idle-logout`); the minutes are in the outcome |
| `user.inactive_policy` | An admin set after how many days without use an account is locked (`veira user inactive-days`); the days are in the outcome |
| `user.disabled_inactive` | The server locked an account not used for the configured days (actor `system`); also sent to `account.security` webhooks |
| `user.locked_out` | An account locked for an hour after 10 wrong passwords or codes in a row; also sent to `account.security` webhooks |
| `user.totp.enroll` | An authenticator app set up (not yet confirmed) |
| `user.totp.confirm` | An authenticator app confirmed with a code |
| `user.totp.disable` | An authenticator app removed |
| `user.webauthn.enroll` | A security key or passkey added |
| `user.webauthn.delete` | A security key or passkey removed |
| `user.sshkey.add` | An SSH key for signing in added |
| `user.sshkey.delete` | An SSH key for signing in removed |
| `user.recipientkey.add` | A public key for encrypted bundles and recovery added |
| `user.recipientkey.delete` | A public key for encrypted bundles and recovery removed |

## Tokens and machine identities

| Action | When |
|---|---|
| `token.create` | A machine token created |
| `token.list` | A project's tokens listed |
| `token.list_all` | Every token in the vault listed (admins) |
| `token.max_days` | An admin set the longest a machine token made by hand may work (`veira token max-days`); the days are in the outcome |
| `token.max_days_applied` | An admin shortened the machine tokens outliving the limit (`veira token max-days -apply`); how many is in the outcome |
| `token.rotate` | A token replaced with a new one (the old one may keep working for a grace period) |
| `token.revoke` | A token revoked |
| `token.expiring` | The scheduler found a token that expires soon (actor `system`) |
| `approle.create` | An AppRole created |
| `approle.delete` | An AppRole deleted |
| `approle.get` | An AppRole's settings read |
| `approle.list` | AppRoles listed |
| `approle.login` | An AppRole role id and secret id exchanged for a token |
| `approle.secretid.create` | An AppRole secret id made |
| `approle.secretid.list` | An AppRole's secret ids listed |
| `approle.secretid.revoke` | An AppRole secret id revoked |
| `oidc.identity.create` | A CI/CD OpenID Connect identity (trusted issuer and claims) created |
| `oidc.identity.delete` | A CI/CD OpenID Connect identity deleted |
| `oidc.identity.enable` | A CI/CD OpenID Connect identity turned back on |
| `oidc.identity.disable` | A CI/CD OpenID Connect identity turned off |
| `oidc.identity.list` | CI/CD OpenID Connect identities listed |
| `oidc.exchange` | A CI/CD job's OpenID Connect token exchanged for a short-lived token |
| `mtls.identity.create` | A client certificate identity created |
| `mtls.identity.delete` | A client certificate identity deleted |
| `mtls.identity.enable` | A client certificate identity turned back on |
| `mtls.identity.disable` | A client certificate identity turned off |
| `mtls.identity.list` | Client certificate identities listed |
| `mtls.exchange` | A client certificate exchanged for a short-lived token |

## Groups (shared secrets)

| Action | When |
|---|---|
| `group.create` | A secret group created |
| `group.delete` | A secret group deleted |
| `group.secret.set` | A secret in a group written |
| `group.secret.get` | A secret in a group read |
| `group.secret.delete` | A secret in a group deleted |
| `group.secret.list` | A group's keys listed |
| `group.secret.history` | A group secret's earlier versions listed |
| `group.rotate_key` | A group's data key replaced |
| `group.mount` | A group mounted into a project's environment |
| `group.unmount` | A group unmounted |
| `group.mounts.list` | A project's group mounts listed |
| `group.mounted.secret.get` | A group secret read through a project's mount |

## Dynamic and static database credentials

| Action | When |
|---|---|
| `dynamicsecrets.role.create` | A dynamic credentials role created |
| `dynamicsecrets.role.delete` | A dynamic credentials role deleted |
| `dynamicsecrets.role.get` | A dynamic credentials role read |
| `dynamicsecrets.role.list` | Dynamic credentials roles listed |
| `dynamicsecrets.role.rotateroot` | A dynamic credentials role's admin password replaced |
| `dynamicsecrets.generate` | Short-lived credentials made |
| `dynamicsecrets.lease.list` | Leases of short-lived credentials listed |
| `dynamicsecrets.lease.renew` | A lease extended |
| `dynamicsecrets.lease.revoke` | A lease revoked (the credentials removed) |
| `dynamicsecrets.lease.autorevoke` | An expired lease revoked by the scheduler (actor `system`) |
| `staticroles.create` | A static role (an existing account whose password the vault rotates) created |
| `staticroles.delete` | A static role deleted |
| `staticroles.get` | A static role's settings read |
| `staticroles.list` | Static roles listed |
| `staticroles.getcredential` | A static role's current password read |
| `staticroles.rotate` | A static role's password rotated |

## PKI and transit encryption

| Action | When |
|---|---|
| `pki.ca.create` | A root certificate authority created |
| `pki.ca.get` | A root CA's certificate read |
| `pki.ca.renew` | A root CA renewed with the same key |
| `pki.ca.rotate` | A root CA replaced with a new key (the previous one kept for verification) |
| `pki.ca.delete` | A root CA deleted |
| `pki.ca.previous.list` | Previous root CAs listed |
| `pki.ca.previous.delete` | A previous root CA deleted |
| `pki.intermediate.create` | An intermediate CA created |
| `pki.intermediate.get` | An intermediate CA read |
| `pki.intermediate.list` | Intermediate CAs listed |
| `pki.intermediate.delete` | An intermediate CA deleted |
| `pki.allowed_domains.set` | The domains a CA issues for set or cleared |
| `pki.issue` | A certificate issued with a new key |
| `pki.sign` | A certificate signing request signed |
| `pki.revoke` | A certificate revoked |
| `pki.list` | Issued certificates listed |
| `pki.crl` | A revocation list fetched with a token |
| `pki.crl.public` | A revocation list fetched from the public endpoint |
| `pki.ocsp` | An OCSP status asked with a token |
| `pki.ocsp.public` | An OCSP status asked at the public endpoint |
| `transit.create` | A transit (encryption as a service) key created |
| `transit.delete` | A transit key deleted |
| `transit.list` | Transit keys listed |
| `transit.rotate` | A transit key given a new version |
| `transit.encrypt` | Data encrypted with a transit key |
| `transit.decrypt` | Data decrypted with a transit key |

## Sharing, pushing and webhooks

| Action | When |
|---|---|
| `sharelinks.create` | A one-time share link made |
| `sharelinks.consume` | A share link opened (and used up) |
| `sharelinks.delete` | A share link deleted before it was opened |
| `sharelinks.list` | Share links listed |
| `pushtarget.set` | Where an environment's secrets are pushed (VeiraForge, GitHub, ...) set |
| `pushtarget.get` | An environment's push target read |
| `pushtarget.delete` | An environment's push target removed |
| `leakcheck.key.create` | A global admin made a leak-check key |
| `leakcheck.key.delete` | A global admin revoked a leak-check key |
| `leakcheck.query` | A code-review tool asked which secrets match the HMACs it sent (actor `leakcheck:ID`); the outcome is `clean`, `leak_detected` (a current value, which also fires `secret.leaked`) or `old_value_leaked` |
| `mcp.call` | An AI assistant called an MCP tool with a metadata token (the object is the tool's name); recorded denied for any other token |
| `pushednames.list` | The names `veira push` put in a target were read (recorded when denied) |
| `pushednames.record` | Names `veira push` just put in a target were noted, for `push -prune` |
| `pushednames.forget` | Names `veira push -prune` deleted in a target were dropped from its list |
| `webhook.create` | A webhook added |
| `webhook.delete` | A webhook removed |
| `webhook.list` | Webhooks listed |
| `webhook.test` | A test event sent to a webhook |

## Server, licence and directory settings

| Action | When |
|---|---|
| `system.init` | The vault set up for the first time |
| `system.unseal` | The vault unsealed |
| `system.unseal.recovery` | The vault unsealed with the recovery key or recovery shares |
| `system.rotatemasterkey` | The master key replaced |
| `audit.export` | The audit log exported |
| `audit.view` | Someone who isn't a global admin asked for the newest audit entries (`GET /v1/audit/recent`); recorded only when denied |
| `audit.verify` | The audit log's hash chain checked |
| `audit.stream.start` | Someone started following the audit log live (`veira audit stream`) |
| `audit.stream.end` | Someone stopped following the audit log live |
| `license.set` | A licence key set |
| `feature.enable` | A feature turned on |
| `feature.disable` | A feature turned off |
| `feature.list` | Features listed |
| `feature.denied` | Something refused because a feature is off or not in the licence |
| `siem.configure` | Forwarding of the audit log to a SIEM set up or changed |
| `sso.configure` | SSO (OpenID Connect) sign-in set up or changed |
| `sso.mapping.set` | Which SSO groups get which roles set |
| `ldap.configure` | LDAP sign-in set up or changed |
| `ldap.mapping.set` | Which LDAP groups get which roles set |
| `kerberos.configure` | Kerberos sign-in set up or changed |
| `veirahub.connect` | The vault connected to VeiraHub |
| `veirahub.disconnect` | The connection to VeiraHub removed |
| `veirahub.signing_key_replaced` | VeiraHub replaced its configuration signing key and the vault pinned the new one, signed by the old (the object is the new key's fingerprint, first 16 hex) |
| `veirahub.admin_key` | Whether VeiraHub may use an admin key here turned on or off |
| `veirahub.person` | An account created or updated from VeiraHub's directory |
| `veirahub.person.disable` | An account disabled because VeiraHub no longer lists the person |
