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
| `truststore.p12` | Доверенные сертификаты для Meet и StreamAPI. Хранилище содержит только публичные сертификаты, пароль в настройках JVM равен `changeit` |

Сохраните резервную копию ключей шифрования отдельно от базы. Старые ключи нужны, пока хранятся соответствующие резервные копии

Сертификат для `calls.vareonix.cc` уже есть у общего ingress. Для закрытого API Meet положите `meet-service.crt` и `meet-service.key` в `/srv/dwspurpleteam/quiz/prod/tls`. Укажите `quiz-meet-service.vareonix.cc` в SAN. Ключ читает nginx (UID 101, права `0400`)

## Подключение к платформе

Включите `compose.x-gitsail.enabled` у Quiz. Дождитесь создания сетей. При подключении сервисов сохраните `default: {}` и добавьте вторую сеть с `external: true`. Адреса назначает Docker

| Сервис | Внешняя сеть | aliases в этой сети |
| --- | --- | --- |
| [Manager](../apps/calls/pluginmanager/vars/base.yaml) | `calls-quiz-control` | `[quizmanager]` |
| [Ingress](../apps/ingress/nginx/vars/base.yaml) | `calls-quiz-control` | `[quizgateway, calls.vareonix.cc]` |
| [Meet](../apps/calls/meet/vars/base.yaml) | `calls-quiz-host` | `[meet]` |

Включите `app.quiz_control` в ingress. Manager отправляет команды на `https://calls.vareonix.cc/apps/plugin-quiz/control`. В сети управления этот адрес ведет прямо на ingress. Он заменяет заголовки клиента и передает Quiz адрес отправителя. Quiz проверяет адрес ingress и адрес Manager. Обычный внешний POST должен вернуть 403

Не подключайте другие плагины к этим сетям. В stage эти настройки не нужны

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

Проверьте поддержку frontend SDK 0.2.0 и MessageChannel v2 в Quiz, [Meet](https://github.com/dwspurpleteam/openvidu-meet/commit/2f67481614b807551508cb596e8146332f9115ea) и Attendance, а также доставку команд из [Manager](https://github.com/dwspurpleteam/plugin-manager-service/commit/612e028c43dcb23dad85f1f470306d19565dd0b9). Зарегистрируйте [манифест Quiz](https://github.com/dwspurpleteam/plugins/blob/43aa2017fbacd36e12d64c1bd473e1de1f50f601/plugin-quiz/manifests/plugin-quiz-1.0.0-manifest-1.1.json) и разрешите семь указанных в нем событий StreamAPI. Включите `app.quiz.enabled` в [настройках nginx](../apps/calls/nginx/vars/base.yaml)

## Проверка и откат

Проверьте `/apps/plugin-quiz/actuator/health`, запуск и остановку викторины через Manager, получение результатов в звонке без задержки. Публичный запрос к `/meet/internal-api/v1/plugin-services/` должен вернуть 404. Проверьте также запуск плагина посещаемости

Для отката сначала выключите оба маршрута, затем верните совместимые версии приложений и настройки Meet. Перед удалением сетей отключите от них ingress, Manager и Meet. Сохраните базу и ключи

[Проверки на стенде](https://github.com/dwspurpleteam/plugins/blob/43aa2017fbacd36e12d64c1bd473e1de1f50f601/plugin-quiz/docs/testing.md) · [Резервные копии и восстановление](https://github.com/dwspurpleteam/plugins/blob/43aa2017fbacd36e12d64c1bd473e1de1f50f601/plugin-quiz/docs/operations.md)
