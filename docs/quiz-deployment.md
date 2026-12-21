# Как развернуть Quiz

[Quiz](../apps/calls/quiz/vars/base.yaml) и [маршрут плагина](../apps/calls/nginx/vars/base.yaml) включены в prod. GitSail пропускает Quiz на stage, поскольку у приложения нет `vars/stage.yaml`. До слияния в `main` подготовьте PostgreSQL, секреты и настройки Meet. Проверьте конфигурацию командами `gitsail validate` и `gitsail plan`

## База данных

Quiz подключается к `postgres:5432` в общей сети Docker без TLS. В этом режиме трафик между Quiz и базой не зашифрован

Создайте базу `plugin_quiz` с владельцем `quiz_migrator`. Запретите доступ к базе и схеме `public` для роли `PUBLIC`. Роли `quiz_app` нужны `CONNECT` на базу, `USAGE` на схему и `SELECT, INSERT, UPDATE, DELETE` на таблицы. Задайте те же права для будущих таблиц через `ALTER DEFAULT PRIVILEGES FOR ROLE quiz_migrator`

До запуска Quiz выполните `flyway migrate` от имени `quiz_migrator` с [миграциями из версии образа](https://github.com/dwspurpleteam/plugins/tree/8f40e0b18050609941b17b8bf3912be3853e30f7/plugin-quiz/backend/src/main/resources/db/migration). Используйте адрес из `QUIZ_DB_URL`. Затем выполните `flyway validate` с теми же настройками

## Секреты

[GitSail](https://github.com/dmironenko/gitsail/blob/master/docs/ru/recipes/secrets.md) расшифровывает значения `ENC[...]` на сервере. Для Quiz он создает один файл `configs/service.env`. Пользователи с доступом к `docker inspect` могут прочитать переменные контейнера. В Meet подключен только ключ этого плагина

| Поле Quiz | Назначение |
| --- | --- |
| `QUIZ_DB_PASSWORD` | Пароль роли `quiz_app` |
| `QUIZ_MIGRATION_PASSWORD` | Пароль роли `quiz_migrator` |
| `QUIZ_MEET_SERVICE_KEY` | Ключ из 32 случайных байтов в base64url без заполнения. При замене обновите также `serviceKey` в записи Quiz в `app.integration.plugins` у Meet |
| `QUIZ_ENCRYPTION_KEY` | Ключ шифрования из 32 случайных байтов в base64. Сохраните его для восстановления данных |

Quiz обращается к [Meet](../apps/calls/meet/vars/base.yaml) по адресу `http://meet:6080/meet` в общей сети GitSail. Meet проверяет адрес сервиса `quiz`, ключ и права плагина. Для любого другого адреса требуется HTTPS

## Подключение к платформе

Все сервисы используют общую сеть GitSail. Manager отправляет команды на `https://calls.vareonix.cc/apps/plugin-quiz/control`. Внутри Docker это имя ведет на [ingress](../apps/ingress/nginx/vars/base.yaml), поэтому nginx видит адрес `pluginmanager` и передает его в `quiz:8082`. Quiz проверяет адреса `ingress` и `pluginmanager`. Запросы от других контейнеров и внешних клиентов должны получить 403

[Настройки доступа Meet](../apps/calls/meet/vars/base.yaml) разрешают Quiz проверять права участника, читать список участников и состояние звонка. Meet принимает эти запросы только от сервиса `quiz` с его ключом

Для нового плагина добавьте запись в `app.integration.plugins` в [base.yaml](../apps/calls/meet/vars/base.yaml). Укажите `pluginId`, зашифрованный `serviceKey`, разрешенные адреса `allowedSources` и права `scopes`. [Шаблон](../apps/calls/meet/configs/integration.json.tmpl) соберет общий файл для всех плагинов

Проверьте поддержку frontend SDK 0.2.0 и MessageChannel v2 в Quiz, [Meet](https://github.com/dwspurpleteam/openvidu-meet/commit/afa0611496aca973bb21e18a185618e50da8d4c6) и Attendance, а также доставку команд из [Manager](https://github.com/dwspurpleteam/plugin-manager-service/commit/612e028c43dcb23dad85f1f470306d19565dd0b9). Зарегистрируйте [манифест Quiz](https://github.com/dwspurpleteam/plugins/blob/8f40e0b18050609941b17b8bf3912be3853e30f7/plugin-quiz/manifests/plugin-quiz-1.0.0-manifest-1.1.json) и разрешите семь указанных в нем событий StreamAPI.

## Проверка и откат

Проверьте `/apps/plugin-quiz/actuator/health`, запуск и остановку викторины через Manager, получение результатов в звонке без задержки. Публичный запрос к `/meet/internal-api/v1/plugin-services/` должен вернуть 404. Проверьте также запуск плагина посещаемости

Для отключения задайте `app.quiz.enabled: false` в nginx звонков, `app.quiz_control: false` в ingress и `compose.x-gitsail.enabled: false` в Quiz. Сохраните базу и ключи

[Проверки на стенде](https://github.com/dwspurpleteam/plugins/blob/8f40e0b18050609941b17b8bf3912be3853e30f7/plugin-quiz/docs/testing.md) · [Резервные копии и восстановление](https://github.com/dwspurpleteam/plugins/blob/8f40e0b18050609941b17b8bf3912be3853e30f7/plugin-quiz/docs/operations.md)
