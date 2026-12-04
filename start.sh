#!/usr/bin/env bash
# Chatty Alibek: запуск всего одной командой на Mac.
#
#   bash start.sh   (или ./start.sh)
#
# 1. проверяет Docker, Flutter, Xcode и файл .env с ключом OpenAI;
# 2. запускает сервер и MongoDB в Docker и ждёт, пока API ответит;
# 3. открывает симулятор iOS и устанавливает туда приложение (`flutter run`).
#
# Остановить приложение: q. Остановить сервер: docker compose down
set -euo pipefail
cd "$(dirname "$0")"
export LANG=en_US.UTF-8 # без UTF-8 CocoaPods падает

fail() {
  echo "✗ $*" >&2
  exit 1
}

# --- Файл .env с ключом OpenAI ---
if [[ ! -f .env ]]; then
  cp .env.example .env
  fail "Создал файл .env. Откройте его (open -e .env), впишите ключ OpenAI после OPENAI_API_KEY= и запустите ещё раз."
fi
grep -qE '^OPENAI_API_KEY=.+' .env || fail "В .env нет ключа. Откройте его (open -e .env), впишите ключ OpenAI после OPENAI_API_KEY= и запустите ещё раз."

# --- Инструменты ---
command -v docker >/dev/null || fail "Не установлен Docker: https://www.docker.com/products/docker-desktop/"
docker info >/dev/null 2>&1 || fail "Docker не запущен. Откройте Docker Desktop, подождите, пока кит в строке меню перестанет двигаться, и запустите ещё раз."
command -v flutter >/dev/null || fail "Не установлен Flutter. В Терминале: brew install --cask flutter (подробнее — в README)."
xcrun simctl list devices >/dev/null 2>&1 || fail "Не установлен Xcode (или он ни разу не открывался). Поставьте его из App Store и откройте один раз (подробнее — в README)."
command -v pod >/dev/null || fail "Не установлен CocoaPods. В Терминале: brew install cocoapods"

# --- Сервер ---
echo "• Запускаю сервер и базу (в первый раз — пара минут)…"
docker compose up -d --build
echo -n "• Жду, пока API ответит"
for _ in $(seq 120); do
  if curl -fs http://localhost:8000/health >/dev/null 2>&1; then
    echo " ✓"
    break
  fi
  echo -n "."
  sleep 1
done
curl -fs http://localhost:8000/health >/dev/null 2>&1 || fail "API не запустился. Подробности: docker compose logs api"

# --- Симулятор ---
booted_iphone() {
  xcrun simctl list devices booted | grep -E "iPhone" | grep -oE '[0-9A-F]{8}-([0-9A-F]{4}-){3}[0-9A-F]{12}' | head -1 || true
}
DEVICE="$(booted_iphone)"
if [[ -z "$DEVICE" ]]; then
  echo -n "• Открываю симулятор iOS"
  open -a Simulator
  for _ in $(seq 90); do
    DEVICE="$(booted_iphone)"
    [[ -n "$DEVICE" ]] && break
    echo -n "."
    sleep 1
  done
  echo
fi
[[ -n "$DEVICE" ]] || fail "Не запущен симулятор iPhone. В приложении Simulator: File → Open Simulator → любой iPhone."

# --- Приложение ---
echo "• Собираю и ставлю Chatty Alibek на симулятор (первая сборка — несколько минут)…"
cd app
flutter pub get >/dev/null
flutter run -d "$DEVICE"
