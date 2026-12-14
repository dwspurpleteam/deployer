# Развёртывание Quiz

Deployer содержит GitSail app и конфигурацию безопасного запуска Quiz в существующей платформе. Приложение и public route **выключены по умолчанию**; stage также выключен до подготовки отдельных секретов/сертификатов. Production deployment не выполнялся. Этот документ описывает действующую конфигурацию, а не разрешение включить production.

Функции/архитектура Quiz: [plugins](https://github.com/dwspurpleteam/plugins/blob/feature/42/plugin-quiz-backend/plugin-quiz/README.md); generic service authentication и secure context: [Meet](https://github.com/dwspurpleteam/openvidu-meet/blob/feature/42/quiz-host-backend/docs/plugin-integration.md). Здесь описывается только инфраструктурная ответственность.

## Состав и закреплённые артефакты

Конфигурация находится в [apps/calls/quiz](../apps/calls/quiz): одна реплика Quiz, control TLS sidecar и private Meet TLS proxy; PostgreSQL использует отдельную DB/roles. Existing shared network сохраняется, private `/29` сети добавляются overlays для отдельно reconciled Manager и Meet. Автоматически установить эти overlays в другие GitSail apps конфигурация Quiz не может.

| Артефакт | Закрепление |
|---|---|
| Quiz | `ghcr.io/dwspurpleteam/quiz:33393df9ff681fae8430ec4a8356b399cfe343c3`, digest `sha256:49257656d84eda0f2fe806c22281a11cba5934b73efe6b53f3de84e2d62cd669` |
| Meet | source `3f918195cabedca9ed178c34b5d305edadae1784`, digest `sha256:e327632f8f7bb64a090ac0a0f435332b5e0c80c0e2c3b1e12b4178be6cbf21f2` |
| Общий frontend SDK | build `27.1`, source `c05d5f44d7a03be8b3e7bfe707dcab94a580537e`, tarball SHA-256 `150affbd831c73328ac09fbecf295d0e26e2b47c283025e6318881d3551e3db9` |

Проверенный опубликованный `application.jar`: SHA-256 `8d960ac2072af38bd641b08969af253dc017590182a3fe732c7927ca0ffb34f3`. Весь persistence layer использует Spring Data JPA/Hibernate, JPQL и DTO projections; PostgreSQL native queries находятся в repositories. Единственный прямой JDBC — singleton fence на выделенном соединении. Flyway V1–V5 не изменены, Hibernate работает с schema validation, OSIV отключён. Source/package/image refs зависимостей: [integration-pins.json](https://github.com/dwspurpleteam/plugins/blob/feature/42/plugin-quiz-backend/plugin-quiz/contracts/v1/integration-pins.json). Для secure v2 установить совместимые Meet и Quiz с одним SDK artifact; secure v1 не имеет потребителей, dual support не требуется. Legacy Attendance сохраняет свою версию SDK.

## Provisioning

1. Проверить существующую shared Docker network и задать `QUIZ_SHARED_NETWORK`. Проверить отсутствие overlap `172.30.42.0/29` и `172.30.43.0/29` с host/другими сетями. Stage использует собственные имена, непересекающиеся subnets, DB, секреты и сертификаты; production credentials туда не копируются.
2. Подготовить PostgreSQL TLS: доверенный CA, SAN `postgres`, URL с `sslmode=verify-full`. Выполнить [create-database.sql](../apps/calls/quiz/provisioning/create-database.sql) через administrator connection с `QUIZ_APP_DB_PASSWORD` и `QUIZ_MIGRATION_DB_PASSWORD` в защищённом окружении, без CLI passwords/SQL tracing. `quiz_app` имеет DML, `quiz_migrator` — права миграций собственной schema. Повтор provisioning не ротирует существующие пароли.
3. Подготовить `/srv/dwspurpleteam/quiz/prod/secrets`: `spring.datasource.password`, `spring.flyway.password`, `postgres-ca.pem`, `meet-service-key` (32 random bytes base64url без padding), `encryption-primary` (32 bytes base64), `truststore.p12` с нужными public roots и private Meet/StreamAPI CA. Доступ только нужному UID, Quiz — UID 10001. Encryption keys резервировать отдельно от DB, старые keyIds сохранять до истечения backups. Пароль truststore `changeit` защищает публичный CA material, а не service secrets.
4. Подготовить `/srv/dwspurpleteam/quiz/prod/tls/{control,meet-service}.{crt,key}` с SAN `quiz-control.vareonix.cc` и `quiz-meet-service.vareonix.cc`. NGINX UID 101 читает ключи с mode 0400; сертификаты могут быть 0444. Manager JVM truststore должен доверять control CA. FQDN резолвятся только в private Docker networks; public DNS/ports для control не нужны.
5. Сохранить эквивалент [manager-network.override.yaml](../apps/calls/quiz/manager-network.override.yaml) в конфигурации Manager: сохранить shared network, добавить **только Manager** `172.30.42.2` в control network. Quiz TLS слушает `172.30.42.3:443` и разрешает этот TCP peer; upstream control — loopback `8082`. Forwarded headers не дают прав.
6. Сохранить [meet-network.override.yaml](../apps/calls/quiz/meet-network.override.yaml) в Meet: shared network плюс `172.30.43.4`, отдельный service key, generic integration config. Private Meet proxy `172.30.43.2` принимает только Quiz `172.30.43.3`; Meet разрешает service requests только от proxy TCP source. Это закрывает обход через shared-network порт Meet 6080 даже при наличии credential. Отдельно проверить published ports/host firewall.

Quiz работает read-only, с tmpfs, no-new-privileges и сброшенными capabilities; memory limit 1 GiB, `MaxRAMPercentage=70`, `ExitOnOutOfMemoryError`. Одна реплика, stop/start. Runtime URL/secret paths и остальные значения находятся в [vars/base.yaml](../apps/calls/quiz/vars/base.yaml), configtree используется для DB passwords. Настройки не являются обещанием производительности на любом hardware.

## Generic integration и routing

Отрендерить [meet-plugin-integration.json.tmpl](../apps/calls/quiz/configs/meet-plugin-integration.json.tmpl) в `/srv/dwspurpleteam/quiz/prod/config/meet-plugin-integration.json`, смонтировать read-only через `MEET_PLUGIN_INTEGRATION_CONFIG_FILE`. Service key в Meet — `/run/plugin-secrets/quiz-service-key`, содержимое совпадает с отдельным Quiz credential, а не с admin key.

Запись Quiz содержит только `pluginId`, `launchEnabled`, доверенный `apiBaseUrl`, `serviceKeyFile`, точные `allowedSources` и scopes `grant.verify`, `call.roster.read`, `call.lifecycle.read`. Это не копия manifest/Registry catalog. API base — canonical HTTPS на origin зарегистрированного frontend; version/registry/frontend URL определяются существующими Manager/Registry. При остановке новых запусков lifecycle credential сохраняется до подтверждённого конца собственных звонков.

Private proxy передаёт `Authorization` на `/meet/internal-api/v1/plugin-services/activations/{id}/...`. Public NGINX запрещает весь service namespace, а также retired specialized namespace; deny действует и при выключенном Quiz UI. Roster требует собственную ACTIVE activation, lifecycle допускает собственную STOPPED после route cleanup. Caller не выбирает произвольный callId.

Public `/apps/plugin-quiz/` направляется только на порт 8081, `/control` закрыт public servlet. Сохранить default URI normalization, case-insensitive service deny, запрет buffering/cache SSE и достаточный stream timeout. Не публиковать private control/host listeners и не открывать прямые shared ingress обходы. Primary room-member token не передаётся в iframe.

Meet загружает точный зарегистрированный frontend HTML без redirects и устанавливает document proof в sandboxed srcdoc. Registered HTML/scripts доверены поставке. Same-origin entry не требует cross-origin CORS; при другой topology entry разрешает trusted Meet origin, opaque assets/API — `Origin:null` без cookies. Это не заменяет grant verification. Не ослаблять CA/hostname validation, sandbox или source ACL ради загрузки UI.

Перед включением на отдельной разрешённой среде зарегистрировать [manifest 1.1](https://github.com/dwspurpleteam/plugins/blob/feature/42/plugin-quiz-backend/plugin-quiz/manifests/plugin-quiz-0.1.0-manifest-1.1.json) и разрешить ровно объявленные семь StreamAPI event types. Проверить actual StreamAPI target, CA/hostname, совместимые Meet frontend/backend и SDK. Затем отдельно включаются app и `nginx.app.quiz.enabled`; конфигурация не включает их автоматически.

## Обновление и восстановление

При замене Quiz сначала остановить старую реплику; после старта новой пересоздать control sidecar с актуальным network namespace, сохранить mounts полного nginx.conf и `/run/tls`. Reload upstream proxies и проверить Manager activate/deactivate, а не только public health. При откате выключить public route, остановить Quiz/private proxies, сохранить PostgreSQL и encryption keys. Backup/restore, key rotation, readiness/fence, retention и метрики: [operations.md](https://github.com/dwspurpleteam/plugins/blob/feature/42/plugin-quiz-backend/plugin-quiz/docs/operations.md).

Нельзя очищать общие Redis/Mongo collections, counters существующих звонков, Attendance или другие пользовательские данные. Restore Quiz в другую DB требует остановить старый ingress: fences разных DB не предотвращают split-brain. Templates не удаляются run retention.

## Проверки и фактические результаты

Изменённая инфраструктура проверяется существующими harness scripts в Plugins. `scripts/network-smoke.py --deployer <checkout> --image <image> --manager-app` использует реальные packaged Quiz, PostgreSQL, TLS/source ACL/public deny и Manager; Meet/Registry/StreamAPI peers в этом smoke — fixtures. Подготовка `networkFixtureJar bootJar` и image описана в scripts/Gradle.

Полный `scripts/platform-smoke.py` использует реальные Meet, Manager, Registry, Redis, MongoDB, LiveKit, StreamAPI, Quiz, PostgreSQL и TLS proxies. Он проверяет фактические конфигурации listeners, private/public deny, direct/shared ingress isolation, SDK/context, role revocation, lifecycle и второго pluginId на том же origin. Команды, prerequisites, source pins и разграничение fixtures: [testing.md](https://github.com/dwspurpleteam/plugins/blob/feature/42/plugin-quiz-backend/plugin-quiz/docs/testing.md).

Полный [run 49325970528](https://github.com/dwspurpleteam/plugins/actions/runs/49325970528) на source `33393df` подтвердил functional/security/extensibility, SIGKILL recovery и AC-020 1×30: p95 верхней границы aggregate latency 430,2 мс, max 606,5 мс (JDBC baseline: 456,7 / 686,2 мс). PG dump/restore с 10 fingerprints и Attendance regression относятся к прежнему JDBC runtime; для этого image они отдельно не повторялись. Дополнительный 10×30 для этого image не запускался; [методика и результаты](https://github.com/dwspurpleteam/plugins/blob/feature/42/plugin-quiz-backend/plugin-quiz/docs/load-testing.md). Feature pin обновлён, `enabled: false` сохранён; production deployment не выполнялся.

Отдельного автоматического branch CI gate deployer для этой конфигурации нет: workflows публикации/установки запускаются существующими dispatch/manual механизмами. Проверка шаблонов на полном стенде не доказывает GitSail rollout на production host, его firewall или реальное provisioning чужой среды. Line/branch coverage к deployment configuration не измерялся; production и полная приёмка всех остальных компонентов не выполнялись.
