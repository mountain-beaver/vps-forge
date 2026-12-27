<p align="center"><sub><a href="README.md">English</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.ja.md">日本語</a> · <b>Русский</b></sub></p>

<!-- translation of README.md, source sha256: e72387095b15 -->

<p><picture>
  <source media="(max-width: 700px) and (prefers-color-scheme: dark)" srcset="docs/assets/readme/mobile-dark.svg">
  <source media="(max-width: 700px)" srcset="docs/assets/readme/mobile-light.svg">
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/title-dark.svg">
  <img src="docs/assets/readme/title-light.svg" width="100%" alt="vps-forge. ИИ защищает ваш VPS. Потеряли доступ? Сервер вернёт настройки. Рыжий кот прыгает между серверными стойками за ключом.">
</picture></p>

<p align="center">
  <a href="https://github.com/mountain-beaver/vps-forge/releases/latest"><img alt="Последняя версия" src="https://img.shields.io/github/v/release/mountain-beaver/vps-forge?style=flat-square&amp;labelColor=111632&amp;color=ea5227&amp;label=version"></a>
  <a href="https://github.com/mountain-beaver/vps-forge/actions/workflows/ci.yml"><img alt="Состояние CI" src="https://img.shields.io/github/actions/workflow/status/mountain-beaver/vps-forge/ci.yml?branch=main&amp;style=flat-square&amp;labelColor=111632&amp;label=CI"></a>
  <a href="LICENSE"><img alt="Лицензия: MIT" src="https://img.shields.io/badge/license-MIT-0b7879?style=flat-square&amp;labelColor=111632"></a>
  <img alt="Debian 12, 13" src="https://img.shields.io/badge/Debian-12%20%7C%2013-335384?style=flat-square&amp;labelColor=111632">
  <img alt="Ubuntu 22.04, 24.04, 26.04" src="https://img.shields.io/badge/Ubuntu-22.04%20%7C%2024.04%20%7C%2026.04-335384?style=flat-square&amp;labelColor=111632">
</p>

**ИИ-агент умеет зайти на ваш сервер. vps-forge учит его, что там делать.**

Вы арендуете сервер на Debian или Ubuntu и просите Claude Code, Codex, Cursor, Copilot или Gemini CLI его настроить. С этим бесплатным навыком агент идёт по проверенному плану: закрывает лишнее, настраивает обновления, HTTPS, резервные копии и оповещения, а потом проверяет свою работу. Если его изменение SSH или файрвола закроет вам вход, **сервер сам отменит это изменение через 5 минут.**

