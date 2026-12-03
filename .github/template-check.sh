#!/bin/sh
# Проверка самого шаблона. При настройке нового проекта этот файл удаляется.
set -eu

VERSION=$(cat .template/VERSION)

if ! grep -qE "^## Версия $VERSION " .template/CHANGELOG.md; then
  echo "В .template/CHANGELOG.md нет раздела «Версия $VERSION»."
  exit 1
fi

# Коммит, в котором появился текущий номер версии.
# До версии 2 папка шаблона называлась .bootstrap.
BASE=""
for c in $(git log --format=%H -- .template/VERSION .bootstrap/VERSION); do
  v=$(git show "$c:.template/VERSION" 2>/dev/null || git show "$c:.bootstrap/VERSION" 2>/dev/null || true)
  if [ "$v" = "$VERSION" ]; then BASE=$c; fi
done

CHANGED=$(git diff --name-only "$BASE" HEAD -- \
  AGENTS.md CLAUDE.md GEMINI.md .agents .template docs .editorconfig .gitattributes .gitignore)
if [ -n "$CHANGED" ]; then
  echo "После выпуска версии $VERSION изменились файлы, которые попадают в проекты:"
  echo "$CHANGED"
  echo "Увеличь номер в .template/VERSION и опиши версию в .template/CHANGELOG.md."
  exit 1
fi

echo "Шаблон в порядке: версия $VERSION."
