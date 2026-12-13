> Final technical acceptance13.12: AC0201x30 PASS in Plugins49144115903/job151176910041, aggregate conservative p95=524ms/max778ms;90 answers+90 exact replays/30 stable SSE, no recorded retries/privacy/browser/stream errors. Full actual functional/security/probe also PASS; SIGKILL6289ms. Runtime image a5d667b remains pinned: no production-source changes since that binary.300-user result is supplementary and exceeds1s; no further optimization. No production enable/deploy. Older pending notes below are historical.

# Quiz: isolated deployment candidate

Branch `feature/42/quiz-deployment` adds a **disabled** GitSail app. No production deployment is performed. Enable only after the following provisioning and platform checks; the example overlays are not automatically installed in independently reconciled Manager/Meet apps.

1. Publish the verified Quiz image through the Plugins branch workflow, then pin its full source SHA in `apps/calls/quiz/vars/base.yaml`. Keep one replica. Determine the actual existing GitSail shared network and set `QUIZ_SHARED_NETWORK`; check that the two /29 subnets do not overlap host networks.
2. Provision PostgreSQL TLS with a CA-validated certificate whose SAN contains `postgres`. Run `quiz/provisioning/create-database.sql` using an administrator connection and environment variables `QUIZ_APP_DB_PASSWORD` and `QUIZ_MIGRATION_DB_PASSWORD` (never command-line password arguments or SQL tracing). Runtime `quiz_app` has DML only; Flyway uses `quiz_migrator`. Re-running does not rotate existing passwords. Coordinate explicit DB/file password rotation separately.
3. Populate `/srv/dwspurpleteam/quiz/prod/secrets` outside Git. Required files: `spring.datasource.password`, `spring.flyway.password`, `postgres-ca.pem`, `meet-service-key` (32 random bytes, base64url without padding), `encryption-primary` (32 random bytes, base64), and `truststore.p12` containing the private host/StreamAPI CA plus required public roots. Store backup keys separately from PostgreSQL; retain old key IDs during rotation. Files must be readable by Quiz UID10001, with restrictive host permissions. Truststore password `changeit` protects public CA material, not credentials.
4. Provision `/srv/dwspurpleteam/quiz/prod/tls/{control,meet-service}.{crt,key}` with SANs `quiz-control.vareonix.cc` and `quiz-meet-service.vareonix.cc`. Nginx runs UID101; keys must be readable only by that UID (0400), certificates may be 0444. Configure Manager's JVM truststore to trust the control CA. Both URLs are HTTPS FQDNs compatible with Registry schema1.1; resolve them only on the private Docker networks. No public DNS, port publication, or public reverse proxy route to control is required.
5. Persist the equivalent of `manager-network.override.yaml` in Manager's GitSail configuration: retain its shared network and attach **only Manager** at172.30.42.2 to `calls-quiz-control`. Quiz TLS listens only172.30.42.3:443 and permits that actual TCP peer. `/control` upstream is Quiz loopback8082. Arbitrary callers on the shared network cannot reach that listener. Forwarded headers never grant access.
6. Persist `meet-network.override.yaml` in Meet: retain its shared network, attach172.30.43.4 to `calls-quiz-host`, mount the **same separate scoped** service key and permit only TCP peer172.30.43.2. Install the generic v2 Meet branch image pinned in Plugins integration-pins.json; the old Quiz-specific host is incompatible. Render and mount the integration config described below. This source ACL prevents bypass via Meet's shared-network port6080, even with a valid scoped key. The TLS sidecar permits only Quiz172.30.43.3. Never reuse Meet's admin key. Check any separately published Meet ports/firewall configuration too.
7. Enable the Quiz GitSail app, then `nginx.app.quiz.enabled`. Public prefix `/apps/plugin-quiz/` routes only to HTTP8081, with no SSE buffering/cache; `/control` is denied by the public servlet. The case-insensitive public Meet service-path deny also applies when Quiz UI is disabled. Browser launch endpoints keep existing room-member authentication. Default proxy URI normalization and Spring's deny-by-default routing must remain enabled.
8. Register `plugins/plugin-quiz/manifests/plugin-quiz-0.1.0-manifest-1.1.json` in the existing Registry; allow exactly its seven StreamAPI events. Verify the actual StreamAPI target's TLS CA and hostname; no plaintext or hostname-verification fallback. Install the pinned Meet frontend/backend and secure frontend SDK before stage browser acceptance.

Stage must use separate certificates, secrets, database, network names and non-overlapping subnets; `vars/stage.yaml` deliberately stays disabled until these are supplied. Do not copy production credentials. Rollback: disable public Quiz routing, stop Quiz and private proxies, retain PostgreSQL and encryption keys. Restore/recovery and rotation procedures are in Plugins `plugin-quiz/docs/operations.md`.

## Available verification

Current review candidate (13.12.2026), still DISABLED:

