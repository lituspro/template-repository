# ИИ-агенты: правила, навыки и защита

Проект поддерживает пять агентов: GitHub Copilot, Claude Code, OpenAI Codex, Cursor и Gemini CLI. Владелец может работать в любом из них, а правила, навыки и запреты везде одни и те же. Этот файл описывает, как этого добиться при настройке, встраивании и обновлении. Возможности агентов меняются: при сомнении сверяйся с их документацией по ссылкам внизу.

## Правила

- Единственный источник правил — [AGENTS.md](../AGENTS.md). Copilot, Codex и Cursor читают его сами, в том числе вложенные `AGENTS.md` в папках приложений и пакетов: действует ближайший к изменяемому файлу.
- [CLAUDE.md](../CLAUDE.md) состоит из одной строки `@AGENTS.md`. Claude Code читает `AGENTS.md` сам только при отсутствии любого `CLAUDE.md` в проекте и в папках выше, а явная ссылка работает всегда, в том числе в облачных сессиях.
- [GEMINI.md](../GEMINI.md) состоит из одной строки `@./AGENTS.md`. По умолчанию Gemini CLI читает только `GEMINI.md`. Не добавляй `AGENTS.md` в настройку `context.fileName`: тогда он прочитает правила дважды.
- Не добавляй правила в `CLAUDE.md` и `GEMINI.md` и не создавай других файлов правил: `.github/copilot-instructions.md`, `.cursor/rules`, `.claude/CLAUDE.md`. Иначе правила разойдутся.
- В `AGENTS.md` пиши только то, чего агент не узнает из кода: команды, границы частей, неочевидные запреты, решения владельца. Обзоры, которые повторяют код, и общеизвестные советы не пиши: они тратят внимание агента и устаревают. Порядок действий выносится в навыки, а запрет, который можно проверить автоматически, — в проверку или хук.

## Навыки

Навыки лежат в `.agents/skills/<имя>/SKILL.md` по открытому стандарту [Agent Skills](https://agentskills.io/specification). В заголовке навыка `name` совпадает с именем папки, а `description` говорит, что делает навык и когда его применять.

| Агент | Как находит навыки |
| --- | --- |
| Copilot, Codex, Cursor, Gemini CLI | Сами читают `.agents/skills/` |
| Claude Code | Ищет навыки только в `.claude/skills/`. Читает их по ссылкам из таблицы «Порядок работы» в [AGENTS.md](../AGENTS.md) |

Не создавай ссылок или копий `.claude/skills/` на `.agents/skills/`: Copilot читает обе папки и увидит каждый навык дважды. Новый навык проекта добавляй в `.agents/skills/` и в таблицу навыков в `AGENTS.md`.

## Защита, которая не зависит от внимания агента

Текст правил агент может нарушить по ошибке. Поэтому главные запреты проверяются автоматически, в три слоя:

1. **Git-хуки** по разделу «Защита main» в [git.md](git.md): нельзя коммитить в `main` и перезаписывать историю. Работают во всех агентах и в терминале.
2. **Защита `main` на GitHub** по разделу 4 [github.md](github.md), если она доступна на тарифе. Работает, даже если хуки пропущены.
3. **Запреты в настройках агента.** Они не дают агенту прочитать файл с секретами и пропустить хуки ключом `--no-verify`.

Для Claude Code сохрани в Git файл `.claude/settings.json`. Формат проверен по [документации](https://code.claude.com/docs/en/permissions):

```json
{
  "permissions": {
    "deny": [
      "Read(./**/.env)",
      "Read(./**/.env.local)",
      "Read(./**/.env.*.local)",
      "Read(./**/.env.production)",
      "Read(./**/.env.development)",
      "Read(./**/.env.test)",
      "Bash(git * --no-verify*)",
      "Bash(git push --force*)",
      "Bash(git push * --force*)",
      "Bash(git push -f*)",
      "Bash(git push * -f*)"
    ]
  }
}
```

Шаблоны `./**/` охватывают и корень, и папки приложений. Файл `.env.example` остаётся доступным: в нём только безопасные примеры. Если проект хранит секреты в файлах с другими именами, добавь их сюда же. Личные настройки Claude Code (`.claude/settings.local.json`) в Git не попадают, они перечислены в `.gitignore`.

Для остальных агентов используй их штатные средства, если владелец работает в них постоянно: хуки Copilot в `.github/hooks/*.json`, правила Codex в `.codex/rules/`, настройки Cursor и Gemini CLI. Формат каждого бери из актуальной документации и проверяй, что запрет срабатывает: попроси агента выполнить запрещённую команду и убедись в отказе.

## Параллельные агенты и отдельные копии

Порядок работы в отдельных копиях описан в разделе «Параллельная работа агентов» [git.md](git.md). Средства агентов:

| Агент | Как создаёт отдельную копию |
| --- | --- |
| Claude Code | `claude --worktree <имя>` или `isolation: worktree` у субагента. Копии лежат в `.claude/worktrees/`. Файл `.worktreeinclude` в синтаксисе `.gitignore` перечисляет неотслеживаемые файлы для копирования, например `.env` |
| Codex | Отдельные копии в приложении Codex и облачные задачи |
| Copilot | Облачный агент работает в своей ветке `copilot/…` и открывает запрос на слияние |
| Cursor | Фоновые агенты и субагенты в отдельных копиях или облачных машинах |
| Любой агент | `git worktree add` вручную по [git.md](git.md) |

Если агент создаёт копию сам, после создания всё равно выполни в ней команду проекта `worktree-setup`, иначе копия будет делить с основной папкой порты и базу.

## Проверка интерфейса

Агент проверяет изменения интерфейса в настоящем браузере и прикладывает к отчёту снимки экрана. Подойдут встроенные средства агента для работы с браузером или [Playwright MCP](https://github.com/microsoft/playwright-mcp). Добавляй MCP-серверы в настройки проекта, только если они нужны постоянно: каждый сервер занимает внимание агента описаниями своих инструментов.

## Ссылки

[AGENTS.md](https://agents.md/), [Agent Skills](https://agentskills.io/specification), [Copilot: инструкции](https://docs.github.com/en/copilot/how-tos/configure-custom-instructions/add-repository-instructions), [Copilot: навыки](https://docs.github.com/en/copilot/how-tos/copilot-on-github/customize-copilot/customize-cloud-agent/add-skills), [Copilot: хуки](https://docs.github.com/en/copilot/how-tos/copilot-on-github/customize-copilot/customize-cloud-agent/use-hooks), [Claude Code: память и правила](https://code.claude.com/docs/en/memory), [Claude Code: навыки](https://code.claude.com/docs/en/skills), [Claude Code: worktrees](https://code.claude.com/docs/en/worktrees), [Codex: AGENTS.md](https://developers.openai.com/codex/guides/agents-md), [Gemini CLI: GEMINI.md](https://google-gemini.github.io/gemini-cli/docs/cli/gemini-md.html), [Cursor: правила](https://cursor.com/docs/context/rules).
