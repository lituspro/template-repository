# GitHub: репозиторий, CI и Dependabot

Выполняй этот файл, если владелец выбрал проверки на GitHub. Каждое действие с настройками репозитория перечисли в плане. После согласия плана отдельного подтверждения для этих действий не нужно.

## Что доступно бесплатно

| Возможность | Публичный репозиторий | Приватный на бесплатном тарифе |
| --- | --- | --- |
| GitHub Actions | Да | Да, с месячным лимитом минут |
| Dependabot: оповещения и обновления | Да | Да |
| Защита ветки `main` (rulesets) | Да | Нет, нужен GitHub Pro или выше |
| Автослияние запроса после проверок | Да | Нет, нужен GitHub Pro или выше |
| Поиск секретов и блокировка их отправки | Да | Нет, нужна платная GitHub Secret Protection |
| Анализ кода CodeQL | Да | Нет, нужна платная GitHub Code Security |

Тариф определяется по владельцу репозитория. Для личного репозитория это `gh api user --jq .plan.name` (`free`, `pro` и т. д.). Если репозиторий принадлежит организации, это `gh api orgs/<организация> --jq .plan.name`; без прав администратора организации спроси тариф у владельца. Если команда ничего не вывела, токену не хватает права читать тариф: спроси владельца. Если создание правила или включение автослияния вернуло ошибку, прочитай её текст. Он называет причину: возможность недоступна на этом тарифе или у токена не хватает прав. Во втором случае не пропускай шаг, а сообщи владельцу. Для приватного репозитория на бесплатном тарифе пропусти недоступные шаги ниже, они отмечены. Защиту тогда дают хуки с gitleaks и защитой `main` по [git.md](git.md), проверка `check` в CI и правило в [AGENTS.md](../AGENTS.md) сливать запрос только после успешной проверки. Объясни владельцу эту разницу простыми словами. Актуальные условия сверяй с [документацией GitHub](https://docs.github.com/en/get-started/learning-about-github/githubs-plans).

## Порядок

Разделы 1–3 выполняй на шаге «GitHub» этапа сборки. С этого шага изменения попадают в `main` только через запросы на слияние. Раздел 4, защиту `main` на сервере, выполняй в конце настройки, на этапе завершения: правило ссылается на проверку `check`, которую GitHub должен сначала увидеть. Раздел 5 описывает работу после настройки: перенеси его порядок в [AGENTS.md](../AGENTS.md).

В командах и в workflow основная ветка называется `main`. Если в существующем репозитории она называется иначе, узнай имя командой `gh repo view --json defaultBranchRef --jq .defaultBranchRef.name` и подставляй его.

## 1. Репозиторий

1. Проверь вход: `gh auth status`. Если входа нет, попроси владельца выполнить `gh auth login` в своём терминале.
2. Подключи репозиторий:
   - **Нового репозитория нет.** Создай его без отправки веток: `gh repo create <имя> --private --source=. --remote=origin` (или `--public`). Затем отправь `main`: `git push -u origin main`. Хук защиты `main` разрешает первую отправку, которая создаёт ветку на GitHub.
   - **Владелец уже создал репозиторий.** Узнай адрес, проверь доступ и содержимое: `gh repo view <владелец>/<имя> --json name,isEmpty,viewerPermission`. Подключи его: `git remote add origin <адрес>`. Если репозиторий пустой, отправь `main`: `git push -u origin main`. Если в нём уже есть файлы, например README или лицензия, созданные GitHub, покажи владельцу список. Удалённую историю не перезаписывай: с согласия владельца объедини её с историей проекта в `main` и вернись в ветку шага:

     ```bash
     git switch main
     git pull origin main --allow-unrelated-histories --no-rebase
     # разреши конфликты в пользу файлов проекта и сохрани коммит слияния
     GUARD_ALLOW_MAIN_PUSH=1 git push -u origin main
     git switch <ветка шага>
     git merge main
     ```

     Отправка с `GUARD_ALLOW_MAIN_PUSH=1` — разовое исключение по [git.md](git.md).
3. Настрой слияние: только squash, удаление ветки после слияния, автослияние после проверок.

   ```bash
   gh repo edit --description "<описание>" \
     --enable-squash-merge --enable-merge-commit=false --enable-rebase-merge=false \
     --delete-branch-on-merge
   gh api -X PATCH repos/{owner}/{repo} \
     -f squash_merge_commit_title=PR_TITLE -f squash_merge_commit_message=PR_BODY
   ```

   Автослияние включи отдельно, только для публичного репозитория или платного тарифа: `gh repo edit --enable-auto-merge`.

4. Включи оповещения и автоматические исправления уязвимых зависимостей:

   ```bash
   gh api -X PUT repos/{owner}/{repo}/vulnerability-alerts
   gh api -X PUT repos/{owner}/{repo}/automated-security-fixes
   ```

5. Для публичного репозитория включи поиск секретов с блокировкой отправки и стандартный анализ CodeQL:

   ```bash
   gh api -X PATCH repos/{owner}/{repo} --input - <<'EOF'
   {"security_and_analysis": {"secret_scanning": {"status": "enabled"}, "secret_scanning_push_protection": {"status": "enabled"}}}
   EOF
   gh api -X PATCH repos/{owner}/{repo}/code-scanning/default-setup -f state=configured
   ```

## 2. Workflow проверки

Создай `.github/workflows/check.yml`. Он ставит ту же среду по закреплённым версиям и запускает ту же команду `check`, что и на компьютере.

```yaml
name: check

on:
  pull_request:
    types: [opened, synchronize, reopened, edited]
  push:
    branches: [main]

permissions:
  contents: read

concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true

jobs:
  check:
    runs-on: ubuntu-24.04
    timeout-minutes: 15
    steps:
      - name: Заголовок запроса на слияние по Conventional Commits
        if: github.event_name == 'pull_request'
        env:
          TITLE: ${{ github.event.pull_request.title }}
        run: |
          printf '%s\n' "$TITLE" | grep -qE '^(feat|fix|docs|test|refactor|perf|build|ci|chore)(\([a-z0-9._/-]+\))?!?: .+'
      - uses: actions/checkout@<полный SHA> # <тег версии>
        with:
          persist-credentials: false
          fetch-depth: 0
      # Установка среды и программ по mise.toml и mise.lock: jdx/mise-action.
      - run: <установка зависимостей строго по lock-файлу>
      - run: <команда check>
      - run: <поиск секретов во всей истории, например gitleaks git --redact --no-banner>
```

Если `check` проверяет и сами файлы workflow через actionlint и zizmor по пункту К1 [baseline.md](baseline.md), отдельные шаги для этого не нужны. Первый и последний шаги повторяют то, что делают локальные хуки. Хуки работают только там, где выполнен `setup`, а в свежей копии и у облачных агентов их нет. Заголовок запроса проверяется, потому что при squash он становится сообщением коммита в `main`. Для поиска секретов нужна вся история (`fetch-depth: 0`) и gitleaks той же версии, что и локально.

Каждый внешний action закрепляй полным SHA официального выпуска с тегом в комментарии. SHA получай в момент настройки, а не из памяти:

```bash
repo=actions/checkout
tag=$(gh api repos/$repo/releases/latest --jq .tag_name)
gh api repos/$repo/git/ref/tags/$tag --jq '.object.type + " " + .object.sha'
# Если тип "tag", это аннотированный тег. SHA коммита:
# gh api repos/$repo/git/tags/<sha из предыдущей команды> --jq .object.sha
```

Создай также `.github/dependabot.yml` по разделу 3. Проверь, что `check` проходит локально, закоммить оба файла в ветке шага, отправь ветку и открой запрос на слияние по разделу 5. Дождись результата: `gh pr checks --watch`. Если проверка упала, посмотри журнал (`gh run view <id> --log-failed`), исправь причину и повтори.

Лучше, чтобы `check` не требовал секретов. Если тестовые ключи всё же нужны, передавай их через `gh secret set <ИМЯ>` и только в тестовом режиме провайдера. Запросам Dependabot обычные секреты недоступны, поэтому добавь те же тестовые ключи и для него: `gh secret set <ИМЯ> --app dependabot`. Иначе проверки его запросов будут падать. [Безопасное использование Actions](https://docs.github.com/en/actions/reference/security/secure-use)

## 3. Dependabot

Создай `.github/dependabot.yml` с экосистемой проекта и с Actions. `cooldown` откладывает только что вышедшие версии, а `groups` объединяет мелкие обновления в один запрос на слияние.

```yaml
version: 2
updates:
  - package-ecosystem: github-actions
    directory: /
    schedule:
      interval: weekly
    cooldown:
      default-days: 7
    commit-message:
      prefix: build
      include: scope
    groups:
      actions:
        patterns: ["*"]
  - package-ecosystem: <npm | uv | pip | gomod | cargo | docker | …>
    directory: /
    schedule:
      interval: weekly
    cooldown:
      default-days: 7
    commit-message:
      prefix: build
      include: scope
    groups:
      minor-and-patch:
        update-types: [minor, patch]
```

`commit-message` делает заголовки запросов Dependabot вида `build(deps): bump …`, чтобы они проходили проверку формата.

Как разбирать запросы Dependabot, описано в навыке [update-dependencies](../.agents/skills/update-dependencies/SKILL.md). [Настройки Dependabot](https://docs.github.com/en/code-security/dependabot/working-with-dependabot/dependabot-options-reference)

## 4. Защита `main`

Только для публичного репозитория или платного тарифа. Выполняй в конце настройки, после успешного запуска workflow. Создай ruleset. Он запрещает удаление и перезапись истории `main`, а при работе через запросы на слияние требует успешной проверки на ветке, в которую уже включены последние изменения `main`. Так два изменения, проверенные по отдельности, не сломают проект вместе:

```bash
gh api -X POST repos/{owner}/{repo}/rulesets --input - <<'EOF'
{
  "name": "main",
  "target": "branch",
  "enforcement": "active",
  "conditions": {"ref_name": {"include": ["~DEFAULT_BRANCH"], "exclude": []}},
  "rules": [
    {"type": "deletion"},
    {"type": "non_fast_forward"},
    {"type": "pull_request", "parameters": {
      "required_approving_review_count": 0,
      "dismiss_stale_reviews_on_push": false,
      "require_code_owner_review": false,
      "require_last_push_approval": false,
      "required_review_thread_resolution": false
    }},
    {"type": "required_status_checks", "parameters": {
      "strict_required_status_checks_policy": true,
      "required_status_checks": [{"context": "check"}]
    }}
  ]
}
EOF
```

Если владелец выбрал коммиты прямо в `main`, оставь только правила `deletion` и `non_fast_forward`. Проверь результат командой `gh api repos/{owner}/{repo}/rulesets`.

## 5. Работа через запросы на слияние

Агент создаёт ветку под задачу по [git.md](git.md), делает коммиты, отправляет ветку и открывает запрос на слияние с явным заголовком: `gh pr create --title "<тип(область): что сделано>" --body "<описание>"`. Не используй `--fill`: при нескольких коммитах он берёт заголовок из названия ветки. Описание простыми словами говорит, что изменилось для пользователя, как это проверено (команды и их итог, снимки экранов для интерфейса), что не проверено и где лежит план задачи. После рецензии по навыку [review](../.agents/skills/review/SKILL.md) агент включает автослияние после проверок (`gh pr merge --squash --auto`) и сообщает владельцу ссылку. Если GitHub сообщает, что ветка отстала от `main`, обнови её командой `gh pr update-branch` и дождись проверок заново. Если защиты `main` нет, автослияние недоступно: дождись проверок командой `gh pr checks --watch` и слей запрос командой `gh pr merge --squash`. Заголовок запроса оформляется по Conventional Commits, потому что при squash он становится сообщением коммита в `main`.