- Meet3f918195cabedca9ed178c34b5d305edadae1784, digestsha256:e327632f8f7bb64a090ac0a0f435332b5e0c80c0e2c3b1e12b4178be6cbf21f2.
- Quiza5d667bf16c1f4228a5131a73f5739840063bbe9, digestsha256:e8d9991a7065c5f892b73b50c7dc1873c24d45981839901de3bfe6625f0bd69d.
- Both consume the identical published SDK build27.1, SHA256150affbd831c73328ac09fbecf295d0e26e2b47c283025e6318881d3551e3db9.
  Quiz application.jar is byte-identical to the final functional candidate2624c40:
  SHA256ea640fd61c7cd901b21d69120b5f9eb3a3053298579d52194f6723d216133282.

Actual isolated Meet/Manager/Registry/Redis/Mongo/LiveKit/StreamAPI/Quiz/PostgreSQL checks passed:
production moderator/participant UI, all9 timer/reveal combinations, local Continue without global
mutation, replacement/receipt replay, privacy, navigation/sibling spoof, current role downgrade,
revocation and deactivation. Minimal second client passed same-origin different-prefix SDK refresh,
foreign grant/activation rejection and service scopes. Actual SIGKILL receipt recovery8900ms.
Actual platform PG backup/restore passed28007ms with10 exact table fingerprints, encrypted activation
credentials, answers/receipts/library, real SDK reconnect and a new timed run; storage/recovery code
and V1-V5 are unchanged. Original test DB and other components' data were retained.

Unchanged published Attendance1.0.2 with original SDK17.1 passed actual Manager activation, StreamAPI
join/leave, legacy launch/identity, CSV bytes and deactivation. CSV used a DOM button click; no claim
of coordinate-click coverage. No Attendance source/dependency change.

AC020 latency remains OPEN until the native Linux ONE-call30 job completes. User decision13.12 makes10x30 supplementary capacity characterization only; no further production optimization for300 participants. Supplementary native workflow49100754992 verified900 answers/900 exact replays and300 sustained SSE but exceeded1s; its numeric artifact16671355576 records the known capacity limit. Local old offset-calibrated latency claims
were invalidated by clock slew/backwards timestamps. No authorization cache, relaxed retry budget
or security fallback was introduced. Current single-call candidate runs in Plugins workflow49144115903;
inspect actual job/logs and plugin-quiz/docs/implementation-progress.md before enabling. Unit CI,
a skipped platform job or fixture smoke does not close this gate. Branch publication never dispatches
production deployment; app/public route remain disabled.

Supplementary packaged network smoke: from Plugins run Gradle `networkFixtureJar bootJar`, build the
image, then `python plugin-quiz/scripts/network-smoke.py --deployer ../deployer --image <image>`.
It checks actual TLS configs/source ACL/public deny/PG verify-full/Java SDK, SIGKILL and dump/restore;
Meet/Registry/StreamAPI peers are fixtures. `--manager-app` additionally uses the real pinned Manager.
It supplements the actual platform evidence above. Inspect real host firewall/no-direct-port exposure,
network names and independently reconciled Manager/Meet overlays before any non-isolated installation.

When replacing/restarting Quiz, recreate/restart its control TLS sidecar AFTER the primary so the
container network namespace is current; retain the complete nginx.conf and /run/tls mounts. Reload
proxies after upstream replacement and check real Manager control, not only public UI health.

## Generic secure launch v2 configuration

Secure v1 has no consumers. Install Meet/Quiz together with the same published frontend SDK artifact (build.27.1, source c05d5f44); keep the Quiz app/public route disabled until stage acceptance. Never enable production automatically.

Render `quiz/configs/meet-plugin-integration.json.tmpl` to `/srv/dwspurpleteam/quiz/prod/config/meet-plugin-integration.json` before applying the existing Meet network overlay. Mount it read-only via MEET_PLUGIN_INTEGRATION_CONFIG_FILE. The separate Quiz service key is mounted at `/run/plugin-secrets/quiz-service-key`; its file contents stay out of Git. Manager/Registry still supply selected version and frontend URL; config contains only the approved API destination, service identity/source/scopes. No copied version catalogue.

Private proxy forwards Authorization to `/meet/internal-api/v1/plugin-services/activations/{id}/...`; the public ingress denies the whole service namespace (and retired Quiz namespace during replacement). Roster requires ACTIVE ownership, lifecycle permits own STOPPED activations. Retain the lifecycle credential until all owned calls have an authoritative end confirmation.

The host fetches the registered frontend entry with redirects rejected, then renders a sandboxed srcdoc with a document proof. Static frontend fetch must permit the trusted Meet origin (same-origin in this deployment); opaque iframe assets still require existing Origin:null CORS. Entry HTML and its scripts are trusted registered code; arbitrary redirects/documents receive no grants. Preserve sandbox isolation, no credentials in URLs, and no redirect credential forwarding. Validate navigation/reload and two plugins on the same origin before claiming the security gate passed.

Latest generic v2 network smoke PASS (packaged Quiz4eaa498, actual unchanged Manager612e028, published SDK build.27.1): private TLS/ACL/public deny, SIGKILL recovery20.937s, PostgreSQL dump/restore19.109s, exact answer/receipt replay. Meet/Registry/StreamAPI peers remain fixtures in this smoke. Published Quiz image digest: sha256:bed6dd6be609a30fa81a774f1ae5d0519475592a66bf992c8a543b1954b67837. Full-chain functional/security evidence is above; AC020 is still pending.
