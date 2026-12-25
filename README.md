<p align="center">
  <img src="Sources/EdgeAISubHUD/Resources/AppIcon.png" width="96" height="96" alt="EdgeAISubHUD App Icon">
</p>

<h1 align="center">EdgeAISubHUD (macOS)</h1>

<p align="center">
  <a href="https://github.com/LookForExcuses/edge-ai-sub-hud/releases/latest"><img src="https://img.shields.io/badge/release-v0.2.0-F59E0B?style=flat-square&labelColor=0D1117" alt="Release v0.2.0"></a>
  <a href="https://github.com/LookForExcuses/edge-ai-sub-hud/releases"><img src="https://img.shields.io/github/downloads/LookForExcuses/edge-ai-sub-hud/total?style=flat-square&label=downloads&color=34D399&labelColor=0D1117" alt="GitHub Downloads"></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-94A3B8?style=flat-square&labelColor=0D1117" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-6.0_%2F_SwiftUI_%2B_AppKit-F05138?style=flat-square&labelColor=0D1117" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-64748B?style=flat-square&labelColor=0D1117" alt="MIT License"></a>
</p>

<p align="center">
  <a href="https://t.me/aidevsecopsbot"><img src="https://img.shields.io/badge/Telegram-@aidevsecopsbot-26A5E4?style=flat-square&logo=telegram&logoColor=white&labelColor=0D1117" alt="Telegram"></a>
  <a href="https://x.com/ViceBuilder"><img src="https://img.shields.io/badge/X_(Twitter)-@ViceBuilder-F8FAFC?style=flat-square&logo=x&logoColor=white&labelColor=0D1117" alt="X @ViceBuilder"></a>
  <a href="https://www.youtube.com/@SynapseAIBlog"><img src="https://img.shields.io/badge/YouTube-SYNAPSE_%2F%2F_AI_%26_Web3-FF0000?style=flat-square&logo=youtube&logoColor=white&labelColor=0D1117" alt="YouTube SYNAPSE"></a>
  <a href="https://www.youtube.com/@achtoesli-days"><img src="https://img.shields.io/badge/YouTube-%D0%A7%D1%82%D0%BE_%D0%95%D1%81%D0%BB%D0%B8%3F-FF0000?style=flat-square&logo=youtube&logoColor=white&labelColor=0D1117" alt="YouTube Что Если?"></a>
  <a href="https://www.instagram.com/synapsai_dev/"><img src="https://img.shields.io/badge/Instagram-@synapsai__dev-E4405F?style=flat-square&logo=instagram&logoColor=white&labelColor=0D1117" alt="Instagram"></a>
</p>

Нативный open-source виджет для macOS в духе концепта «белой точки у правого края экрана» (`SwiftUI + AppKit NSPanel`) для контроля AI-подписок, лимитов API и локальных расходов `Claude Code` / `Codex CLI` / `Antigravity`.

## Возможности

- **Белая точка у правого края экрана:** в свёрнутом состоянии занимает `44×96 pt` и не мешает работе в других окнах.
- **Плавное раскрытие по наведению курсора:** при наведении мыши на точку выезжает панель с кольцами прогресса квот и подписок.
- **Карточки и фиксация:** наведение на кольцо показывает расход и остаток (`Закрепить` / клик фиксирует док).
- **Таблица `Sidebar: расходы и подписки`:** переключение валют (`USD`, `EUR`, `RUB`), добавление, редактирование и удаление планов, сохранение в `~/.edge-ai-sub-hud.json`.
- **Локальный скан CLI-логов:** читает токены из `~/.claude/projects/*.jsonl`, `~/.codex/sessions/**/*.jsonl` и сессий `Antigravity` без отправки данных наружу.

## Установка готовой сборки

Скачайте `EdgeAISubHUD-0.2.0-arm64.zip` со страницы [GitHub Releases](https://github.com/LookForExcuses/edge-ai-sub-hud/releases/latest), распакуйте и перенесите `EdgeAISubHUD.app` в `/Applications`.

## Тесты и сборка `.app` из исходников

```bash
swift test
./scripts/build_app.sh
open dist/EdgeAISubHUD.app
```

## Автор и лицензия

Создал и развивает **Олег Гапонов ([@LookForExcuses](https://github.com/LookForExcuses))**: [labsnotes.xyz](https://labsnotes.xyz) · [Telegram @aidevsecopsbot](https://t.me/aidevsecopsbot) · [X @ViceBuilder](https://x.com/ViceBuilder).

MIT — см. [LICENSE](./LICENSE).
