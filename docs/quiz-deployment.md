# Как развернуть Quiz

[Quiz](../apps/calls/quiz/vars/base.yaml) и [публичный маршрут](../apps/calls/nginx/vars/base.yaml) по умолчанию выключены. GitSail пропускает Quiz на stage, поскольку у приложения нет `vars/stage.yaml`. Настройки PostgreSQL, Meet и Manager внесите через PR в `vars` соответствующих приложений. Проверьте изменения командами `gitsail validate` и `gitsail plan`

## База данных

Подготовьте сертификат с именем `postgres` и закройте доступ к ключу для всех, кроме владельца процесса PostgreSQL (права `0600`). В [PostgreSQL](../apps/storage/postgresql/vars/base.yaml) подключите каталог с сертификатом и ключом в `/run/quiz-pg-tls:ro`. Добавьте параметры запуска `-c ssl=on -c ssl_cert_file=/run/quiz-pg-tls/server.crt -c ssl_key_file=/run/quiz-pg-tls/server.key`. Проверьте подключения остальных приложений после перезапуска

Создайте базу `plugin_quiz` с владельцем `quiz_migrator`. Запретите доступ к базе и схеме `public` для роли `PUBLIC`. Роли `quiz_app` нужны `CONNECT` на базу, `USAGE` на схему и `SELECT, INSERT, UPDATE, DELETE` на таблицы. Задайте те же права для будущих таблиц через `ALTER DEFAULT PRIVILEGES FOR ROLE quiz_migrator`

## Файлы на сервере

В каталоге `/srv/dwspurpleteam/quiz/prod/secrets` подготовьте файлы для Quiz (UID 10001)

| Файл | Содержимое |
| --- | --- |
| `spring.datasource.password` | Пароль роли `quiz_app` |
| `spring.flyway.password` | Пароль роли `quiz_migrator` |
| `postgres-ca.pem` | Корневой сертификат для проверки PostgreSQL в режиме `verify-full` |
| `meet-service-key` | Отдельный ключ для Meet, 32 случайных байта в base64url без заполнения |
| `encryption-primary` | Ключ шифрования, 32 случайных байта в base64 |
| `truststore.p12` | Доверенные сертификаты для Meet, StreamAPI и канала управления. Хранилище содержит только публичные сертификаты, пароль в настройках JVM равен `changeit` |

Сохраните резервную копию ключей шифрования отдельно от базы. Старые ключи нужны, пока хранятся соответствующие резервные копии

Общий ingress обслуживает публичную страницу. Для команд Manager нужен отдельный HTTPS адрес, поскольку Quiz принимает команды по HTTP только на `127.0.0.1:8082`. Второй прокси обслуживает закрытый API Meet, к которому Quiz обращается по HTTPS

В `/srv/dwspurpleteam/quiz/prod/tls` положите пары `control.crt` и `control.key` для `quiz-control.vareonix.cc`, `meet-service.crt` и `meet-service.key` для `quiz-meet-service.vareonix.cc`. Укажите имена в SAN. Ключи читает nginx (UID 101, права `0400`). Оба имени доступны внутри Docker

## Подключение к платформе

Включите `compose.x-gitsail.enabled` у Quiz. Дождитесь создания сетей. При подключении сервисов сохраните `default: {}` и добавьте вторую сеть с `external: true`. Адреса назначает Docker

* Подключите [Manager](../apps/calls/pluginmanager/vars/base.yaml) к `calls-quiz-control`. Только Manager и Quiz должны быть в этой сети. Внутренний nginx слушает адрес Quiz в этой сети и передает команды на локальный порт 8082
* Подключите [Meet](../apps/calls/meet/vars/base.yaml) к `calls-quiz-host` с именем `meet`. Эта сеть предназначена только для Quiz, его прокси и Meet

Не подключайте внешние плагины к этим сетям. Не переносите настройки prod в stage

Подключите `truststore.p12` к Manager только для чтения. В `app.env.JAVA_TOOL_OPTIONS` добавьте `-Djavax.net.ssl.trustStore=/run/quiz-trust/truststore.p12 -Djavax.net.ssl.trustStorePassword=changeit`, указав путь к файлу внутри контейнера

В Meet задайте `MEET_PLUGIN_MANAGER_URL=http://pluginmanager:8080`, `MEET_PLUGIN_ACTIVATION_MOCK=false` и `MEET_PLUGIN_INTEGRATION_CONFIG_FILE=/run/plugin-config/integration.json`. Подключите `meet-service-key` только для чтения по пути из примера. Добавьте запись Quiz в существующий массив `plugins` или создайте `configs/integration.json` и подключите его по пути из переменной

```json
{
  "schemaVersion": 1,
  "plugins": [{
    "pluginId": "quiz",
    "serviceKeyFile": "/run/plugin-secrets/quiz-service-key",
    "allowedSources": ["docker:quiz-meet-tls"],
    "scopes": ["grant.verify", "call.roster.read", "call.lifecycle.read"]
  }]
}
```

Проверьте поддержку frontend SDK 0.2.0 и MessageChannel v2 в Quiz, [Meet](https://github.com/dwspurpleteam/openvidu-meet/commit/2f67481614b807551508cb596e8146332f9115ea) и Attendance, а также доставку команд из [Manager](https://github.com/dwspurpleteam/plugin-manager-service/commit/612e028c43dcb23dad85f1f470306d19565dd0b9). Зарегистрируйте [манифест Quiz](https://github.com/dwspurpleteam/plugins/blob/c194bdd7a835ed8df59d5bee335e3a01afaa1230/plugin-quiz/manifests/plugin-quiz-1.0.0-manifest-1.1.json) и разрешите семь указанных в нем событий StreamAPI. Включите `app.quiz.enabled` в [настройках nginx](../apps/calls/nginx/vars/base.yaml)

## Проверка и откат

Проверьте `/apps/plugin-quiz/actuator/health`, запуск и остановку викторины через Manager, получение результатов в звонке без задержки. Публичный запрос к `/meet/internal-api/v1/plugin-services/` должен вернуть 404. Проверьте также запуск плагина посещаемости

При обновлении остановите прежнюю реплику Quiz и пересоздайте вместе с новой репликой прокси управления, который использует ее сетевое пространство. Для отката сначала выключите публичный маршрут, затем верните совместимые версии приложений и настройки Meet. Перед удалением сетей отключите от них Manager и Meet. Сохраните базу и ключи

[Проверки на стенде](https://github.com/dwspurpleteam/plugins/blob/c194bdd7a835ed8df59d5bee335e3a01afaa1230/plugin-quiz/docs/testing.md) · [Резервные копии и восстановление](https://github.com/dwspurpleteam/plugins/blob/c194bdd7a835ed8df59d5bee335e3a01afaa1230/plugin-quiz/docs/operations.md)
