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

From Plugins: Gradle `networkFixtureJar bootJar`, Docker build, then `python plugin-quiz/scripts/network-smoke.py --deployer ../deployer --image <local-image>`. It creates isolated networks and temporary CA/secrets, publishes no host ports, and removes only its own containers/networks. Uses actual deployment TLS configs/public routing block/provisioning SQL, packaged non-root JVM, PostgreSQL verify-full and real Java SDK1.1.0 against test peers. Exercises caller ACL, public deny, SIGKILL recovery, answer/receipt replay and pg_dump/restore. Its Manager image runs **curl only**; Meet/StreamAPI peers are fixtures. This does not prove command delivery by the actual Manager application, real Meet/LiveKit authorization, public host firewall isolation, or a full platform browser flow.

Remaining acceptance gate: full verification-chain10x30 aggregate latency. Actual Registry/Meet/LiveKit/StreamAPI,
two-user production UI, all9 timer/reveal combinations, role changes/revocation, synthetic second client,
private service ownership/scopes and process recovery have passed on the isolated platform. PostgreSQL
backup/restore passed the separate packaged network smoke; its host peers are fixtures. Record exact
deployed images and ingress/firewall inspection before enabling outside the isolated stage.

Update12.12.2026: real isolated Meet/Manager/Registry/LiveKit/StreamAPI/Quiz browser activation, answers,
results, role changes/revocation, sibling navigation and deactivation passed. This supersedes those pending
items above; full10x30 latency acceptance remains OPEN. Unchanged Attendance1.0.2 with original SDK17.1
passed activation, real StreamAPI join/leave, legacy identity, CSV and deactivation (DOM click used for CSV).
Published candidate pins: Meet3f918195 digestsha256:e327632f8f7bb64a090ac0a0f435332b5e0c80c0e2c3b1e12b4178be6cbf21f2;
Quiz2221eae digestsha256:e29d3ce65f2a4ec6a5b7afaf6878c7bfb8b65e2061f5d4e0f1e01158e23ef880.
Both consume the same SDK build27.1. Branch image workflows do not dispatch deployment; app remains disabled.
When replacing/restarting the isolated Quiz primary container, recreate/restart its control TLS sidecar AFTER
the primary so its container network namespace is current; use the complete nginx.conf and /run/tls mounts
from the overlay. Reload proxies after replacing upstream containers. A healthy public UI alone does not
prove private control readiness: check actual Manager activation and TLS/control response as well.

Isolated Manager application exercise subsequently PASS with image612e028c43dcb23dad85f1f470306d19565dd0b9 (digestsha256:6a93acae15375753e17ddc639ffd180161d486a8823dae2186e4ab878025b655): actual Registry HTTP resolution, HTTPS control activate, SDK-ready ACTIVE, SIGKILL restart9.094s, pg_dump/restore12.563s, exact answer/receipt replay, private HTTPS deactivate to STOPPED. Uses test peers for Registry/Meet/StreamAPI, so their full integration remains open. The old baseline Manager73f132f has no deactivate API; the Quiz overlay pins the agreed612e028 implementation and adds its CA truststore. Quiz receiver must include the optional-null initialContext fix (new branch image after af0c50d).

## Generic secure launch v2 configuration

Secure v1 has no consumers. Install Meet/Quiz together with the same published frontend SDK artifact (build.27.1, source c05d5f44); keep the Quiz app/public route disabled until stage acceptance. Never enable production automatically.

Render `quiz/configs/meet-plugin-integration.json.tmpl` to `/srv/dwspurpleteam/quiz/prod/config/meet-plugin-integration.json` before applying the existing Meet network overlay. Mount it read-only via MEET_PLUGIN_INTEGRATION_CONFIG_FILE. The separate Quiz service key is mounted at `/run/plugin-secrets/quiz-service-key`; its file contents stay out of Git. Manager/Registry still supply selected version and frontend URL; config contains only the approved API destination, service identity/source/scopes. No copied version catalogue.

Private proxy forwards Authorization to `/meet/internal-api/v1/plugin-services/activations/{id}/...`; the public ingress denies the whole service namespace (and retired Quiz namespace during replacement). Roster requires ACTIVE ownership, lifecycle permits own STOPPED activations. Retain the lifecycle credential until all owned calls have an authoritative end confirmation.

The host fetches the registered frontend entry with redirects rejected, then renders a sandboxed srcdoc with a document proof. Static frontend fetch must permit the trusted Meet origin (same-origin in this deployment); opaque iframe assets still require existing Origin:null CORS. Entry HTML and its scripts are trusted registered code; arbitrary redirects/documents receive no grants. Preserve sandbox isolation, no credentials in URLs, and no redirect credential forwarding. Validate navigation/reload and two plugins on the same origin before claiming the security gate passed.

Latest generic v2 network smoke PASS (packaged Quiz4eaa498, actual unchanged Manager612e028, published SDK build.27.1): private TLS/ACL/public deny, SIGKILL recovery20.937s, PostgreSQL dump/restore19.109s, exact answer/receipt replay. Meet/Registry/StreamAPI peers remain fixtures in this smoke. Published Quiz image digest: sha256:bed6dd6be609a30fa81a774f1ae5d0519475592a66bf992c8a543b1954b67837. Full-chain stage gates remain open.
