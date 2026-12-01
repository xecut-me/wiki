#!/usr/bin/env bash
# Ortur LM2 Pro S2 / Rayforge / Ubuntu, ноутбук HP Laser.
# Без аргументов: только диагностика. Порт не открывается, G-code не отправляется.
# Изменения системы разрешены лишь отдельными флагами ниже.
set -Eeuo pipefail
umask 077

ortur_started=$SECONDS
ortur_log_dir=$(mktemp -d "/tmp/ortur-rayforge-connect-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXX")
ortur_log_file="$ortur_log_dir/execution.log"
: > "$ortur_log_file"
# umask создаёт каталог 0700 и журнал 0600. Пароли sudo читает с терминала.
exec > >(tee -a "$ortur_log_file") 2>&1
log() { printf '[%s] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"; }
finish() {
    local rc=$?
    trap - EXIT
    log "Завершено: код $rc; прошло $((SECONDS - ortur_started)) с. Журнал: $ortur_log_file"
    exit "$rc"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
log "Журнал этого запуска: $ortur_log_file"

usage() {
    cat <<'HELP'
Использование: bash ortur-rayforge-connect.sh [параметры]

Без параметров скрипт только проверяет USB, драйвер, права и Snap.
Он не открывает последовательный порт и не отправляет команды лазеру.

  --port ПУТЬ          Проверить конкретный /dev/serial/by-id/... или /dev/ttyACM0.
  --load-driver        Явно загрузить модуль cdc_acm через sudo, если не загружен.
  --grant-dialout       Явно добавить текущего пользователя в группу dialout.
  --connect-snap СЛОТ  Явно подключить rayforge:serial-port к :lasermaster
                       (также принимается snapd:lasermaster).
  --help               Показать эту справку.

Примеры отдельных действий:
  bash ortur-rayforge-connect.sh
  bash ortur-rayforge-connect.sh --load-driver
  bash ortur-rayforge-connect.sh --grant-dialout
  bash ortur-rayforge-connect.sh --connect-snap :lasermaster

Весь скрипт не нужно запускать через sudo. Изменения запросят sudo сами.
После изменения dialout выйдите из сеанса Ubuntu и войдите снова.
Журнал сохраняется автоматически в /tmp; после перезагрузки он может исчезнуть.
HELP
}
fail() { log "Ошибка: $*"; exit 2; }
has() { command -v "$1" >/dev/null 2>&1; }
# Не включаем set -x и не печатаем окружение: в них могут оказаться секреты.
run_step() {
    local label=$1 rc start=$SECONDS
    shift
    log "Этап: $label"
    if "$@"; then rc=0; else rc=$?; fi
    log "Результат: $label; код $rc; $((SECONDS - start)) с."
    return "$rc"
}

ortur_port_arg='' ortur_load=0 ortur_group=0 ortur_slot=''
while (($#)); do
    case "$1" in
        --help|-h) usage; exit 0 ;;
        --load-driver) ortur_load=1; shift ;;
        --grant-dialout) ortur_group=1; shift ;;
        --port|--connect-snap)
            (($# >= 2)) || fail "После $1 нужен аргумент."
            if [[ "$1" == --port ]]; then ortur_port_arg=$2; else ortur_slot=$2; fi
            shift 2 ;;
        *) usage; fail "Неизвестный параметр: $1" ;;
    esac
done
[[ $(uname -s) == Linux ]] || fail 'Этот скрипт рассчитан на Ubuntu/Linux.'
((EUID != 0)) || fail 'Запустите скрипт обычным пользователем, без sudo.'
[[ -z "$ortur_slot" || "$ortur_slot" == :lasermaster || "$ortur_slot" == snapd:lasermaster ]] ||
    fail 'Разрешён только известный слот :lasermaster (или snapd:lasermaster).'
if [[ -n "$ortur_port_arg" ]]; then
    case "$ortur_port_arg" in
        /dev/serial/by-id/*|/dev/ttyACM[0-9]*) ;;
        *) fail 'Укажите путь /dev/serial/by-id/... или /dev/ttyACM0.' ;;
    esac
fi
ortur_user=$(id -un)
log 'Включите питание лазера, проверьте аварийную кнопку и USB-кабель с передачей данных.'
log 'Для проверки закройте другие программы, использующие порт. Ничего не печатайте одновременно.'

if ((ortur_load)); then
    if [[ -d /sys/module/cdc_acm ]]; then
        log 'Модуль cdc_acm уже загружен.'
    else
        has sudo && has modprobe || fail 'Для загрузки нужны sudo и modprobe (пакет kmod).'
        run_step 'Загрузка cdc_acm по явному флагу' sudo -- modprobe cdc_acm
        if has udevadm; then run_step 'Ожидание узла устройства' udevadm settle --timeout=5 || true; fi
    fi
fi
if ((ortur_group)); then
    getent group dialout >/dev/null || fail 'Группа dialout отсутствует; автоматическое создание не предусмотрено.'
    if id -nG "$ortur_user" | tr ' ' '\n' | grep -qx dialout; then
        log "Пользователь $ortur_user уже записан в dialout."
    else
        has sudo && has usermod || fail 'Для изменения группы нужны sudo и usermod.'
        run_step 'Добавление текущего пользователя в dialout' sudo -- usermod -aG dialout "$ortur_user"
    fi
    log 'Новый состав групп начнёт действовать после выхода из сеанса Ubuntu и повторного входа.'
fi

if has lsusb; then
    run_step 'USB Ortur с идентификатором 303a:4003' lsusb -d 303a:4003 ||
        log 'USB 303a:4003 не найден. Проверьте питание и кабель; после переподключения повторите проверку.'
else
    log 'Команда lsusb отсутствует (пакет usbutils); этот шаг пропущен.'
fi
if [[ -d /sys/module/cdc_acm ]]; then
    log 'Драйвер cdc_acm загружен.'
elif has modinfo; then
    run_step 'Наличие модуля cdc_acm' modinfo -F filename cdc_acm || true
    log 'Для явной загрузки: bash ortur-rayforge-connect.sh --load-driver'
else
    log 'Наличие cdc_acm не подтверждено: нет загруженного модуля и команды modinfo.'
fi
run_step 'Группы текущего сеанса' id -nG

# Сначала постоянные имена by-id. Один узел ttyACM показываем только один раз.
# Идентификатор USB читается из sysfs; никакого открытия /dev/ttyACM нет.
shopt -s nullglob
declare -A ortur_seen=() ortur_matches=()
declare -a ortur_ports=()
ortur_candidates=(/dev/serial/by-id/* /dev/ttyACM*)
if [[ -n "$ortur_port_arg" ]]; then ortur_candidates+=("$ortur_port_arg"); fi
for ortur_path in "${ortur_candidates[@]}"; do
    ortur_real=$(readlink -f -- "$ortur_path" 2>/dev/null) || continue
    [[ -c "$ortur_real" && "$ortur_real" =~ ^/dev/ttyACM[0-9]+$ ]] || continue
    [[ -z "${ortur_seen[$ortur_real]:-}" ]] || continue
    ortur_seen[$ortur_real]=1
    ortur_vid='' ortur_pid=''
    ortur_sys=$(readlink -f -- "/sys/class/tty/${ortur_real##*/}/device" 2>/dev/null) || ortur_sys=''
    while [[ "$ortur_sys" == /sys/* ]]; do
        if [[ -r "$ortur_sys/idVendor" && -r "$ortur_sys/idProduct" ]]; then
            read -r ortur_vid < "$ortur_sys/idVendor"
            read -r ortur_pid < "$ortur_sys/idProduct"
            break
        fi
        ortur_sys=${ortur_sys%/*}
    done
    log "Порт: $ortur_path -> $ortur_real; USB ${ortur_vid:-?}:${ortur_pid:-?}"
    run_step 'Права узла устройства' stat -Lc '%A %U:%G' -- "$ortur_real"
    if [[ -r "$ortur_real" && -w "$ortur_real" ]]; then
        log 'Текущему процессу разрешены чтение и запись. Доступ внутри Snap проверяется отдельно.'
    else
        log 'Нет доступа на чтение/запись. Для Ubuntu проверьте dialout и повторный вход в сеанс.'
    fi
    if [[ "${ortur_vid,,}:${ortur_pid,,}" == 303a:4003 ]]; then
        ortur_ports+=("$ortur_path")
        ortur_matches[$ortur_real]=1
    fi
done

ortur_selected=''
if [[ -n "$ortur_port_arg" ]]; then
    ortur_real=$(readlink -f -- "$ortur_port_arg" 2>/dev/null) || fail 'Указанный порт не существует.'
    [[ -c "$ortur_real" && "$ortur_real" =~ ^/dev/ttyACM[0-9]+$ ]] || fail 'Указанный путь не ведёт к последовательному узлу ttyACM.'
    ortur_selected=$ortur_port_arg
    [[ -n "${ortur_matches[$ortur_real]:-}" ]] || log 'USB ID этого порта не совпадает с 303a:4003; это не подтверждённый Ortur.'
elif ((${#ortur_ports[@]} == 1)); then
    ortur_selected=${ortur_ports[0]}
elif ((${#ortur_ports[@]} > 1)); then
    log 'Найдено несколько USB-устройств с ID 303a:4003: повторите с --port и постоянным путём нужного станка. Автовыбора нет.'
else
    log 'Последовательный порт Ortur 303a:4003 не обнаружен. Проверьте питание, USB и cdc_acm.'
fi
if [[ -n "$ortur_selected" ]]; then
    log "Выбранный путь для поля Port в Rayforge: $ortur_selected"
    if has fuser; then
        run_step 'Процессы с открытым портом (без завершения процессов)' fuser -v -- "$ortur_selected" ||
            log 'fuser не сообщил доступных процессов. Без прав администратора список может быть неполным.'
    else
        log 'Проверка занятости пропущена: команда fuser отсутствует (пакет psmisc).'
    fi
fi

if has snap; then
    run_step 'Подключения Snap-пакета Rayforge' timeout 10s snap connections rayforge ||
        log 'Snap Rayforge не найден или snapd не ответил. Для другой установки Snap-шаг не нужен.'
else
    log 'Snap не установлен; проверка его интерфейсов пропущена.'
fi
# Отдельно читаем список слотов, только если ядро уже видит выбранный порт.
ortur_snap='' ortur_snap_ok=0
if [[ -n "$ortur_selected" ]] && has snap; then
    if ortur_snap=$(timeout 10s snap connections --all 2>&1); then
        ortur_snap_ok=1
        log 'Найденные интерфейсы serial-port у Snap:'
        awk 'NR == 1 || $1 == "serial-port"' <<< "$ortur_snap"
        if ! awk '$1 == "serial-port" && $3 != "-" { found=1 } END { exit !found }' <<< "$ortur_snap"; then
            log 'Узел Linux есть, но serial-port slots у Snap не найдены.'
            log 'На HP Laser помогло включение USB hotplug. Это общесистемная экспериментальная настройка Snap; скрипт её не меняет.'
            log 'При необходимости выполните вручную: sudo snap set system experimental.hotplug=true'
            log 'Затем переподключите USB лазера и проверьте: snap interface serial-port'
            log 'Если слот всё ещё не появился, закройте Rayforge; следующий ручной шаг: sudo systemctl restart snapd'
            log 'Перезапуск затронет общий сервис Snap. После него снова переподключите USB и проверьте список слотов.'
        fi
    else
        log "$ortur_snap"
        log 'Список слотов Snap не прочитан; изменение интерфейса не будет выполняться.'
    fi
fi
if [[ -n "$ortur_slot" ]]; then
    if ((${#ortur_ports[@]} > 1)); then
        fail 'Snap не изменён: несколько USB-устройств имеют ID 303a:4003, а соответствие порта слоту :lasermaster не подтверждено. Проверьте соответствие и настройте соединение вручную либо оставьте один такой прибор при первой настройке.'
    fi
    has snap && has sudo || fail 'Для подключения интерфейса нужны snap и sudo.'
    [[ -n "$ortur_selected" ]] || fail 'Сначала требуется однозначно выбранный порт Ortur (при необходимости --port).'
    ortur_real=$(readlink -f -- "$ortur_selected")
    [[ -n "${ortur_matches[$ortur_real]:-}" ]] || fail 'Выбранный порт не подтверждён как USB 303a:4003; Snap не изменён.'
    # Не создаём слот и не включаем экспериментальные настройки snapd.
    # Имя ранее наблюдалось на HP Laser, но каждый раз проверяем его наличие.
    ((ortur_snap_ok)) || fail 'Не удалось прочитать список Snap-интерфейсов.'
    awk '$1 == "serial-port" && $2 == "rayforge:serial-port" { found=1 } END { exit !found }' <<< "$ortur_snap" ||
        fail 'У Rayforge не найден plug serial-port; автоматические изменения не выполнены.'
    awk '$1 == "serial-port" && ($3 == ":lasermaster" || $3 == "snapd:lasermaster") { found=1 } END { exit !found }' <<< "$ortur_snap" ||
        fail 'Слот :lasermaster не обнаружен. Проверьте snap connections --all; другой слот не выбирается автоматически.'
    run_step 'Подключение выбранного Snap-интерфейса по явному флагу' sudo -- snap connect rayforge:serial-port "$ortur_slot"
    run_step 'Проверка подключения Snap после изменения' timeout 10s snap connections rayforge
fi
log 'В Rayforge: GRBL Serial, 115200 бод. Предпочтителен постоянный путь /dev/serial/by-id/… .'
log 'Maximum Power в профиле 1000 должен совпадать с GRBL $30. Этот скрипт настройки GRBL не читает и не меняет.'
log 'После изменения прав/интерфейса перезапустите Rayforge; после dialout сначала заново войдите в сеанс Ubuntu.'
log 'Это диагностика соединения, не разрешение на работу лазера: защиту, фокус и свободную рабочую зону проверяют отдельно.'