**Начать игру** · Node.js 22.20+ · [Другие способы установки](docs/guide.md#quick-start)

```bash
npx skills add mountain-beaver/vps-forge -g
```

Затем скажите агенту, что вам нужно:

> Сделай из этого сервера продакшен для моего Docker-приложения: HTTPS, резервные копии и оповещения на телефон.

## Что будет дальше

1. Агент задаст до четырёх коротких вопросов: зачем нужен сервер, насколько строго его защищать, куда слать оповещения и резервные копии.
2. Он проверит сервер, ничего не меняя, поставит оценку от A до F и покажет план.
3. Затем пройдёт план по шагам и на каждом скажет, что меняет и зачем.
4. В конце он проверит результат снаружи, и вы получите отчёт: оценка до и после, как входить на сервер и что осталось сделать вам.

[Посмотреть реальный запуск](docs/guide.md#see-it-work)

## Что он настраивает

<p><picture>
  <source media="(max-width: 700px) and (prefers-color-scheme: dark)" srcset="docs/assets/readme/map-mobile-dark.svg">
  <source media="(max-width: 700px)" srcset="docs/assets/readme/map-mobile-light.svg">
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/map-dark.svg">
  <img src="docs/assets/readme/map-light.svg" width="100%" alt="Карта мира. SSH-ключи, файрвол, fail2ban, обновления, Docker, HTTPS, резервные копии и оповещения на телефон ведут к готовому серверу.">
</picture></p>

| Остановка | Что будет на сервере |
|---|---|
| **SSH-ключи** | Вы входите по своему ключу как обычный администратор. Вход для root и по паролю выключен, поэтому подбирать пароли бесполезно. |
| **Файрвол** | Закрыты все порты, кроме нужных, для IPv4 и IPv6. В том числе те, что Docker открыл бы в обход файрвола. |
| **fail2ban** | Адреса, с которых раз за разом не удаётся войти, блокируются. Ваш адрес заранее попадает в исключения. |
| **Обновления** | Обновления безопасности ставятся сами. |
| **Docker** | Контейнеры стоят за веб-сервером. Базы данных не открыты в интернет. |
| **HTTPS** | Caddy или nginx обслуживает ваш домен с сертификатом, который продлевается сам. |
| **Резервные копии** | Каждый день зашифрованная копия уходит на другой диск или в облачное хранилище. Агент один раз восстанавливает из неё данные, чтобы убедиться, что она рабочая. |
| **Оповещения на телефон** | ntfy, Telegram или вебхук сообщит о входе по SSH, упавшей службе, заполненном диске или неудачной копии. |
| **Готовый сервер** | Файл `SERVER.md` на сервере объясняет каждый открытый порт и как восстановить данные. |

**Работает на** Debian 12 и 13, Ubuntu 22.04, 24.04 и 26.04, на новых и уже работающих серверах. **Не подходит для** Fedora и RHEL, узлов Kubernetes, Proxmox и хостинга без root.

## Просите всё сразу или что-то одно

| Вы говорите | Агент делает |
|---|---|
| «Проверь мой сервер. Ничего не меняй.» | Отчёт, где худшие проблемы стоят первыми, и план. |
| «Перенеси SSH на порт 2222 и добавь fail2ban. Больше ничего.» | Ровно это и одна строка о том, что ещё он заметил. |
| «SSH только через Tailscale.» | Закрывает публичный SSH, но лишь после того, как вход через Tailscale сработал. |
| «Мой сервер взломали?» | Ищет следы взлома. Если находит, останавливается и помогает собрать сервер заново. |
| «Подготовь этот VPS для Coolify.» | Та же защита, но доступ и порты, нужные Coolify, остаются открытыми. |

[Другие примеры](docs/guide.md#what-you-say-what-you-get)

## Потеряли доступ? Сервер продолжит без вас

<p><picture>
  <source media="(max-width: 700px)" srcset="docs/assets/readme/continue-mobile.svg">
  <img src="docs/assets/readme/continue.svg" width="100%" alt="Во входе отказано: кот падает. Таймер отсчитывает время от 05:00, сервер возвращает сохранённые настройки, и кот снова у контрольной точки, вход выполнен.">
</picture></p>

Перед опасным изменением SSH или файрвола агент сохраняет настройки и запускает таймер **на самом сервере**. Если новый вход удался, агент останавливает таймер. Если нет, сервер сам возвращает прежние настройки.

[Как работает откат](docs/guide.md#every-risky-change-has-an-automatic-undo) · [Запись потери доступа и отката](docs/assets/deadman-demo.json)

## Один и тот же ИИ, с навыком и без

<p><picture>
  <source media="(max-width: 700px)" srcset="docs/assets/readme/scores-mobile.svg">
  <img src="docs/assets/readme/scores.svg" width="100%" alt="Рекорды, по 60 прогонов. Файрвол включён: 46 без навыка, 60 с ним. Чистая проверка SSH: 4 и 60. Заблокирован IP своего администратора: 7 и 0.">
</picture></p>

<sub>Claude Opus 5.5 на реальных виртуальных машинах, дорелизная сборка. Проверки написал автор навыка, и около 70% разницы в оценках дают проверки, совпадающие с настройками навыка по умолчанию. <a href="docs/bench/method.md">Методика и ограничения</a></sub>

## Какая оценка у вашего сервера?

Узнайте её, от A до F, без всякого ИИ. Скрипт только читает и ничего не меняет.

```bash
curl -fsSLO https://raw.githubusercontent.com/mountain-beaver/vps-forge/v1.3.0/skills/vps-forge/scripts/audit.sh
less audit.sh          # сначала прочитайте
sudo bash audit.sh
```

[Что означают оценки](docs/guide.md#grades)

## Перед стартом

> [!IMPORTANT]
> Навык работает от root. Сначала сделайте снимок сервера у провайдера и найдите консоль восстановления. Таймер не отменит изменения в файрволе самого провайдера.

[Руководство](docs/guide.md) · [Настройки](docs/server.md) · [Что читает агент](skills/vps-forge/SKILL.md) · [Как помочь](CONTRIBUTING.md) · [Безопасность](SECURITY.md) · [MIT](LICENSE)

<p align="center"><sub>Это перевод английского README. Если версии расходятся, верна английская. Нашли ошибку в переводе? Откройте <a href="https://github.com/mountain-beaver/vps-forge/issues">issue</a>.</sub></p>
