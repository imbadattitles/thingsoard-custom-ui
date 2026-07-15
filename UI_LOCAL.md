# Локальная разработка ThingsBoard UI без Docker

Сценарий запускает Angular UI непосредственно в Windows. Docker, Maven, Java,
`application` и локальная база данных не требуются. Для функционального теста
нужен доступный ThingsBoard backend: локальный, тестовый или staging.

## Как работает вход

```text
http://localhost:4200 -> Angular proxy -> ThingsBoard backend
```

В браузере открывается локальный UI, но форма входа отправляет запрос в
указанный backend. Используйте обычный логин и пароль от этого сервера.
Устройства, дашборды и WebSocket также загружаются с него.

Важно: действия из локального UI изменяют данные выбранного backend. Для
разработки безопаснее использовать тестовый сервер и отдельную учётную запись.

## Запуск

Из корня репозитория:

```powershell
.\ui.ps1 dev -BackendUrl "https://tb-test.example.com"
```

Откроется <http://localhost:4200>. После этого редактируйте файлы в
`ui-ngx/src`: Angular автоматически пересобирает UI. Остановка — `Ctrl+C`.

Если backend запущен локально из IDE на стандартном dev-порту:

```powershell
.\ui.ps1 dev -BackendUrl "http://localhost:8080"
```

Если браузер не нужно открывать автоматически:

```powershell
.\ui.ps1 dev -BackendUrl "https://tb-test.example.com" -NoOpen
```

## Проверки

```powershell
.\ui.ps1 check    # быстрая development-компиляция
.\ui.ps1 lint     # ESLint
.\ui.ps1 build    # production-сборка
.\ui.ps1 status   # версии и состояние зависимостей
.\ui.ps1 install  # принудительная переустановка зависимостей
```

Перед переносом изменений на сервер:

```powershell
.\ui.ps1 check
.\ui.ps1 lint
.\ui.ps1 build
git diff --check
git status --short
```

Production-результат находится в:

```text
ui-ngx/target/generated-resources/public
```

Первая команда автоматически выполняет `yarn install` и может работать долго.
Последующие запуски используют `ui-ngx/node_modules`. Переустановка выполняется
автоматически, только когда меняются `package.json`, `yarn.lock` или
`ui-ngx/patches`.

Текущий Node.js 20.20.0 поддерживается Angular 20. Серверная Maven-сборка
использует Node.js 22.22.2, поэтому финальную проверку на сервере следует
выполнять штатным серверным пайплайном.

Если PowerShell запрещает выполнение локальных скриптов:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\ui.ps1 dev `
  -BackendUrl "https://tb-test.example.com"
```
