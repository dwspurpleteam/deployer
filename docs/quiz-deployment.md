# Как развернуть Quiz

По умолчанию Quiz и маршрут `/apps/plugin-quiz/` выключены. [Конфигурация Quiz](../apps/calls/quiz/vars/base.yaml) рассчитана на prod. Для stage нужны отдельные сети, адреса, база, ключи и сертификаты

GitSail читает настройки каждого приложения отдельно. Файлы `*.override.yaml` в каталоге Quiz служат примерами. Перенесите нужные поля в раздел `compose` соответствующего приложения через PR. Сохраните текущие тома и переменные. Сеть `default` подключает сервис к общей сети GitSail

## База данных

Подготовьте сертификат с именем `postgres` и закройте доступ к ключу для всех, кроме владельца процесса PostgreSQL (права `0600`). Включите TLS по [примеру для PostgreSQL](../apps/calls/quiz/postgres-tls.override.yaml). Проверьте подключения остальных приложений после перезапуска

Передайте пароли через переменные окружения `QUIZ_APP_DB_PASSWORD` и `QUIZ_MIGRATION_DB_PASSWORD`. Запустите [скрипт создания базы](../apps/calls/quiz/provisioning/create-database.sql) из корня репозитория через psql с правами администратора. Укажите адрес сервера и пользователя через настройки подключения psql

```sh
psql -X -d postgres -f apps/calls/quiz/provisioning/create-database.sql
```

Скрипт создает базу `plugin_quiz` и две роли. Flyway выполняет миграции от имени `quiz_migrator`, приложение работает от имени `quiz_app`. Повторный запуск сохраняет существующие пароли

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

В `/srv/dwspurpleteam/quiz/prod/tls` положите пары `control.crt` и `control.key` для `quiz-control.vareonix.cc`, `meet-service.crt` и `meet-service.key` для `quiz-meet-service.vareonix.cc`. Укажите имена в SAN. Ключи читает nginx (UID 101, права `0400`). Оба имени доступны внутри Docker

## Подключение к платформе

Проверьте, что подсети `172.30.42.0/29` и `172.30.43.0/29` свободны. Включите `compose.x-gitsail.enabled` в настройках Quiz. Дождитесь создания сетей и проверьте состояние контейнеров. Публичный маршрут пока оставьте выключенным

* [Plugin Manager](../apps/calls/quiz/manager-network.override.yaml) обращается с адреса `172.30.42.2` к `172.30.42.3:443/control`. Прокси передает команды в Quiz на `127.0.0.1:8082`
* [Meet](../apps/calls/quiz/meet-network.override.yaml) принимает запросы от прокси `172.30.43.2`. Прокси разрешает доступ только Quiz с адреса `172.30.43.3`. Скопируйте [настройки доступа](../apps/calls/quiz/configs/meet-plugin-integration.json.tmpl) в `/srv/dwspurpleteam/quiz/prod/config/meet-plugin-integration.json`. Если уже подключены другие плагины, добавьте запись Quiz в массив `plugins`. Дайте Meet доступ на чтение к этому файлу и `meet-service-key`, а Manager к `truststore.p12`

При обновлении старой конфигурации удалите из записи Quiz поля `launchEnabled` и `apiBaseUrl`. Meet определяет адрес API по `frontend.url-web` в реестре. Проверьте совпадение с `QUIZ_PUBLIC_API_BASE_URL`

Сверьте совместимость сборок Quiz, Meet и Attendance с frontend SDK 0.2.0 и MessageChannel v2. Зарегистрируйте [манифест Quiz](https://github.com/dwspurpleteam/plugins/blob/c194bdd7a835ed8df59d5bee335e3a01afaa1230/plugin-quiz/manifests/plugin-quiz-1.0.0-manifest-1.1.json) и разрешите семь указанных в нем событий StreamAPI. Включите `app.quiz.enabled` в [настройках nginx](../apps/calls/nginx/vars/base.yaml)

## Проверка и откат

Проверьте `/apps/plugin-quiz/actuator/health`, запуск и остановку викторины через Manager, получение результатов в звонке без задержки. Публичный запрос к `/meet/internal-api/v1/plugin-services/` должен вернуть 404. Проверьте также запуск плагина посещаемости

При обновлении остановите прежнюю реплику Quiz и пересоздайте вместе с новой репликой прокси управления, который использует ее сетевое пространство. Для отката сначала выключите публичный маршрут, затем верните совместимые версии приложений и настройки Meet. Перед удалением сетей отключите от них Manager и Meet. Сохраните базу и ключи

[Проверки на стенде](https://github.com/dwspurpleteam/plugins/blob/c194bdd7a835ed8df59d5bee335e3a01afaa1230/plugin-quiz/docs/testing.md) · [Резервные копии и восстановление](https://github.com/dwspurpleteam/plugins/blob/c194bdd7a835ed8df59d5bee335e3a01afaa1230/plugin-quiz/docs/operations.md)
