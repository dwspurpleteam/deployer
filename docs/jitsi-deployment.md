# Развёртывание Jitsi

GitSail собирает [Jicofo](../apps/calls/jitsijicofo) и [JVB](../apps/calls/jitsijvb) на сервере из репозиториев `dwspurpleteam/jicofo` и `dwspurpleteam/jitsi-videobridge`. Поле `build.tag` в каждом приложении закрепляет полный SHA коммита. Maven собирает дистрибутив, общий образ `ghcr.io/jitsi/base-java:stable-11509-2` предоставляет Java 21 и s6. Скрипты запуска и шаблоны конфигурации извлекаются из архива docker-jitsi-meet с проверкой SHA-256. Готовые образы Jicofo и JVB не используются. Профиль рассчитан на один JVB без autoscaler-sidecar. JVB публикует медиапорт `10000/udp`. Сигнализация и веб-клиент доступны на `jitsi.calls.vareonix.cc:443`.

После прохождения CI в основной ветке JVM-репозитория секрет `DEPLOYER_TOKEN` позволяет workflow отправить `repository_dispatch` в deployer. Deploy workflow открывает PR с новым `build.tag`. Для первого развёртывания используются уже закреплённые коммиты с поддержкой плагинов. До применения проверьте `gitsail validate` и `gitsail plan`. Для отката верните прежние теги исходников или восстановите прежние `image` и уберите блоки `build` у компонентов.

## Профиль плагинов

Включите профиль после выделения Jitsi собственного каталога Registry и Plugin Manager с отдельными хранилищами и регистрацией манифестов. Registry и Manager в конфигурации профиля ожидаются по адресам `jitsipluginregistry:8080` и `jitsipluginmanager:8080`. У Manager порт RoutesService `9000`, его настройка реестра должна соответствовать `app.plugins.registry_id` в Prosody.

1. В [jitsiweb](../apps/calls/jitsiweb/vars/base.yaml) закрепите опубликованный SHA сборки веб-клиента с поддержкой плагинов и включите `app.plugins.enabled`. Настройка загружает `config.meetingPlugins = true`, включает XMPP WebSocket и отключает P2P.
2. Убедитесь, что [Prosody](../apps/calls/jitsiprosody/vars/base.yaml) закреплена на совместимом коммите ветки Jitsi Meet. Для Quiz закрепите коммиты с защищённым запуском, Host API и событиями участия в Prosody и StreamAPI. Включите `app.plugins.enabled` в Prosody и [Jicofo](../apps/calls/jitsijicofo/vars/base.yaml).
3. Задайте одинаковый случайный секрет длиной не менее 32 символов в `app.plugins.streamapi_secret` у Prosody и Jicofo и `app.jitsi.secret` в [jitsistreamapi](../apps/calls/jitsistreamapi/vars/base.yaml). Храните каждое значение в формате `ENC[...]`. Включите приложение через `compose.x-gitsail.enabled` и установите `app.jitsi_streamapi.enabled: true` в [ingress](../apps/ingress/nginx/vars/base.yaml).

Внутри сети Prosody отправляет события в `jitsistreamapi:19080/webhooks/jitsi` и передаёт права Jicofo через `jitsijicofo:8888/streamapi/permissions`. StreamAPI разрешает получателей через `muc.meet.jitsi:5280/streamapi/actions`. gRPC с TLS обслуживается на `jitsi.calls.vareonix.cc:443`, при этом отдельный StreamAPI использует JetStream `STREAMAPI_JITSI_EVENTS` с префиксом `streamapi.jitsi.v1`. Для Jitsi плагин передаёт в `call_id` и `x-call-id` идентификатор `meetingId` основной MUC, для медиа дополнительно `room_name`.

## Attendance и Quiz

Для Attendance выделите отдельный экземпляр с собственным хранилищем и настройте `ATTENDANCE_STREAMAPI_TARGET=jitsistreamapi:19090` и `ATTENDANCE_STREAMAPI_PLAINTEXT=true` в общей сети. Опубликуйте Jitsi-версию манифеста в отдельном Registry с HTTPS-адресом iframe, health и control этой установки. Доступ к control предоставляется Jitsi Manager. При проверке дождитесь `ACTIVE`, откройте iframe и проверьте начальный состав, вход и выход участника.

Для Quiz создайте отдельную базу и экземпляр сервиса по [инструкции Quiz](quiz-deployment.md). Настройте проверку JWT в Jitsi через `app.env` приложений Prosody, Jicofo и Jitsi Meet. Профиль требует проверенный `context.user.id` в JWT участника. В `app.plugins.extra_muc_configuration` Prosody добавьте Lua-таблицу `meeting_plugins_secure` с записью `quiz` и полями `url`, `api_base_url` и `credential`. Значения должны совпадать с URL iframe, публичным API и ключом сервиса из таблицы. В полях Lua-таблицы используйте точки с запятой, поскольку шаблон docker-jitsi-meet использует запятые как разделители отдельных настроек Prosody. Строку с ключом сервиса зашифруйте целиком. Включите `app.jitsi_quiz.enabled` в ingress, когда совместимые Prosody, Jitsi Meet и отдельный Quiz готовы.

| Параметр Jitsi Quiz | Значение |
|---|---|
| `frontend.url-web` | `https://jitsi.calls.vareonix.cc/apps/plugin-quiz/` |
| `backend.health-url` | `https://jitsi.calls.vareonix.cc/apps/plugin-quiz/actuator/health` |
| `backend.control-url` | `https://jitsi.calls.vareonix.cc:4443/apps/plugin-quiz/control` |
| `QUIZ_PUBLIC_API_BASE_URL` | `https://jitsi.calls.vareonix.cc/apps/plugin-quiz/api/v1` |
| `QUIZ_MEET_BASE_URL` | `https://jitsi.calls.vareonix.cc:4443` |
| `QUIZ_MEET_SERVICE_KEY` | Ключ `credential` из записи Quiz в `meeting_plugins_secure`, 32 случайных байта в base64url без дополнения (43 символа) |
| `QUIZ_STREAM_API_TARGET` | `jitsi.calls.vareonix.cc:443` |
| `QUIZ_CONTROL_ENABLED` | `true` |
| `QUIZ_CONTROL_BIND_ADDRESS` | `jitsiquiz` |
| `QUIZ_CONTROL_INGRESS` | `ingress` |
| `QUIZ_CONTROL_MANAGER` | `jitsipluginmanager` |

Порт `4443` слушает только в сети Docker. На нём ingress передаёт команды Manager в control Quiz, а запросы грантов, состава и состояния звонка в Prosody. Снаружи проверяйте 404 для backend control и Host API на `443`. Из звонка проверьте, что модератор может запустить Quiz, поздний участник получает окно и отправляет ответ, остановка отзывает доступ, а результаты появляются у адресатов.

Тестовый адаптер медиа StreamAPI использует профиль с доступным гостевым входом и прямой сигнализацией SSRC. Совместимость с закрытыми комнатами и E2EE выходит за рамки этого профиля. При откате сначала отключите маршруты профиля в ingress и каталог в jitsiweb, затем параметры плагинов в Prosody и Jicofo и приложение jitsistreamapi.
