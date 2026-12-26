<p align="center"><sub><a href="README.md">English</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.ja.md">日本語</a> · <b>Русский</b></sub></p>

<!-- translation of README.md, source sha256: bef966b914bf -->

# vps-forge

Установите **навык для настройки и защиты VPS на Debian и Ubuntu** в Claude Code, Codex или Cursor. Если после изменения не удастся снова войти по SSH, сервер сам отменит изменение по таймеру.

**Установка** · Node.js 22.20+ · [Другие способы](docs/guide.md#quick-start)

```bash
npx skills add \
  mountain-beaver/vps-forge -g
```

## Аудит на сервере без ИИ в режиме чтения

<!-- audit-example:start -->
```bash
curl -fsSLO https://raw.githubusercontent.com/mountain-beaver/vps-forge/v1.3.0/skills/vps-forge/scripts/audit.sh
less audit.sh          # прочитайте, прежде чем запускать что-либо от root
sudo bash audit.sh     # только чтение; --json для машинного вывода
```

```text
EXPOSURE
  FAIL  exposure.docker_db  container 'db' publishes 0.0.0.0:5432->5432/tcp … on all
        interfaces (database or DB admin panel); Docker bypasses ufw. …
…
Grade: F (capped at F by exposure.docker_db) · Score: 54/100
```

Фрагмент с тестовой машины: Ubuntu 24.04 с открытым наружу контейнером Postgres. `--share` выводит карточку, где есть только ОС, оценка и дата. [Что означают оценки](docs/guide.md#grades)
<!-- audit-example:end -->

## Что произойдёт, если SSH отклонит новый вход?

<p><picture>
  <source media="(max-width: 700px) and (prefers-color-scheme: dark)" srcset="docs/assets/mobile-dark.svg">
  <source media="(max-width: 700px)" srcset="docs/assets/mobile-light.svg">
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/scene-dark.svg">
  <img src="docs/assets/scene-light.svg" width="100%" alt="Проверка SSH проходит, но новый вход отклонён. Через минуту сервер отменяет изменение, и администратор снова входит.">
</picture></p>

**[Запись теста SSH](docs/assets/deadman-demo.json) · фрагменты**. Тестовый скрипт задал `AllowUsers deploy`. SSH принял конфигурацию, но не пустил администратора. Через минуту откат вернул доступ.

Перед изменением SSH, правил файрвола, sudo или PAM агент сохраняет настройки и ставит таймер, по умолчанию **на 5 минут**. Затем проверяет конфигурацию и отключает таймер только после успешного входа через новое соединение. [Как работает откат](docs/guide.md#every-risky-change-has-an-automatic-undo)

## Как часто агент блокировал IP своего администратора?

<p><picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/bans-dark.svg">
  <img src="docs/assets/bans-light.svg" width="100%" alt="Каждый квадрат обозначает прогон. Блокировок IP администратора без навыка семь, с навыком ни одной.">
</picture></p>

**Без навыка в 7 из 60 прогонов, с навыком в 0 из 60. Доступ сохранился в обеих группах.** На реальных виртуальных машинах сравнивали Claude Opus 5.5 без навыка и с его дорелизной версией. Выпущенные версии в этом бенчмарке не тестировали.

Проверяющую программу написал автор навыка. Около 70% разницы итоговых оценок дают проверки, совпадающие с настройками навыка по умолчанию.

| Проверка | Без навыка | С навыком |
|---|---:|---:|
| Файрвол включён | 46/60 | 60/60 |
| `ssh-audit` без ошибок | 4/60 | 60/60 |

Предупреждения допустимы. [Методика и ограничения](docs/bench/method.md) · [Данные](docs/bench/results.json)

## Откройте новый сеанс агента

> Проверь мой VPS с помощью vps-forge. Ничего не меняй. Покажи, что стоит исправить в первую очередь.

**До одобрения изменений** сделайте снимок сервера у провайдера и найдите консоль восстановления. Таймер не отменит изменения файрвола провайдера. Если агент меняет SSH или файрвол без предварительного запуска `vps-forge-deadman arm`, остановите его.

## Что попросить дальше

- **Новый VPS** · Разверни моё Docker-приложение с HTTPS, резервными копиями и оповещениями на телефон.
- **Работающий сервер** · Перенеси SSH на порт 2222 и добавь fail2ban. Больше ничего не меняй.
- **Закрытый доступ** · Разреши SSH только через Tailscale.

[Другие примеры](docs/guide.md#what-you-say-what-you-get) · [Настройки и профили](docs/server.md) · [Вопросы и восстановление доступа](docs/guide.md#faq)

## Проект

[Инструкции агента](skills/vps-forge/SKILL.md) · [Как помочь](CONTRIBUTING.md) · [Сообщить об уязвимости приватно](SECURITY.md)

## Лицензия

[MIT](LICENSE). Навык вносит изменения на серверах от root. Он сделан так, чтобы действовать осторожно, но за свои системы отвечаете вы: держите снапшоты и доступ к консоли и читайте, что он запускает.

<p align="center"><sub>Это перевод английского README. Если версии расходятся, верна английская. Нашли ошибку в переводе? Откройте <a href="https://github.com/mountain-beaver/vps-forge/issues">issue</a>.</sub></p>
