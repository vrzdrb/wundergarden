#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
export PATH="/usr/local/sbin:/usr/sbin:/sbin:$PATH"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

CONFIG_ROOT="/opt/homeserver"
DATA_DIR="$CONFIG_ROOT/data"
BACKUP_DIR="$CONFIG_ROOT/backups"
ENV_FILE="$CONFIG_ROOT/.env"
COMPOSE_FILE="$CONFIG_ROOT/docker-compose.yml"

log()  { printf '\033[1;32m[OK]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!!]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[ОШИБКА]\033[0m %s\n' "$*" >&2; exit 1; }
ask() { local prompt="$1" default="${2:-}" ans
    if [[ -n "$default" ]]; then read -rp "$prompt [$default]: " ans || true; echo "${ans:-$default}"
    else read -rp "$prompt: " ans || true; echo "$ans"; fi; }
ask_yn() { local ans; read -rp "$1 [Y/n]: " ans || true; [[ "${ans:-y}" =~ ^[Yy](es)?$ ]]; }
gen_pass() { openssl rand -base64 32 | tr -dc 'a-zA-Z0-9' | head -c 24; }
skip() { printf '%s\n' "$*"; }

c_mag=$'\033[1;38;5;213m'
c_num=$'\033[1;38;5;213m'
c_txt=$'\033[96m'
c_dim=$'\033[2m'
c_off=$'\033[0m'

require_cmd() {
    local cmd="$1" pkg="${2:-$1}"
    if ! command -v "$cmd" >/dev/null 2>&1; then
        warn "$cmd не найден — устанавливаю $pkg..."
        apt-get update -qq && apt-get install -y -qq "$pkg"
    fi
}

banner() {
    if [[ "${COLUMNS:-80}" -lt 80 ]]; then
        printf '%s  W U N D E R G A R D E N%s\n' "$c_mag" "$c_off"
        return 0
    fi
    cat <<BAN
${c_mag}
                       ▄▄                                  ▄▄
                       ██                                  ██
██   ██ ██ ██ ████▄ ▄████ ▄█▀█▄ ████▄ ▄████  ▀▀█▄ ████▄ ▄████ ▄█▀█▄ ████▄
██ █ ██ ██ ██ ██ ██ ██ ██ ██▄█▀ ██ ▀▀ ██ ██ ▄█▀██ ██ ▀▀ ██ ██ ██▄█▀ ██ ██
 ██▀██  ▀██▀█ ██ ██ ▀████ ▀█▄▄▄ ██    ▀████ ▀█▄██ ██    ▀████ ▀█▄▄▄ ██ ██
                                         ██
                                       ▀▀▀${c_off}
BAN
}

LANG_UI="${LANG_UI:-ru}"
_t() {
    if [[ "${LANG_UI:-ru}" == "en" ]]; then
        case "$1" in
            MHDR) echo "-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-" ;;
            M01) echo "Server setup" ;;
            M02) echo "Docker" ;;
            M03) echo "nginx and certificates" ;;
            M04) echo "Netdata" ;;
            M05) echo "Gitea" ;;
            M06) echo "Jitsi Meet" ;;
            M07) echo "CouchDB" ;;
            M08) echo "Radicale" ;;
            M09) echo "SFTPGo" ;;
            M10) echo "Syncthing" ;;
            M11) echo "Matrix" ;;
            M12) echo "Luanti" ;;
            M13) echo "SearXNG" ;;
            M14) echo "Excalidraw" ;;
            M15) echo "Etherpad" ;;
            M16) echo "Mumble" ;;
            M17) echo "ClassQuiz" ;;
            M18) echo "LimeSurvey" ;;
            M19) echo "Language" ;;
            MQ)   echo "  ${c_num}0.${c_off} ${c_txt}Exit${c_off}" ;;
            MFTR) echo "-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-" ;;
            SRV00) echo "System update" ;;
            SRV01) echo "Timezone" ;;
            SRV02) echo "Password policy" ;;
            SRV03) echo "Create user" ;;
            SRV04) echo "SSH settings" ;;
            SRV05) echo "UFW settings" ;;
            SRV06) echo "Fail2ban" ;;
            SRV07) echo "BBR, IPv6, DNS settings" ;;
            SRV08) echo "Swap" ;;
            SRV09) echo "Sudo logging" ;;
            SRV10) echo "Root mail" ;;
            SRV11) echo "Shell history" ;;
            SRV12) echo "Unattended upgrades" ;;
            SRV13) echo "Scheduled reboot" ;;
            SRV14) echo "VPS diagnostics" ;;
            PROMPT_SETTINGS) echo "Number: " ;;
        esac
        return
    fi
    case "$1" in
        MHDR) echo "-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-" ;;
        M01) echo "Настройка сервера" ;;
        M02) echo "Docker" ;;
        M03) echo "nginx и сертификаты" ;;
        M04) echo "Netdata" ;;
        M05) echo "Gitea" ;;
        M06) echo "Jitsi Meet" ;;
        M07) echo "CouchDB" ;;
        M08) echo "Radicale" ;;
        M09) echo "SFTPGo" ;;
        M10) echo "Syncthing" ;;
        M11) echo "Matrix" ;;
        M12) echo "Luanti" ;;
        M13) echo "SearXNG" ;;
        M14) echo "Excalidraw" ;;
        M15) echo "Etherpad" ;;
        M16) echo "Mumble" ;;
        M17) echo "ClassQuiz" ;;
        M18) echo "LimeSurvey" ;;
        M19) echo "Язык" ;;
        MQ)   echo "  ${c_num}0.${c_off} ${c_txt}Выход${c_off}" ;;
        MFTR) echo "-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-" ;;
        SRV00) echo "Обновление системы" ;;
        SRV01) echo "Часовой пояс" ;;
        SRV02) echo "Политика паролей" ;;
        SRV03) echo "Создание пользователя" ;;
        SRV04) echo "Настройки SSH" ;;
        SRV05) echo "Настройки UFW" ;;
        SRV06) echo "Fail2ban" ;;
        SRV07) echo "Настройки BBR, IPv6, DNS" ;;
        SRV08) echo "Swap" ;;
        SRV09) echo "Логирование sudo" ;;
        SRV10) echo "Почта root" ;;
        SRV11) echo "История shell" ;;
        SRV12) echo "Unattended upgrades" ;;
        SRV13) echo "Перезагрузка по расписанию" ;;
        SRV14) echo "Диагностика VPS" ;;
        PROMPT_SETTINGS) echo "Номер: " ;;
    esac
}

lang_menu() {
    clear
    echo "${c_txt}Язык интерфейса:${c_off}"
    echo "${c_txt} 1. Русский${c_off}"
    echo "${c_txt} 2. English${c_off}"
    local c; read -rp "1/2: " c || true
    case "$c" in 2) LANG_UI="en" ;; *) LANG_UI="ru" ;; esac
    [[ -f "$ENV_FILE" ]] && update_env LANG_UI "$LANG_UI"
    log "Язык изменён"
}

onoff() { [[ "$1" == "true" ]] && echo "вкл" || echo "выкл"; }
load_env() { set -a; source "$ENV_FILE"; set +a; }
has_forbidden() { printf '%s' "$1" | grep -q "[\"'|\$\\&]"; }
update_env() {
    if has_forbidden "$2"; then
        die "update_env: небезопасное значение для $1"
    fi
    if grep -q "^$1=" "$ENV_FILE" 2>/dev/null; then
        sed -i "s|^$1=.*|$1='$2'|" "$ENV_FILE"
    else printf "%s='%s'\n" "$1" "$2" >> "$ENV_FILE"; fi;
}
trap 'die "сбой на строке $LINENO"' ERR

print_menu() {
    clear
    banner
    local docker_status="не установлен"
    docker compose version >/dev/null 2>&1 && docker_status="установлен"
    cat <<MENU
${c_mag}$(_t MHDR)${c_off}
  ${c_num}1.${c_off} ${c_txt}$(_t M01)${c_off}
  ${c_num}2.${c_off} ${c_txt}$(_t M02): $docker_status${c_off}
  ${c_num}3.${c_off} ${c_txt}$(_t M03)${c_off}
  ${c_num}4.${c_off} ${c_txt}$(_t M04)${c_off}
  ${c_num}5.${c_off} ${c_txt}$(_t M05)${c_off}
  ${c_num}6.${c_off} ${c_txt}$(_t M06)${c_off}
  ${c_num}7.${c_off} ${c_txt}$(_t M07)${c_off}
  ${c_num}8.${c_off} ${c_txt}$(_t M08)${c_off}
  ${c_num}9.${c_off} ${c_txt}$(_t M09)${c_off}
 ${c_num}10.${c_off} ${c_txt}$(_t M10)${c_off}
 ${c_num}11.${c_off} ${c_txt}$(_t M11)${c_off}
 ${c_num}12.${c_off} ${c_txt}$(_t M12)${c_off}
 ${c_num}13.${c_off} ${c_txt}$(_t M13)${c_off}
 ${c_num}14.${c_off} ${c_txt}$(_t M14)${c_off}
 ${c_num}15.${c_off} ${c_txt}$(_t M15)${c_off}
 ${c_num}16.${c_off} ${c_txt}$(_t M16)${c_off}
 ${c_num}17.${c_off} ${c_txt}$(_t M17)${c_off}
 ${c_num}18.${c_off} ${c_txt}$(_t M18)${c_off}
 ${c_num}19.${c_off} ${c_txt}$(_t M19)${c_off}
${c_txt}$(_t MQ)${c_off}
${c_mag}$(_t MFTR)${c_off}
MENU
}

preflight() {
    if [[ $EUID -ne 0 ]]; then
        die "запустите от root: sudo bash $0"
    fi
    [[ ${BASH_VERSINFO[0]:-0} -ge 4 ]] || die "нужен bash >= 4"
    command -v systemctl >/dev/null 2>&1 || die "нужен systemd"
    [[ -r /etc/os-release ]] || die "не найден /etc/os-release"
    local os_id os_like
    os_id="$(. /etc/os-release && echo "$ID")"
    os_like="$(. /etc/os-release && echo "${ID_LIKE:-}")"
    case " $os_id $os_like " in
        *" debian "*|*" ubuntu "*) ;;
        *) die "поддерживаются Debian/Ubuntu" ;;
    esac
    require_cmd curl curl
    require_cmd openssl openssl
}
preflight

cd "$CONFIG_ROOT" 2>/dev/null || { mkdir -p "$CONFIG_ROOT"; cd "$CONFIG_ROOT"; }

# ---------- general helpers ----------
get_default_external_iface() {
    ip route show default 2>/dev/null | awk 'NR==1 {print $5; exit}' || true
}

is_reserved_ipv4_cidr() {
    case "$1" in
        0.0.0.0/8|10.0.0.0/8|100.64.0.0/10|127.0.0.0/8|169.254.0.0/16|172.16.0.0/12|192.0.0.0/24|192.168.0.0/16|198.18.0.0/15|224.0.0.0/4|240.0.0.0/4)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

ipset_has_reserved_ranges() {
    local set_name="$1"
    ipset save "$set_name" 2>/dev/null | grep -Eq '(^|[[:space:]])(0\.0\.0\.0/8|10\.0\.0\.0/8|127\.0\.0\.0/8|169\.254\.0\.0/16|172\.16\.0\.0/12|192\.168\.0\.0/16|198\.18\.0\.0/15)([[:space:]]|$)'
}

ensure_iptables_drop_rule() {
    local set_name="$1"
    local chain="${2:-INPUT}"
    local iface="${3:-}"
    local rule=( -m set --match-set "$set_name" src -j DROP )

    if [[ -n "$iface" ]]; then
        rule=( -i "$iface" "${rule[@]}" )
    fi

    if ! iptables -C "$chain" "${rule[@]}" 2>/dev/null; then
        iptables -I "$chain" 1 "${rule[@]}" 2>/dev/null || true
    fi
}

install_cron_entry() {
    local schedule="$1"
    local command="$2"
    if ! crontab -l 2>/dev/null | grep -qF "$command"; then
        (crontab -l 2>/dev/null; echo "${schedule} ${command}") | crontab -
    fi
}

import_ipset_from_file() {
    local set_name="$1"
    local file="$2"

    ipset create "${set_name}_tmp" hash:net 2>/dev/null || true

    while IFS= read -r cidr; do
        [[ -z "$cidr" || "$cidr" =~ ^# ]] && continue
        [[ "$cidr" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+$ ]] || continue
        is_reserved_ipv4_cidr "$cidr" && continue
        ipset add "${set_name}_tmp" "$cidr" 2>/dev/null || true
    done < "$file"

    if ipset_has_reserved_ranges "${set_name}_tmp"; then
        warn "$set_name содержит частные/резервные CIDR — импорт отменён"
        ipset destroy "${set_name}_tmp" 2>/dev/null || true
        return 1
    fi

    ipset create "$set_name" hash:net 2>/dev/null || true
    ipset swap "${set_name}_tmp" "$set_name" 2>/dev/null || true
    ipset destroy "${set_name}_tmp" 2>/dev/null || true
    return 0
}

# ---------- server section ----------

system_update() {
    clear
    echo "${c_mag}=== Обновление системы ===${c_off}"
    echo "${c_txt}Обновление списка пакетов...${c_off}"
    apt update -y && log "apt update выполнен"
    echo "${c_txt}Обновление пакетов...${c_off}"
    apt upgrade -y && log "apt upgrade выполнен"
    echo "${c_txt}Установка базовых утилит и сервисов безопасности...${c_off}"
    apt install -y mc sudo htop cron ipset ufw fail2ban chkrootkit rkhunter && log "Установлены: mc, htop, cron, ipset, ufw, fail2ban, chkrootkit, rkhunter"
    echo "${c_txt}Удаление ненужных пакетов...${c_off}"
    apt autoremove -y && log "apt autoremove выполнен"
    echo "${c_txt}Очистка кэша...${c_off}"
    apt autoclean -y && log "apt autoclean выполнен"
    log "Обновление системы завершено"
    read -rp "Enter — продолжить " _ || true
}

setup_timezone() {
    clear
    echo "${c_mag}=== Часовой пояс ===${c_off}"
    local current_tz
    current_tz=$(timedatectl show --property=Timezone --value 2>/dev/null || echo '?')
    echo "${c_txt}Текущий: $current_tz${c_off}"
    echo ""
    echo "${c_txt}Популярные часовые пояса:${c_off}"
    echo "${c_txt}  Europe/Moscow       — Москва${c_off}"
    echo "${c_txt}  Europe/Kyiv         — Киев${c_off}"
    echo "${c_txt}  Europe/Minsk        — Минск${c_off}"
    echo "${c_txt}  Asia/Yekaterinburg  — Екатеринбург${c_off}"
    echo "${c_txt}  Asia/Novosibirsk    — Новосибирск${c_off}"
    echo "${c_txt}  Asia/Vladivostok    — Владивосток${c_off}"
    echo "${c_txt}  Asia/Almaty         — Алматы${c_off}"
    echo "${c_txt}  Asia/Tashkent       — Ташкент${c_off}"
    echo "${c_txt}  Europe/Berlin       — Берлин${c_off}"
    echo "${c_txt}  UTC                 — Всемирное координированное время${c_off}"
    echo ""
    local new_tz; new_tz=$(ask "Новый часовой пояс" "$current_tz")
    timedatectl set-timezone "$new_tz" && log "Установлено: $new_tz"
    read -rp "Enter — продолжить " _ || true
}

configure_password_policy() {
    clear
    echo "${c_mag}=== Политика паролей ===${c_off}"
    require_cmd pam-auth-update libpam-pwquality

    local status="выключена"
    if grep -q "pam_pwquality.so" /etc/pam.d/common-password 2>/dev/null; then
        status="включена"
    fi
    echo "${c_txt}Статус: $status${c_off}"
    echo ""
    echo "${c_txt}1. Настроить${c_off}"
    echo "${c_txt}0. Назад${c_off}"
    read -rp "Номер: " c || true
    case "$c" in
        1)
            apt-get install -y libpam-pwquality
            local pam_file="/etc/pam.d/common-password"
            sed -i '/pam_pwquality.so/d' "$pam_file"
            echo 'password requisite pam_pwquality.so retry=3 minlen=12 ucredit=-1 lcredit=-1 dcredit=-1 ocredit=-1 enforce_for_root' >> "$pam_file"
            cat > /etc/security/pwquality.conf <<'EOF'
# Минимальная длина пароля
minlen = 12
# Требовать хотя бы одну заглавную букву
ucredit = -1
# Требовать хотя бы одну строчную букву
lcredit = -1
# Требовать хотя бы одну цифру
dcredit = -1
# Требовать хотя бы один специальный символ
ocredit = -1
EOF
            pam-auth-update --force
            log "Политика паролей настроена и активирована"
            log "Требования: мин. 12 символов, заглавная, строчная, цифра, спецсимвол"
            read -rp "Enter — продолжить " _ || true ;;
        0) return 0 ;;
    esac
}

create_user() {
    clear
    echo "${c_mag}=== Создание пользователя ===${c_off}"
    local username; username=$(ask "Имя пользователя" "")
    [[ -z "$username" ]] && return 0
    if id "$username" >/dev/null 2>&1; then
        warn "пользователь $username уже существует"
        read -rp "Нажмите Enter для продолжения " _ || true
    else
        useradd -m -s /bin/bash "$username"
        echo "${c_txt}Задайте пароль для пользователя $username:${c_off}"
        if passwd "$username"; then
            usermod -aG sudo "$username"
            log "Пользователь $username создан и добавлен в группу sudo"
        else
            warn "Ошибка установки пароля"
            read -rp "Нажмите Enter для продолжения " _ || true
        fi
    fi
    read -rp "Enter — продолжить " _ || true
}

get_ssh_port() {
    grep "^Port " /etc/ssh/sshd_config.d/99-homeserver.conf 2>/dev/null | awk '{print $2}' || \
    grep "^Port " /etc/ssh/sshd_config 2>/dev/null | awk '{print $2}' || echo "22"
}

ensure_sshd_fragment() {
    mkdir -p /etc/ssh/sshd_config.d
    touch /etc/ssh/sshd_config.d/99-homeserver.conf
}

set_sshd_option() {
    local key="$1"
    local value="$2"
    local cfg="/etc/ssh/sshd_config.d/99-homeserver.conf"
    ensure_sshd_fragment

    if grep -Eq "^${key}[[:space:]]+" "$cfg" 2>/dev/null; then
        sed -i -E "s|^${key}[[:space:]].*|${key} ${value}|" "$cfg"
    else
        printf '%s %s\n' "$key" "$value" >> "$cfg"
    fi
}

reload_sshd_safe() {
    if sshd -t 2>/dev/null; then
        systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || true
        return 0
    fi
    warn "Ошибка в конфигурации SSH"
    return 1
}

ssh_settings_menu() {
    local SSHD_CONFIG="/etc/ssh/sshd_config"
    local SSH_CONFIG="/etc/ssh/ssh_config"

    if [[ ! -f /etc/ssh/sshd_config.backup_wundergarden ]]; then
        cp "$SSHD_CONFIG" /etc/ssh/sshd_config.backup_wundergarden
        log "Создан бэкап: /etc/ssh/sshd_config.backup_wundergarden"
    fi

    for f in /etc/ssh/sshd_config.d/*-billpanel.conf /etc/ssh/sshd_config.d/50-cloud-init.conf; do
        [[ -f "$f" ]] && rm -f "$f" && log "Удалён конфликтующий файл: $f"
    done

    if [[ -f "$SSHD_CONFIG" ]]; then
        sed -i 's/^PermitRootLogin/#PermitRootLogin/' "$SSHD_CONFIG"
        sed -i 's/^PasswordAuthentication/#PasswordAuthentication/' "$SSHD_CONFIG"
        if grep -q '^X11Forwarding' "$SSHD_CONFIG"; then
            sed -i 's/^X11Forwarding.*/X11Forwarding no/' "$SSHD_CONFIG"
        else
            echo "X11Forwarding no" >> "$SSHD_CONFIG"
        fi
        if grep -q '^GSSAPIAuthentication' "$SSHD_CONFIG"; then
            sed -i 's/^GSSAPIAuthentication.*/GSSAPIAuthentication no/' "$SSHD_CONFIG"
        else
            echo "GSSAPIAuthentication no" >> "$SSHD_CONFIG"
        fi
    fi

    if [[ -f "$SSH_CONFIG" ]]; then
        if grep -q '^GSSAPIAuthentication' "$SSH_CONFIG"; then
            sed -i 's/^GSSAPIAuthentication.*/GSSAPIAuthentication no/' "$SSH_CONFIG"
        else
            echo "GSSAPIAuthentication no" >> "$SSH_CONFIG"
        fi
    fi

    if [[ -f "$SSHD_CONFIG" ]] && ! grep -q '^Include /etc/ssh/sshd_config.d' "$SSHD_CONFIG"; then
        local temp_file; temp_file=$(mktemp)
        awk '
            /^#/ { print; next }
            !printed { print "Include /etc/ssh/sshd_config.d/*.conf"; print ""; printed=1 }
            { print }
        ' "$SSHD_CONFIG" > "$temp_file"
        mv "$temp_file" "$SSHD_CONFIG"
        log "Добавлена директива Include в sshd_config"
    fi

    while true; do
        clear
        local port root_login pass_auth
        port=$(get_ssh_port)
        root_login=$(grep '^PermitRootLogin' /etc/ssh/sshd_config.d/99-homeserver.conf 2>/dev/null | awk '{print $2}' || echo "prohibit-password")
        pass_auth=$(grep '^PasswordAuthentication' /etc/ssh/sshd_config.d/99-homeserver.conf 2>/dev/null | awk '{print $2}' || echo "yes")

        echo "${c_mag}=== Настройки SSH ===${c_off}"
        echo "${c_txt}Порт: $port${c_off}"
        echo "${c_txt}Вход root: $root_login${c_off}"
        echo "${c_txt}Вход по паролю: $pass_auth${c_off}"
        echo ""
        echo "${c_txt}1. Изменить SSH-порт${c_off}"
        echo "${c_txt}2. Добавить SSH-ключ${c_off}"
        echo "${c_txt}3. Вход по паролю: $pass_auth${c_off}"
        echo "${c_txt}4. Вход root: $root_login${c_off}"
        echo "${c_txt}5. Проверить и исправить права на ключи${c_off}"
        echo "${c_txt}0. Назад${c_off}"
        read -rp "Номер: " c || true

        case "$c" in
            1)
                require_cmd ufw ufw
                local new_port; new_port=$(ask "Новый SSH-порт" "$port")
                [[ "$new_port" =~ ^[0-9]+$ && "$new_port" -ge 1 && "$new_port" -le 65535 ]] || { warn "некорректный порт"; continue; }

                ufw allow "$new_port/tcp" comment 'SSH' >/dev/null 2>&1 && log "UFW: порт $new_port/tcp открыт" || warn "Ошибка UFW"
                ufw reload >/dev/null 2>&1 && log "UFW перезапущен" || warn "Ошибка перезапуска UFW"
                set_sshd_option "Port" "$new_port"
                if reload_sshd_safe; then log "SSH перезапущен, порт: $new_port"; else warn "Ошибка перезапуска SSH"; fi
                read -rp "Enter — продолжить " _ || true ;;

            2)
                local username; username=$(ask "Имя пользователя" "")
                [[ -n "$username" ]] || continue
                id "$username" >/dev/null 2>&1 || { warn "пользователь не найден"; continue; }
                local user_home; user_home=$(getent passwd "$username" | cut -d: -f6)
                mkdir -p "$user_home/.ssh"
                chmod 700 "$user_home/.ssh"
                touch "$user_home/.ssh/authorized_keys"
                chmod 600 "$user_home/.ssh/authorized_keys"
                chown -R "$username:$username" "$user_home/.ssh"
                log "Создана директория $user_home/.ssh с правильными правами"

                local cfg="/etc/ssh/sshd_config.d/99-homeserver.conf"
                ensure_sshd_fragment
                if ! grep -q '^PubkeyAuthentication' "$cfg" 2>/dev/null; then
                    echo "PubkeyAuthentication yes" >> "$cfg"
                fi
                if reload_sshd_safe; then log "SSH перезапущен, аутентификация по ключу включена"; else warn "Ошибка перезапуска SSH"; fi

                local ip; ip="$(curl -fsS --max-time 5 ifconfig.me 2>/dev/null || echo '<IP>')"
                local ssh_port; ssh_port=$(get_ssh_port)
                echo "${c_mag}=======================================================================================${c_off}"
                echo "${c_mag}Создайте ключ на своём компьютере:${c_off}"
                echo "${c_txt}ssh-keygen -t ed25519${c_off}"
                echo ""
                echo "${c_mag}Загрузите ключ на сервер (Linux):${c_off}"
                echo "${c_txt}ssh-copy-id -i ~/.ssh/имяключа.pub -p $ssh_port $username@$ip${c_off}"
                echo ""
                echo "${c_mag}Команда для Windows (PowerShell):${c_off}"
                echo "${c_txt}type \$env:USERPROFILE\\.ssh\\имяключа.pub | ssh -p $ssh_port $username@$ip \"cat >> ~/.ssh/authorized_keys\"${c_off}"
                echo ""
                echo "${c_mag}Проверьте вход ключом:${c_off}"
                echo "${c_txt}ssh -i ~/.ssh/имяключа -p $ssh_port $username@$ip${c_off}"
                echo ""
                echo "${c_mag}ВАЖНО: После успешного входа ключом вернитесь в меню и выберите${c_off}"
                echo "${c_mag}пункт 3 'Вход по паролю' для отключения входа по паролю.${c_off}"
                echo "${c_mag}=======================================================================================${c_off}"
                read -rp "Enter — продолжить " _ || true ;;

            3)
                local cfg="/etc/ssh/sshd_config.d/99-homeserver.conf"
                ensure_sshd_fragment
                local new_pass_auth; new_pass_auth="$( [[ "$pass_auth" == "yes" ]] && echo no || echo yes )"
                set_sshd_option "PasswordAuthentication" "$new_pass_auth"
                if reload_sshd_safe; then log "Вход по паролю $( [[ "$new_pass_auth" == "no" ]] && echo 'отключён' || echo 'включён' ), SSH перезапущен"; else warn "Ошибка перезапуска SSH"; fi
                read -rp "Enter — продолжить " _ || true ;;

            4)
                local cfg="/etc/ssh/sshd_config.d/99-homeserver.conf"
                ensure_sshd_fragment
                echo "${c_txt}1. yes — разрешён${c_off}"
                echo "${c_txt}2. no — запрещён${c_off}"
                echo "${c_txt}3. prohibit-password — только по ключу${c_off}"
                local choice; choice=$(ask "Выберите" "3")
                case "$choice" in
                    1) new_val="yes" ;;
                    2) new_val="no" ;;
                    *) new_val="prohibit-password" ;;
                esac
                set_sshd_option "PermitRootLogin" "$new_val"
                if reload_sshd_safe; then log "PermitRootLogin установлен в $new_val, SSH перезапущен"; else warn "Ошибка перезапуска SSH"; fi
                read -rp "Enter — продолжить " _ || true ;;

            5)
                echo "${c_mag}=== Проверка и исправление прав на SSH-ключи ===${c_off}"
                echo ""
                local users; users=$(awk -F: '$3 >= 1000 && $3 < 65000 {print $1":"$6}' /etc/passwd)
                if [[ -z "$users" ]]; then
                    warn "Не найдено пользователей с UID >= 1000"
                    read -rp "Enter — продолжить " _ || true
                    continue
                fi

                local fixed_count=0
                while IFS=: read -r username user_home; do
                    echo "${c_txt}Проверка пользователя: $username${c_off}"
                    if [[ ! -d "$user_home/.ssh" ]]; then
                        echo "  ${c_txt}⚠ Директория .ssh отсутствует${c_off}"
                        continue
                    fi

                    local ssh_perms; ssh_perms=$(stat -c "%a" "$user_home/.ssh" 2>/dev/null)
                    if [[ "$ssh_perms" != "700" ]]; then
                        echo "  ${c_txt}⚠ Неправильные права на .ssh: $ssh_perms (должно быть 700)${c_off}"
                        chmod 700 "$user_home/.ssh"
                        echo "  ${c_txt}✓ Исправлено на 700${c_off}"
                        fixed_count=$((fixed_count + 1))
                    else
                        echo "  ${c_txt}✓ Права на .ssh корректны (700)${c_off}"
                    fi

                    local ssh_owner; ssh_owner=$(stat -c "%U:%G" "$user_home/.ssh" 2>/dev/null)
                    if [[ "$ssh_owner" != "$username:$username" ]]; then
                        echo "  ${c_txt}⚠ Неправильный владелец .ssh: $ssh_owner (должно быть $username:$username)${c_off}"
                        chown -R "$username:$username" "$user_home/.ssh"
                        echo "  ${c_txt}✓ Владелец исправлен${c_off}"
                        fixed_count=$((fixed_count + 1))
                    else
                        echo "  ${c_txt}✓ Владелец .ssh корректен${c_off}"
                    fi

                    if [[ -f "$user_home/.ssh/authorized_keys" ]]; then
                        local key_perms; key_perms=$(stat -c "%a" "$user_home/.ssh/authorized_keys" 2>/dev/null)
                        if [[ "$key_perms" != "600" ]]; then
                            echo "  ${c_txt}⚠ Неправильные права на authorized_keys: $key_perms (должно быть 600)${c_off}"
                            chmod 600 "$user_home/.ssh/authorized_keys"
                            echo "  ${c_txt}✓ Исправлено на 600${c_off}"
                            fixed_count=$((fixed_count + 1))
                        else
                            echo "  ${c_txt}✓ Права на authorized_keys корректны (600)${c_off}"
                        fi

                        local key_owner; key_owner=$(stat -c "%U:%G" "$user_home/.ssh/authorized_keys" 2>/dev/null)
                        if [[ "$key_owner" != "$username:$username" ]]; then
                            echo "  ${c_txt}⚠ Неправильный владелец authorized_keys: $key_owner${c_off}"
                            chown "$username:$username" "$user_home/.ssh/authorized_keys"
                            echo "  ${c_txt}✓ Владелец исправлен${c_off}"
                            fixed_count=$((fixed_count + 1))
                        else
                            echo "  ${c_txt}✓ Владелец authorized_keys корректен${c_off}"
                        fi

                        local key_count; key_count=$(wc -l < "$user_home/.ssh/authorized_keys" 2>/dev/null | tr -d ' ')
                        echo "  ${c_txt}ℹ Количество ключей: $key_count${c_off}"
                    else
                        echo "  ${c_txt}⚠ Файл authorized_keys отсутствует${c_off}"
                    fi

                    echo ""
                done <<< "$users"

                if [[ $fixed_count -gt 0 ]]; then
                    log "Исправлено проблем: $fixed_count"
                    log "Перезапустите SSH для применения изменений"
                else
                    log "Все права на SSH-ключи корректны"
                fi
                read -rp "Enter — продолжить " _ || true ;;

            0) return 0 ;;
            *) warn "нет такого пункта" ;;
        esac
    done
}

change_ssh_port_direct() {
    clear
    require_cmd ufw ufw
    local port; port=$(get_ssh_port)
    echo "${c_mag}=== Изменить SSH-порт ===${c_off}"
    echo "${c_txt}Текущий порт: $port${c_off}"
    local new_port; new_port=$(ask "Новый SSH-порт" "$port")
    [[ "$new_port" =~ ^[0-9]+$ && "$new_port" -ge 1 && "$new_port" -le 65535 ]] || { warn "некорректный порт"; return; }

    ufw allow "$new_port/tcp" comment 'SSH' >/dev/null 2>&1 && log "UFW: порт $new_port/tcp открыт" || warn "Ошибка UFW"
    ufw reload >/dev/null 2>&1 && log "UFW перезапущен" || warn "Ошибка перезапуска UFW"
    set_sshd_option "Port" "$new_port"
    if reload_sshd_safe; then log "SSH перезапущен, порт: $new_port"; else warn "Ошибка перезапуска SSH"; fi
    read -rp "Enter — продолжить " _ || true
}

ufw_settings_menu() {
    require_cmd ufw ufw
    while true; do
        clear
        local status; status=$(ufw status | head -1 | awk '{print $2}')
        local port; port=$(get_ssh_port)
        local abuse_status="выкл"; [[ -f /opt/homeserver/abuse-block.sh ]] && abuse_status="вкл"
        local rkn_status="выкл"; [[ -f "$CONFIG_ROOT/rkn-block.sh" ]] && rkn_status="вкл"

        echo "${c_mag}=== Настройки UFW ===${c_off}"
        echo "${c_txt}Статус: $status${c_off}"
        echo "${c_txt}SSH-порт: $port${c_off}"
        echo "${c_txt}Блокировка ботов: $abuse_status${c_off}"
        echo "${c_txt}Блокировка РКН: $rkn_status${c_off}"
        echo ""
        echo "${c_txt}1. Включить/отключить UFW${c_off}"
        echo "${c_txt}2. Изменить SSH-порт${c_off}"
        echo "${c_txt}3. Блокировка ботов${c_off}"
        echo "${c_txt}4. Блокировка РКН${c_off}"
        echo "${c_txt}0. Назад${c_off}"
        read -rp "Номер: " c || true

        case "$c" in
            1)
                if ufw status | grep -q "Status: active"; then
                    ufw disable && log "UFW отключён"
                else
                    ufw --force enable && log "UFW включён"
                fi
                read -rp "Enter — продолжить " _ || true ;;
            2) change_ssh_port_direct ;;
            3) abuse_block_setup || true ;;
            4) block_rkn || true ;;
            0) return 0 ;;
            *) warn "нет такого пункта" ;;
        esac
    done
}

abuse_block_setup() {
    clear
    require_cmd ipset ipset
    local script=/opt/homeserver/abuse-block.sh
    local cron=/etc/cron.d/homeserver-abuse

    if [[ -f "$script" ]]; then
        echo "${c_mag}=== Блокировка ботов ===${c_off}"
        echo "${c_txt}Статус: активен ($(ipset list abuse4 2>/dev/null | grep -c '^[0-9]' || echo 0) сетей)${c_off}"
        if ask_yn "Отключить?"; then
            iptables -D INPUT -m set --match-set abuse4 src -j DROP 2>/dev/null || true
            iptables -D DOCKER-USER -m set --match-set abuse4 src -j DROP 2>/dev/null || true
            ipset destroy abuse4 2>/dev/null || true
            rm -f "$script" "$cron"
            log "Удалён"
        fi
        read -rp "Enter — продолжить " _ || true
        return 0
    fi

    echo "${c_mag}=== Блокировка ботов ===${c_off}"
    echo "${c_txt}1) dshield.netset — топ-20 атакующих${c_off}"
    echo "${c_txt}2) firehol_level1.netset — жёсткая агрегация${c_off}"
    echo "${c_txt}3) firehol_level2.netset — шире${c_off}"

    local url
    case "$(ask "1-3" "1")" in
        2) url="https://raw.githubusercontent.com/firehol/blocklist-ipsets/master/firehol_level1.netset" ;;
        3) url="https://raw.githubusercontent.com/firehol/blocklist-ipsets/master/firehol_level2.netset" ;;
        *) url="https://raw.githubusercontent.com/firehol/blocklist-ipsets/master/dshield.netset" ;;
    esac

    cat > "$script" <<EOF
#!/usr/bin/env bash
set -euo pipefail
URL='${url}'
TMP="$(mktemp)"
trap 'rm -f "\$TMP"' EXIT

get_default_external_iface() {
    ip route show default 2>/dev/null | awk 'NR==1 {print \$5; exit}' || true
}

is_reserved_ipv4_cidr() {
    case "\$1" in
        0.0.0.0/8|10.0.0.0/8|100.64.0.0/10|127.0.0.0/8|169.254.0.0/16|172.16.0.0/12|192.0.0.0/24|192.168.0.0/16|198.18.0.0/15|224.0.0.0/4|240.0.0.0/4)
            return 0 ;;
        *) return 1 ;;
    esac
}

curl -fsSL --max-time 300 "\$URL" -o "\$TMP" || { echo "Ошибка загрузки"; exit 1; }

ipset create abuse4_tmp hash:net 2>/dev/null || true
while IFS= read -r cidr; do
    [[ -z "\$cidr" || "\$cidr" =~ ^# ]] && continue
    [[ "\$cidr" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+$ ]] || continue
    is_reserved_ipv4_cidr "\$cidr" && continue
    ipset add abuse4_tmp "\$cidr" 2>/dev/null || true
done < "\$TMP"

if ipset save abuse4_tmp 2>/dev/null | grep -Eq '(^|[[:space:]])(0\.[0-9]+\.[0-9]+\.[0-9]+/8|10\.0\.0\.0/8|127\.0\.0\.0/8|169\.254\.0\.0/16|172\.16\.0\.0/12|192\.168\.0\.0/16|198\.18\.0\.0/15)([[:space:]]|$)'; then
    echo "abuse4 содержит частные/резервные CIDR — загрузка отменена"
    ipset destroy abuse4_tmp 2>/dev/null || true
    exit 1
fi

ipset create abuse4 hash:net 2>/dev/null || true
ipset swap abuse4_tmp abuse4 2>/dev/null || true
ipset destroy abuse4_tmp 2>/dev/null || true

iface="\$(get_default_external_iface)"
if [[ -n "\$iface" ]]; then
    iptables -C INPUT -i "\$iface" -m set --match-set abuse4 src -j DROP 2>/dev/null || \
    iptables -I INPUT 1 -i "\$iface" -m set --match-set abuse4 src -j DROP 2>/dev/null || true
else
    iptables -C INPUT -m set --match-set abuse4 src -j DROP 2>/dev/null || \
    iptables -I INPUT 1 -m set --match-set abuse4 src -j DROP 2>/dev/null || true
fi

iptables -C DOCKER-USER -m set --match-set abuse4 src -j DROP 2>/dev/null || \
iptables -I DOCKER-USER 1 -m set --match-set abuse4 src -j DROP 2>/dev/null || true
EOF

    chmod +x "$script"

    if "$script"; then
        printf '@reboot root /opt/homeserver/abuse-block.sh\n17 4 * * * root /opt/homeserver/abuse-block.sh\n' > "$cron"
        log "Применён"
        require_cmd ufw ufw
        ufw reload >/dev/null 2>&1 && log "UFW перезапущен"
    else
        rm -f "$script"
        warn "Ошибка применения"
        read -rp "Enter — продолжить " _ || true
        return 1
    fi

    read -rp "Enter — продолжить " _ || true
    return 0
}

block_rkn() {
    clear
    require_cmd ipset ipset
    require_cmd wget wget
    require_cmd crontab cron

    echo "${c_mag}=== Блокировка IP-адресов РКН ===${c_off}"
    echo "${c_txt}Источник: github.com/C24Be/AS_Network_List${c_off}"

    local script="$CONFIG_ROOT/rkn-block.sh"
    cat > "$script" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

cd /opt/homeserver
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

get_default_external_iface() {
    ip route show default 2>/dev/null | awk 'NR==1 {print $5; exit}' || true
}

is_reserved_ipv4_cidr() {
    case "$1" in
        0.0.0.0/8|10.0.0.0/8|100.64.0.0/10|127.0.0.0/8|169.254.0.0/16|172.16.0.0/12|192.0.0.0/24|192.168.0.0/16|198.18.0.0/15|224.0.0.0/4|240.0.0.0/4)
            return 0 ;;
        *) return 1 ;;
    esac
}

wget -q -O "$TMP" https://raw.githubusercontent.com/C24Be/AS_Network_List/main/blacklists/blacklist.txt || {
    echo "Ошибка загрузки blacklist.txt"
    exit 1
}

ipset create rkn4_tmp hash:net 2>/dev/null || true
count=0
while IFS= read -r subnet; do
    [[ -z "$subnet" || "$subnet" =~ ^# ]] && continue
    [[ "$subnet" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+$ ]] || continue
    is_reserved_ipv4_cidr "$subnet" && continue
    ipset add rkn4_tmp "$subnet" 2>/dev/null || true
    ((count++)) || true
done < "$TMP"

echo "Загружено подсетей: $count"

if ipset save rkn4_tmp 2>/dev/null | grep -Eq '(^|[[:space:]])(0\.0\.0\.0/8|10\.0\.0\.0/8|127\.0\.0\.0/8|169\.254\.0\.0/16|172\.16\.0\.0/12|192\.168\.0\.0/16|198\.18\.0\.0/15)([[:space:]]|$)'; then
    echo "rkn4 содержит частные/резервные CIDR — загрузка отменена"
    ipset destroy rkn4_tmp 2>/dev/null || true
    exit 1
fi

ipset create rkn4 hash:net 2>/dev/null || true
ipset swap rkn4_tmp rkn4 2>/dev/null || true
ipset destroy rkn4_tmp 2>/dev/null || true

iface="$(get_default_external_iface)"
if [[ -n "$iface" ]]; then
    iptables -C INPUT -i "$iface" -m set --match-set rkn4 src -j DROP 2>/dev/null || \
    iptables -I INPUT 1 -i "$iface" -m set --match-set rkn4 src -j DROP 2>/dev/null || true
else
    iptables -C INPUT -m set --match-set rkn4 src -j DROP 2>/dev/null || \
    iptables -I INPUT 1 -m set --match-set rkn4 src -j DROP 2>/dev/null || true
fi

iptables -C DOCKER-USER -m set --match-set rkn4 src -j DROP 2>/dev/null || \
iptables -I DOCKER-USER 1 -m set --match-set rkn4 src -j DROP 2>/dev/null || true

echo "Готово!"
EOF

    chmod +x "$script"

    echo "${c_txt}Запускаем rkn-block.sh...${c_off}"
    if "$script"; then
        log "Блокировка РКН применена (ipset)"
    else
        warn "Ошибка применения блокировки"
        rm -f "$script"
        read -rp "Enter — продолжить " _ || true
        return 1
    fi

    install_cron_entry "0 3 * * *" "$script"
    log "Задание добавлено в crontab для ежедневного выполнения в 3:00"

    require_cmd ufw ufw
    ufw reload >/dev/null 2>&1 && log "UFW перезапущен"

    log "Блокировка РКН через ipset завершена!"
    read -rp "Enter — продолжить " _ || true
    return 0
}

swap_menu() {
    while true; do
        clear
        echo "${c_mag}=== Swap ===${c_off}"
        echo "${c_txt}Статус:${c_off}"
        free -h | grep -i swap
        swapon --show || echo "${c_txt}(нет активного swap)${c_off}"
        echo ""
        echo "${c_txt}1. Включить swap${c_off}"
        echo "${c_txt}2. Отключить и удалить swap${c_off}"
        echo "${c_txt}0. Назад${c_off}"
        read -rp "Номер: " c || true
        case "$c" in
            1)
                local g; g=$(ask "Размер swap, ГБ" "1")
                [[ "$g" =~ ^[0-9]+$ ]] || { warn "нужно число"; read -rp "Нажмите Enter для продолжения " _ || true; continue; }
                if swapon --show=NAME --noheadings 2>/dev/null | grep -q /swapfile; then
                    swapoff /swapfile && sed -i '\|^/swapfile |d' /etc/fstab && rm -f /swapfile
                fi
                fallocate -l "${g}G" /swapfile 2>/dev/null || dd if=/dev/zero of=/swapfile bs=1M count=$((g*1024)) status=none
                chmod 600 /swapfile && mkswap /swapfile >/dev/null && swapon /swapfile
                grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
                log "Swap ${g}ГБ активен"
                read -rp "Enter — продолжить " _ || true ;;
            2)
                if swapon --show=NAME --noheadings 2>/dev/null | grep -q /swapfile; then
                    swapoff /swapfile && sed -i '\|^/swapfile |d' /etc/fstab && rm -f /swapfile
                    log "Swap отключён"
                else
                    warn "Swap не активен"
                    read -rp "Нажмите Enter для продолжения " _ || true
                fi
                read -rp "Enter — продолжить " _ || true ;;
            0) return 0 ;;
            *) warn "нет такого пункта"; read -rp "Нажмите Enter для продолжения " _ || true ;;
        esac
    done
}

sudo_logging_menu() {
    while true; do
        clear
        echo "${c_mag}=== Логирование sudo ===${c_off}"
        if grep -q "^Defaults.*logfile" /etc/sudoers 2>/dev/null; then
            echo "${c_txt}Статус: включено${c_off}"
            if [[ -f /var/log/sudo.log ]]; then
                echo "${c_txt}Последние записи:${c_off}"
                tail -n 5 /var/log/sudo.log
            else
                echo "${c_txt}Лог пока пуст${c_off}"
                echo "${c_txt}Файл лога будет создан: /var/log/sudo.log${c_off}"
                if ask_yn "Сделать тестовую запись?"; then
                    sudo echo "Тестовая запись sudo - $(date)" >> /var/log/sudo.log
                    log "Тестовая запись сделана в /var/log/sudo.log"
                fi
            fi
        else
            echo "${c_txt}Статус: выключено${c_off}"
        fi
        echo ""
        echo "${c_txt}1. Включить${c_off}"
        echo "${c_txt}2. Отключить${c_off}"
        echo "${c_txt}3. Открыть лог${c_off}"
        echo "${c_txt}0. Назад${c_off}"
        read -rp "Номер: " c || true
        case "$c" in
            1)
                if ! grep -q "^Defaults.*logfile.*sudo.log" /etc/sudoers 2>/dev/null; then
                    echo 'Defaults logfile="/var/log/sudo.log"' >> /etc/sudoers
                    if visudo -cf /etc/sudoers >/dev/null; then
                        touch /var/log/sudo.log
                        chmod 600 /var/log/sudo.log
                        log "Логирование sudo включено"
                        log "Файл лога: /var/log/sudo.log"
                    else
                        warn "Ошибка в конфигурации sudoers, откат изменений"
                        read -rp "Нажмите Enter для продолжения " _ || true
                        sed -i '/^Defaults.*logfile.*sudo.log/d' /etc/sudoers
                    fi
                else
                    log "Логирование sudo включено"
                fi
                read -rp "Enter — продолжить " _ || true ;;
            2)
                if grep -q "^Defaults.*logfile.*sudo.log" /etc/sudoers 2>/dev/null; then
                    sed -i '/^Defaults.*logfile.*sudo.log/d' /etc/sudoers
                    if visudo -cf /etc/sudoers >/dev/null; then
                        log "Логирование sudo отключено"
                    else
                        warn "Ошибка в конфигурации sudoers"
                        read -rp "Нажмите Enter для продолжения " _ || true
                    fi
                else
                    log "Логирование sudo отключено"
                fi
                read -rp "Enter — продолжить " _ || true ;;
            3)
                require_cmd nano nano
                if [[ -f /var/log/sudo.log ]]; then
                    nano /var/log/sudo.log
                else
                    echo "${c_txt}Файл лога не найден: /var/log/sudo.log${c_off}"
                    echo "${c_txt}Логирование sudo не включено или записей ещё не было${c_off}"
                    if ask_yn "Включить логирование sudo?"; then
                        if ! grep -q "^Defaults.*logfile.*sudo.log" /etc/sudoers 2>/dev/null; then
                            echo 'Defaults logfile="/var/log/sudo.log"' >> /etc/sudoers
                            if visudo -cf /etc/sudoers >/dev/null; then
                                touch /var/log/sudo.log
                                chmod 600 /var/log/sudo.log
                                log "Логирование sudo включено"
                                log "Файл лога: /var/log/sudo.log"
                            else
                                warn "Ошибка в конфигурации sudoers"
                                read -rp "Нажмите Enter для продолжения " _ || true
                            fi
                        else
                            log "Логирование sudo уже включено"
                        fi
                    fi
                    read -rp "Enter — продолжить " _ || true
                fi ;;
            0) return 0 ;;
            *) warn "нет такого пункта"; read -rp "Нажмите Enter для продолжения " _ || true ;;
        esac
    done
}

fail2ban_menu() {
    require_cmd fail2ban-client fail2ban
    local jail_file="/etc/fail2ban/jail.local"

    while true; do
        clear
        local f2b_status; f2b_status=$(systemctl is-active fail2ban 2>/dev/null || echo "inactive")
        local bantime="3600" maxretry="5" findtime="600" current_ports=""
        if [[ -f "$jail_file" ]]; then
            bantime=$(grep -E "^bantime\s*=" "$jail_file" | head -n 1 | cut -d'=' -f2 | tr -d ' ' || echo "3600")
            maxretry=$(grep -E "^maxretry\s*=" "$jail_file" | head -n 1 | cut -d'=' -f2 | tr -d ' ' || echo "5")
            findtime=$(grep -E "^findtime\s*=" "$jail_file" | head -n 1 | cut -d'=' -f2 | tr -d ' ' || echo "600")
            current_ports=$(grep -E "^port\s*=" "$jail_file" | head -n 1 | cut -d'=' -f2 | tr -d ' ' || echo "")
        fi

        echo "${c_mag}=== Fail2ban ===${c_off}"
        if [[ -f "$jail_file" && "$f2b_status" == "active" ]]; then
            echo "${c_txt}Статус: настроен и активен${c_off}"
        elif [[ -f "$jail_file" ]]; then
            echo "${c_txt}Статус: настроен, но не активен${c_off}"
        else
            echo "${c_txt}Статус: не настроен (выполните пункт 1)${c_off}"
        fi
        echo ""
        echo "${c_txt}Порты, используемые приложениями:${c_off}"

        require_cmd ss iproute2
        local listening_addrs; listening_addrs=$(ss -tlnp 2>/dev/null | awk 'NR>1 {print $4}' | sort -u)

        if [[ -n "$listening_addrs" ]]; then
            printf "  %-21s %s\n" "Локальный адрес" "Процесс"
            printf "  %-21s %s\n" "---" "---"
            for addr in $listening_addrs; do
                local process; process=$(ss -tlnp 2>/dev/null | awk -v a="$addr" '$4==a' | grep -oP 'users:\(\("\K[^"]+' | head -1 || echo "unknown")
                printf "  %-21s %s\n" "$addr" "$process"
            done
        else
            echo "${c_txt}  (нет слушающих портов)${c_off}"
        fi

        echo ""
        echo "${c_txt}Текущие настройки:${c_off}"
        echo "${c_txt}  bantime: ${bantime}с${c_off}"
        echo "${c_txt}  maxretry: $maxretry${c_off}"
        echo "${c_txt}  findtime: ${findtime}с${c_off}"
        if [[ -n "$current_ports" ]]; then
            echo "${c_txt}  защищённые порты: $current_ports${c_off}"
        fi
        echo ""
        echo "${c_txt}1. Установить/переустановить Fail2ban${c_off}"
        echo "${c_txt}2. Изменить порты для защиты${c_off}"
        echo "${c_txt}3. Изменить bantime${c_off}"
        echo "${c_txt}4. Изменить maxretry${c_off}"
        echo "${c_txt}5. Изменить findtime${c_off}"
        echo "${c_txt}0. Назад${c_off}"
        read -rp "Номер: " c || true

        case "$c" in
            1)
                local ssh_port; ssh_port=$(get_ssh_port)
                echo "${c_txt}Текущий порт SSH: $ssh_port${c_off}"
                local ports_input; ports_input=$(ask "Введите порты для защиты через запятую (например, $ssh_port,80,443)" "$ssh_port")
                local maxretry_input; maxretry_input=$(ask "Введите максимальное число неудачных попыток (maxretry)" "5")
                local bantime_input; bantime_input=$(ask "Введите время блокировки в секундах (bantime)" "3600")
                cat > "$jail_file" <<-JAIL_EOF
[DEFAULT]
ignoreip = 127.0.0.1/8 ::1
bantime  = $bantime_input
findtime = 600
maxretry = $maxretry_input

[sshd]
enabled = true
port = $ports_input
filter = sshd
maxretry = $maxretry_input
JAIL_EOF
                if [[ -f /var/log/auth.log ]]; then
                    printf 'logpath = /var/log/auth.log\n' >> "$jail_file"
                else
                    printf 'backend = systemd\n' >> "$jail_file"
                    log "Файл /var/log/auth.log не найден — используется backend = systemd"
                fi
                systemctl enable fail2ban
                systemctl restart fail2ban
                log "Fail2ban установлен и настроен на порты: $ports_input"
                read -rp "Enter — продолжить " _ || true ;;
            2)
                if [[ ! -f "$jail_file" ]]; then
                    warn "Fail2ban не установлен. Сначала выполните пункт 1"
                    read -rp "Enter — продолжить " _ || true
                    continue
                fi
                echo "${c_txt}Текущие порты: ${current_ports:-не указаны}${c_off}"
                local new_ports; new_ports=$(ask "Введите новые порты для защиты через запятую (например, 2222,80,443)" "")
                if [[ -z "$new_ports" ]]; then
                    warn "Ввод пустой, изменения отменены"
                    read -rp "Нажмите Enter для продолжения " _ || true
                else
                    if grep -q "^port\s*=" "$jail_file"; then
                        sed -i "s/^port\s*=.*/port = $new_ports/" "$jail_file"
                    else
                        sed -i "/^\[sshd\]/,/^\[/ s/enabled = true/enabled = true\nport = $new_ports/" "$jail_file"
                    fi
                    systemctl restart fail2ban
                    log "Порты обновлены на: $new_ports. Fail2ban перезапущен"
                fi
                read -rp "Enter — продолжить " _ || true ;;
            3)
                if [[ ! -f "$jail_file" ]]; then
                    warn "Fail2ban не установлен. Сначала выполните пункт 1"
                    read -rp "Enter — продолжить " _ || true
                    continue
                fi
                local new_bantime; new_bantime=$(ask "Введите bantime в секундах" "$bantime")
                if grep -q "^bantime\s*=" "$jail_file"; then
                    sed -i "s/^bantime\s*=.*/bantime = $new_bantime/" "$jail_file"
                fi
                systemctl restart fail2ban
                log "bantime обновлён на: $new_bantime"
                read -rp "Enter — продолжить " _ || true ;;
            4)
                if [[ ! -f "$jail_file" ]]; then
                    warn "Fail2ban не установлен. Сначала выполните пункт 1"
                    read -rp "Enter — продолжить " _ || true
                    continue
                fi
                local new_maxretry; new_maxretry=$(ask "Введите maxretry" "$maxretry")
                if grep -q "^maxretry\s*=" "$jail_file"; then
                    sed -i "s/^maxretry\s*=.*/maxretry = $new_maxretry/" "$jail_file"
                fi
                systemctl restart fail2ban
                log "maxretry обновлён на: $new_maxretry"
                read -rp "Enter — продолжить " _ || true ;;
            5)
                if [[ ! -f "$jail_file" ]]; then
                    warn "Fail2ban не установлен. Сначала выполните пункт 1"
                    read -rp "Enter — продолжить " _ || true
                    continue
                fi
                local new_findtime; new_findtime=$(ask "Введите findtime в секундах" "$findtime")
                if grep -q "^findtime\s*=" "$jail_file"; then
                    sed -i "s/^findtime\s*=.*/findtime = $new_findtime/" "$jail_file"
                fi
                systemctl restart fail2ban
                log "findtime обновлён на: $new_findtime"
                read -rp "Enter — продолжить " _ || true ;;
            0) return 0 ;;
            *) warn "нет такого пункта" ;;
        esac
    done
}

# ---------- DNS: идемпотентно, с восстановлением сломанной конфигурации ----------
DNS_SERVERS_DEFAULT="1.1.1.1,9.9.9.9,8.8.8.8"
DNS_RESOLVED_DROPIN="/etc/systemd/resolved.conf.d/10-dns.conf"
DNS_RESOLV_TARGET="/run/systemd/resolve/resolv.conf"
DNS_BACKUP_DIR=""
DNS_CHANGED=0

dns_pkg_installed() {
  dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'install ok installed'
}

# Список через пробел. В .env хранится через запятую: load_env делает source,
# поэтому пробелы в значении недопустимы.
dns_servers_list() {
  local raw="${DNS_SERVERS:-}"
  if [[ -z "$raw" && -f "$ENV_FILE" ]]; then
    raw="$(sed -n 's/^DNS_SERVERS=//p' "$ENV_FILE" | tail -n1)"
  fi
  raw="${raw%\"}"; raw="${raw#\"}"
  raw="${raw:-$DNS_SERVERS_DEFAULT}"
  raw="${raw//,/ }"
  printf '%s' "$raw" | tr -s ' '
}

dns_valid_ip() {
  local ip="$1" o
  if [[ "$ip" == *:* ]]; then
    [[ "$ip" =~ ^[0-9A-Fa-f:]+$ ]] && return 0 || return 1
  fi
  [[ "$ip" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || return 1
  local IFS='.'
  for o in $ip; do (( 10#$o <= 255 )) || return 1; done
  return 0
}

dns_backup_file() {
  local file="$1"
  [[ -e "$file" || -L "$file" ]] || return 0
  if [[ -z "$DNS_BACKUP_DIR" ]]; then
    DNS_BACKUP_DIR="/root/dns-backup-$(date +%Y%m%d-%H%M%S)"
    if ! mkdir -p "$DNS_BACKUP_DIR" 2>/dev/null; then
      DNS_BACKUP_DIR=""; warn "Не удалось создать каталог бэкапа"; return 0
    fi
    log "Резервная копия: $DNS_BACKUP_DIR"
  fi
  local dest="$DNS_BACKUP_DIR$file"
  mkdir -p "$(dirname "$dest")" 2>/dev/null || return 0
  cp -a "$file" "$dest" 2>/dev/null || true
}

# Запись только при отличии содержимого — основа идемпотентности.
dns_write_file() {
  local file="$1" content="$2" mode="${3:-644}"
  if [[ -f "$file" && "$(cat "$file" 2>/dev/null)" == "$content" ]]; then
    skip "$file — без изменений"; return 0
  fi
  dns_backup_file "$file"
  mkdir -p "$(dirname "$file")"
  if ! printf '%s\n' "$content" > "$file"; then
    warn "Не удалось записать $file"; return 1
  fi
  chmod "$mode" "$file" 2>/dev/null || true
  DNS_CHANGED=1
  log "Записан $file"
}

dns_resolv_writable() {
  if command -v lsattr >/dev/null 2>&1 && [[ -e /etc/resolv.conf ]]; then
    if lsattr /etc/resolv.conf 2>/dev/null | awk '{print $1}' | grep -q 'i'; then
      warn "/etc/resolv.conf помечен immutable — снимаю флаг"
      chattr -i /etc/resolv.conf 2>/dev/null || warn "Не удалось снять immutable вручную: chattr -i /etc/resolv.conf"
    fi
  fi
  return 0
}

dns_probe() {
  if command -v timeout >/dev/null 2>&1; then
    timeout 6 getent hosts deb.debian.org >/dev/null 2>&1
  else
    getent hosts deb.debian.org >/dev/null 2>&1
  fi
}

dns_write_static_resolv() {
  local servers content s
  local -a srv=()
  servers="$(dns_servers_list)"
  IFS=' ' read -r -a srv <<< "$servers"
  (( ${#srv[@]} > 0 )) || srv=(1.1.1.1 9.9.9.9 8.8.8.8)
  content="# Wundergarden: статический resolv.conf"
  for s in "${srv[@]}"; do content+=$'\n'"nameserver $s"; done
  content+=$'\n'"options timeout:2 attempts:2"
  dns_backup_file /etc/resolv.conf
  dns_resolv_writable
  [[ -L /etc/resolv.conf ]] && rm -f /etc/resolv.conf
  if ! printf '%s\n' "$content" > /etc/resolv.conf; then
    warn "Не удалось записать /etc/resolv.conf"; return 1
  fi
  chmod 644 /etc/resolv.conf 2>/dev/null || true
  DNS_CHANGED=1
  log "Записан статический /etc/resolv.conf"
}

dns_fix_nsswitch() {
  local f=/etc/nsswitch.conf line
  [[ -f "$f" ]] || return 0
  line="$(grep -E '^hosts:' "$f" 2>/dev/null || true)"
  if [[ -z "$line" ]]; then
    dns_backup_file "$f"
    printf 'hosts: files dns\n' >> "$f"
    log "nsswitch.conf: добавлена строка hosts"
  elif [[ "$line" != *" dns"* && "$line" != *" resolve"* ]]; then
    dns_backup_file "$f"
    sed -i -E 's/^(hosts:.*)$/\1 dns/' "$f"
    log "nsswitch.conf: в hosts добавлен модуль dns"
  fi
  return 0
}

# Аварийное восстановление: вызывается ДО любого apt-get.
dns_bootstrap() {
  dns_fix_nsswitch
  if dns_probe; then
    skip "Резолвинг работает — аварийное восстановление не требуется"; return 0
  fi
  warn "DNS не работает — ставлю временный статический /etc/resolv.conf"
  dns_write_static_resolv || return 1
  if dns_probe; then
    log "Резолвинг восстановлен временным файлом"; return 0
  fi
  warn "Резолвинг всё ещё не работает: проверьте сеть и исходящий UDP/TCP 53"
  return 1
}

dns_apt_install() {
  local pkg="$1"
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq >/dev/null 2>&1 || warn "apt-get update завершился с ошибкой"
  if apt-get install -y -qq "$pkg" >/dev/null 2>&1; then return 0; fi
  warn "Не удалось установить $pkg — dpkg --configure -a и повтор"
  dpkg --configure -a >/dev/null 2>&1 || true
  apt-get install -y -qq "$pkg" >/dev/null 2>&1
}

# Удаление с показом плана apt — защита от сноса метапакетов.
dns_apt_remove() {
  (( $# > 0 )) || return 0
  local IFS=' '
  local sim
  sim="$(apt-get -s remove -y "$@" 2>/dev/null | awk '/^Remv/ {print "  " $2}' || true)"
  warn "Будут удалены пакеты:"
  printf '%s\n' "${sim:-  $*}"
  ask_yn "Продолжить?" || return 1
  dns_backup_file /etc/resolv.conf
  if ! DEBIAN_FRONTEND=noninteractive apt-get remove -y -qq "$@" >/dev/null 2>&1; then
    warn "apt-get remove завершился с ошибкой"; return 1
  fi
  log "Удалены: $*"
}

dns_have_resolved_unit() {
  systemctl cat systemd-resolved.service >/dev/null 2>&1 && return 0
  [[ -f /lib/systemd/system/systemd-resolved.service || \
     -f /usr/lib/systemd/system/systemd-resolved.service ]]
}

dns_resolved_active() { systemctl is-active --quiet systemd-resolved 2>/dev/null; }

# Кто владеет resolvconf: resolved | openresolv | resolvconf | unknown | none
dns_resolvconf_flavour() {
  local bin real
  bin="$(command -v resolvconf 2>/dev/null || true)"
  if [[ -z "$bin" ]]; then printf 'none'; return 0; fi
  real="$(readlink -f "$bin" 2>/dev/null || printf '%s' "$bin")"
  case "$real" in *resolvectl) printf 'resolved'; return 0 ;; esac
  if dns_pkg_installed openresolv || grep -qs 'openresolv' "$real"; then
    printf 'openresolv'; return 0
  fi
  if dns_pkg_installed resolvconf; then printf 'resolvconf'; return 0; fi
  printf 'unknown'
}

dns_stack() {
  local fl
  fl="$(dns_resolvconf_flavour)"
  if dns_resolved_active; then printf 'resolved'; return 0; fi
  case "$fl" in openresolv|resolvconf) printf '%s' "$fl"; return 0 ;; esac
  if dns_have_resolved_unit; then printf 'resolved'; return 0; fi
  printf 'none'
}

dns_is_configured() {
  local servers first fl
  servers="$(dns_servers_list)"
  first="${servers%% *}"
  [[ -s /etc/resolv.conf ]] || return 1          # битый симлинк / пустой файл
  if dns_resolved_active; then
    [[ -s "$DNS_RESOLVED_DROPIN" ]] || return 1
    grep -Fxq "DNS=$servers" "$DNS_RESOLVED_DROPIN" || return 1
    [[ -L /etc/resolv.conf && "$(readlink /etc/resolv.conf)" == "$DNS_RESOLV_TARGET" ]] || return 1
    return 0
  fi
  fl="$(dns_resolvconf_flavour)"
  case "$fl" in
    openresolv|unknown)
      grep -Fq 'BEGIN wundergarden dns' /etc/resolvconf.conf 2>/dev/null || return 1 ;;
    resolvconf)
      grep -Fq "nameserver $first" /etc/resolvconf/resolv.conf.d/head 2>/dev/null || return 1 ;;
  esac
  grep -Fq "nameserver $first" /etc/resolv.conf 2>/dev/null
}

dns_apply_resolved() {
  local servers
  servers="$(dns_servers_list)"
  DNS_CHANGED=0
  # Domains=~. заставляет resolved слать все запросы на глобальные серверы,
  # игнорируя DNS, полученные по DHCP на интерфейсе.
  dns_write_file "$DNS_RESOLVED_DROPIN" "[Resolve]
DNS=$servers
Domains=~.
LLMNR=no
MulticastDNS=no" 644 || return 1

  if ! systemctl is-enabled --quiet systemd-resolved 2>/dev/null; then
    systemctl unmask systemd-resolved >/dev/null 2>&1 || true
    systemctl enable systemd-resolved >/dev/null 2>&1 \
      || warn "Не удалось включить автозапуск systemd-resolved"
  fi
  if [[ $DNS_CHANGED -eq 1 ]] || ! dns_resolved_active; then
    if ! systemctl restart systemd-resolved 2>/dev/null; then
      warn "systemd-resolved не запустился: journalctl -u systemd-resolved -n 30"
      return 1
    fi
    sleep 1
    log "systemd-resolved перезапущен"
  else
    skip "systemd-resolved уже работает с актуальной конфигурацией"
  fi

  if [[ ! -s "$DNS_RESOLV_TARGET" ]]; then
    warn "Нет $DNS_RESOLV_TARGET — resolved не сформировал список серверов"
    return 1
  fi
  if [[ -L /etc/resolv.conf && "$(readlink /etc/resolv.conf)" == "$DNS_RESOLV_TARGET" ]]; then
    skip "/etc/resolv.conf — без изменений"
  else
    dns_backup_file /etc/resolv.conf
    dns_resolv_writable
    rm -f /etc/resolv.conf 2>/dev/null || true
    if ! ln -s "$DNS_RESOLV_TARGET" /etc/resolv.conf; then
      warn "Не удалось создать симлинк /etc/resolv.conf"; return 1
    fi
    DNS_CHANGED=1
    log "/etc/resolv.conf -> $DNS_RESOLV_TARGET"
  fi
  return 0
}

dns_apply_resolvconf() {
  local fl style servers
  fl="$(dns_resolvconf_flavour)"
  if [[ "$fl" == "none" || "$fl" == "resolved" ]]; then
    warn "resolvconf (openresolv) не найден"; return 1
  fi
  servers="$(dns_servers_list)"
  DNS_CHANGED=0
  style="openresolv"
  if [[ "$fl" == "resolvconf" ]]; then
    style="debian"
  elif [[ "$fl" == "unknown" && ! -f /etc/resolvconf.conf && -d /etc/resolvconf/resolv.conf.d ]]; then
    style="debian"
  fi

  if [[ "$style" == "debian" ]]; then
    local head="/etc/resolvconf/resolv.conf.d/head" content s
    local -a srv=()
    IFS=' ' read -r -a srv <<< "$servers"
    content="# Wundergarden DNS"
    for s in "${srv[@]}"; do content+=$'\n'"nameserver $s"; done
    dns_write_file "$head" "$content" 644 || return 1
  else
    # Идемпотентный merge: свой блок перезаписываем, остальное сохраняем.
    local conf="/etc/resolvconf.conf" base="" content block
    if [[ -f "$conf" ]]; then
      base="$(sed -e '/^# BEGIN wundergarden dns$/,/^# END wundergarden dns$/d' \
                  -e '/^[[:space:]]*name_servers=/d' \
                  -e '/^[[:space:]]*resolv_conf_local_only=/d' "$conf")"
    fi
    block="# BEGIN wundergarden dns
name_servers=\"$servers\"
resolv_conf_local_only=\"YES\"
# END wundergarden dns"
    content="$block"
    [[ -n "$base" ]] && content="$base"$'\n'"$block"
    dns_write_file "$conf" "$content" 644 || return 1
  fi

  # Симлинк от resolved мешает: resolvconf пишет обычный файл.
  if [[ -L /etc/resolv.conf && "$(readlink /etc/resolv.conf)" == /run/systemd/resolve/* ]]; then
    dns_backup_file /etc/resolv.conf
    dns_resolv_writable
    rm -f /etc/resolv.conf
    DNS_CHANGED=1
  fi
  dns_resolv_writable
  if ! resolvconf -u 2>/dev/null; then
    warn "resolvconf -u завершился с ошибкой — перехожу на статический resolv.conf"
    dns_write_static_resolv || return 1
  fi
  if ! grep -Fq "nameserver ${servers%% *}" /etc/resolv.conf 2>/dev/null; then
    warn "В /etc/resolv.conf нет ожидаемых серверов — вероятно, его перезаписывает DHCP"
  fi
  return 0
}

# Netplan применяется ТОЛЬКО если он реально используется (на Debian его нет).
dns_apply_netplan() {
  command -v netplan >/dev/null 2>&1 || { skip "Netplan не установлен — пропуск"; return 0; }
  local -a files=()
  shopt -s nullglob; files=(/etc/netplan/*.yaml /etc/netplan/*.yml); shopt -u nullglob
  (( ${#files[@]} > 0 )) || { skip "Netplan: конфигурации не найдены — пропуск"; return 0; }
  command -v python3 >/dev/null 2>&1 || { warn "Netplan: нет python3 — пропуск"; return 0; }
  if ! python3 -c 'import yaml' 2>/dev/null; then
    dns_apt_install python3-yaml || { warn "Netplan: нет python3-yaml — пропуск"; return 0; }
  fi

  local servers tmp result f mode
  servers="$(dns_servers_list)"
  tmp="$(mktemp -d)" || return 0
  if ! result="$(python3 - /etc/netplan "$tmp" "$servers" <<'PY'
import sys, copy, pathlib, yaml
src, out, dns = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), sys.argv[3].split()
changed = []
for path in sorted([*src.glob('*.yaml'), *src.glob('*.yml')]):
    with path.open(encoding='utf-8') as fh:
        data = yaml.safe_load(fh)
    if not isinstance(data, dict):
        continue
    orig = copy.deepcopy(data)
    net = data.get('network') or {}
    if not isinstance(net, dict):
        continue
    for section in ('ethernets', 'bonds', 'bridges', 'vlans'):
        devices = net.get(section) or {}
        if not isinstance(devices, dict):
            continue
        for cfg in devices.values():
            if not isinstance(cfg, dict):
                continue
            ns = cfg.get('nameservers')
            if not isinstance(ns, dict):
                ns = {}
            ns['addresses'] = list(dns)
            ns.pop('search', None)
            cfg['nameservers'] = ns
    if data != orig:
        with (out / path.name).open('w', encoding='utf-8') as fh:
            yaml.safe_dump(data, fh, default_flow_style=False, sort_keys=False, allow_unicode=True)
        changed.append(path.name)
print('\n'.join(changed) if changed else 'UNCHANGED')
PY
  )"; then
    warn "Netplan: не удалось разобрать конфигурацию — пропуск"
    rm -rf "$tmp"; return 0
  fi

  if [[ "$result" == "UNCHANGED" ]]; then
    skip "Netplan: настройки DNS уже актуальны"; rm -rf "$tmp"; return 0
  fi

  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    dns_backup_file "/etc/netplan/$f"
    mode="$(stat -c '%a' "/etc/netplan/$f" 2>/dev/null || echo 600)"
    if cp "$tmp/$f" "/etc/netplan/$f"; then
      chmod "$mode" "/etc/netplan/$f" 2>/dev/null || true
      log "Netplan: обновлён $f"
    else
      warn "Netplan: не удалось записать $f"
    fi
  done <<< "$result"
  rm -rf "$tmp"

  if ! netplan generate >/dev/null 2>&1; then
    warn "netplan generate: ошибка, откат конфигураций"
    if [[ -n "$DNS_BACKUP_DIR" && -d "$DNS_BACKUP_DIR/etc/netplan" ]]; then
      cp -a "$DNS_BACKUP_DIR/etc/netplan/." /etc/netplan/ || true
      netplan generate >/dev/null 2>&1 || true
    fi
    return 0
  fi
  netplan apply >/dev/null 2>&1 || warn "netplan apply завершился с ошибкой"
  return 0
}

dns_remove_resolvconf_pkgs() {
  local -a pkgs=()
  dns_pkg_installed openresolv && pkgs+=(openresolv)
  dns_pkg_installed resolvconf && pkgs+=(resolvconf)
  (( ${#pkgs[@]} > 0 )) || return 0
  dns_apt_remove "${pkgs[@]}"
}

dns_switch_resolved() {
  dns_bootstrap || true
  if dns_have_resolved_unit; then
    skip "systemd-resolved уже установлен"
  else
    log "systemd-resolved не найден — устанавливаю"
    if ! dns_apt_install systemd-resolved; then
      warn "Установка не удалась: вероятен конфликт /usr/sbin/resolvconf с openresolv/resolvconf"
      dns_remove_resolvconf_pkgs || return 1
      dns_apt_install systemd-resolved || { warn "Повторная установка не удалась"; return 1; }
    fi
    dns_have_resolved_unit || { warn "systemd-resolved недоступен после установки"; return 1; }
    log "systemd-resolved установлен"
  fi
  if dns_pkg_installed openresolv || dns_pkg_installed resolvconf; then
    warn "openresolv/resolvconf параллельно управляет /etc/resolv.conf"
    dns_remove_resolvconf_pkgs || warn "Оставляю openresolv: возможны конфликты за /etc/resolv.conf"
  fi
  dns_apply_resolved || return 1
  dns_apply_netplan || true
  dns_report
}

dns_switch_openresolv() {
  dns_bootstrap || true
  local fl
  fl="$(dns_resolvconf_flavour)"
  if [[ "$fl" != "openresolv" ]]; then
    log "Устанавливаю openresolv"
    if ! dns_apt_install openresolv; then
      warn "Установка не удалась (вероятен конфликт с systemd-resolved/resolvconf)"
      local -a pkgs=()
      dns_pkg_installed systemd-resolved && pkgs+=(systemd-resolved)
      dns_pkg_installed resolvconf && pkgs+=(resolvconf)
      if (( ${#pkgs[@]} > 0 )); then dns_apt_remove "${pkgs[@]}" || return 1; fi
      dns_apt_install openresolv || { warn "Повторная установка openresolv не удалась"; return 1; }
    fi
  else
    skip "openresolv уже установлен"
  fi
  if dns_resolved_active; then
    warn "systemd-resolved активен и конфликтует за /etc/resolv.conf"
    if ask_yn "Отключить systemd-resolved?"; then
      systemctl disable --now systemd-resolved >/dev/null 2>&1 \
        || warn "Не удалось отключить systemd-resolved"
    fi
  fi
  dns_apply_resolvconf || return 1
  dns_report
}

dns_auto() {
  dns_bootstrap || true
  local st
  st="$(dns_stack)"
  case "$st" in
    resolved)
      dns_apply_resolved || return 1
      dns_apply_netplan || true ;;
    openresolv|resolvconf)
      dns_apply_resolvconf || return 1 ;;
    none)
      warn "Менеджер DNS не обнаружен (ни systemd-resolved, ни openresolv)"
      if ask_yn "Установить systemd-resolved?"; then
        dns_switch_resolved || return 1
        return 0
      fi
      warn "DHCP-клиент может перезаписать статический файл"
      dns_write_static_resolv || return 1 ;;
  esac
  dns_report
}

dns_edit_servers() {
  local cur ans s norm=""
  local -a srv=()
  cur="$(dns_servers_list)"
  ans="$(ask "DNS-серверы через пробел или запятую" "$cur")"
  IFS=' ' read -r -a srv <<< "${ans//,/ }"
  (( ${#srv[@]} > 0 )) || { warn "Пустой список"; return 1; }
  for s in "${srv[@]}"; do
    dns_valid_ip "$s" || { warn "Некорректный адрес: $s"; return 1; }
    norm+="${norm:+,}$s"
  done
  (( ${#srv[@]} <= 3 )) || warn "glibc использует не более 3 nameserver из /etc/resolv.conf"
  DNS_SERVERS="$norm"
  update_env DNS_SERVERS "$norm"
  log "Сохранено: ${norm//,/ }"
  skip "Примените: пункт 1"
}

dns_report() {
  local servers first
  servers="$(dns_servers_list)"
  first="${servers%% *}"
  echo
  echo "${c_txt}===== Стек DNS: $(dns_stack) =====${c_off}"
  echo "${c_txt}===== /etc/resolv.conf =====${c_off}"
  if [[ -L /etc/resolv.conf ]]; then
    echo "  симлинк -> $(readlink /etc/resolv.conf)"
    [[ -e /etc/resolv.conf ]] || warn "Симлинк битый: цель отсутствует"
  fi
  if [[ -s /etc/resolv.conf ]]; then
    grep -E '^(nameserver|search|options)' /etc/resolv.conf | sed 's/^/  /' || true
  else
    warn "/etc/resolv.conf пуст или отсутствует"
  fi
  if dns_resolved_active && command -v resolvectl >/dev/null 2>&1; then
    echo "${c_txt}===== resolvectl status =====${c_off}"
    resolvectl status 2>/dev/null | grep -E 'Global|Link |DNS Servers|DNS Domain|Current DNS|Protocols' || true
  fi
  if dns_resolved_active || grep -Fq "nameserver $first" /etc/resolv.conf 2>/dev/null; then
    log "Ожидаемые DNS-серверы присутствуют в конфигурации"
  else
    warn "В /etc/resolv.conf нет $first — файл мог быть перезаписан другим менеджером"
  fi
  echo "${c_txt}===== Проверка резолвинга =====${c_off}"
  if dns_probe; then
    log "getent hosts deb.debian.org — OK"
  else
    warn "getent hosts deb.debian.org — не удалось (сеть, фаервол, доступность DNS)"
  fi
  [[ -n "$DNS_BACKUP_DIR" ]] && log "Резервная копия: $DNS_BACKUP_DIR"
  return 0
}

setup_dns() {
  DNS_BACKUP_DIR=""
  while true; do
    clear
    local st label configured
    st="$(dns_stack)"
    case "$st" in
      resolved)   label="systemd-resolved" ;;
      openresolv) label="openresolv" ;;
      resolvconf) label="resolvconf (Debian)" ;;
      *)          label="не обнаружен" ;;
    esac
    configured="не настроен"; dns_is_configured && configured="настроен"
    echo "${c_mag}=== Настройки DNS ===${c_off}"
    echo "${c_txt}Стек: $label${c_off}"
    echo "${c_txt}Серверы: $(dns_servers_list)${c_off}"
    echo "${c_txt}Статус: $configured${c_off}"
    echo
    echo "${c_txt}1. Настроить автоматически (текущий стек)${c_off}"
    echo "${c_txt}2. Перейти на systemd-resolved (установить при отсутствии)${c_off}"
    echo "${c_txt}3. Перейти на openresolv (установить при отсутствии)${c_off}"
    echo "${c_txt}4. Изменить список DNS-серверов${c_off}"
    echo "${c_txt}5. Починить резолвинг (временный статический resolv.conf)${c_off}"
    echo "${c_txt}6. Применить DNS в Netplan (если используется)${c_off}"
    echo "${c_txt}7. Диагностика DNS${c_off}"
    echo "${c_txt}0. Назад${c_off}"
    local c; read -rp "Номер: " c || true
    case "$c" in
      1) dns_auto || true;            read -rp "Enter — продолжить " _ || true ;;
      2) dns_switch_resolved || true; read -rp "Enter — продолжить " _ || true ;;
      3) dns_switch_openresolv || true; read -rp "Enter — продолжить " _ || true ;;
      4) dns_edit_servers || true;    read -rp "Enter — продолжить " _ || true ;;
      5) dns_bootstrap || true; dns_report; read -rp "Enter — продолжить " _ || true ;;
      6) dns_apply_netplan || true;   read -rp "Enter — продолжить " _ || true ;;
      7) dns_report;                  read -rp "Enter — продолжить " _ || true ;;
      0) return 0 ;;
      *) warn "нет такого пункта" ;;
    esac
  done
}

# Совместимость, если старое имя вызывается из других мест.
setup_dns_netplan() { setup_dns || true; }

setup_network_bbr_ipv6_dns() {
    while true; do
        clear
        echo "${c_mag}=== Настройки BBR, IPv6, DNS ===${c_off}"
        echo "${c_txt}BBR: $(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null || echo '?')${c_off}"
        echo "${c_txt}IPv6: $([ -f /etc/sysctl.d/99-homeserver-ipv6.conf ] && echo 'отключён' || echo 'включён')${c_off}"
        local dns_status="не настроен"; dns_is_configured && dns_status="настроен"
        echo "${c_txt}DNS: $dns_status${c_off}"
        if [[ -f /etc/resolv.conf ]]; then
            echo "${c_txt}Текущие nameservers:${c_off}"
            grep "^nameserver" /etc/resolv.conf | sed 's/^/  /'
        fi
        echo ""
        echo "${c_txt}1. BBR${c_off}"
        echo "${c_txt}2. IPv6${c_off}"
        echo "${c_txt}3. Настройки DNS${c_off}"
        echo "${c_txt}0. Назад${c_off}"
        read -rp "Номер: " c || true

        case "$c" in
            1)
                if ! modprobe tcp_bbr 2>/dev/null; then warn "модуль tcp_bbr недоступен"; continue; fi
                printf 'net.core.default_qdisc=fq\nnet.ipv4.tcp_congestion_control=bbr\n' > /etc/sysctl.d/99-homeserver-bbr.conf
                sysctl -q -p /etc/sysctl.d/99-homeserver-bbr.conf
                log "BBR включён"
                read -rp "Enter — продолжить " _ || true ;;
            2)
                local f=/etc/sysctl.d/99-homeserver-ipv6.conf
                if [[ -f "$f" ]]; then
                    ask_yn "IPv6 отключён — включить?" && { rm -f "$f"; sysctl -q -p; log "IPv6 включён"; }
                else
                    ask_yn "Отключить IPv6?" || continue
                    printf 'net.ipv6.conf.all.disable_ipv6=1\nnet.ipv6.conf.default.disable_ipv6=1\nnet.ipv6.conf.lo.disable_ipv6=1\n' > "$f"
                    sysctl -q -p "$f" && log "IPv6 отключён"
                fi
                read -rp "Enter — продолжить " _ || true ;;
            3)
                setup_dns || true
                read -rp "Enter — продолжить " _ || true ;;
            0) return 0 ;;
            *) warn "нет такого пункта" ;;
        esac
    done
}

unattended_upgrades_setup() {
    clear
    echo "${c_mag}=== Unattended upgrades ===${c_off}"
    if dpkg -l unattended-upgrades 2>/dev/null | grep -q '^ii'; then
        echo "${c_txt}Статус: установлено${c_off}"
        if ask_yn "Отключить?"; then
            apt-get remove -y unattended-upgrades
            log "Удалено"
        fi
    else
        echo "${c_txt}Статус: не установлено${c_off}"
        if ask_yn "Установить?"; then
            apt-get install -y unattended-upgrades
            printf 'APT::Periodic::Update-Package-Lists "1";\nAPT::Periodic::Unattended-Upgrade "1";\n' > /etc/apt/apt.conf.d/20auto-upgrades
            log "Включено"
        fi
    fi
    read -rp "Enter — продолжить " _ || true
}

root_mail_setup() {
    clear
    echo "${c_mag}=== Почта root ===${c_off}"
    if command -v msmtp >/dev/null && grep -qs "account default" /etc/msmtprc 2>/dev/null; then
        echo "${c_txt}Статус: настроено${c_off}"
        grep -E '^(host|port|from):' /etc/msmtprc | sed 's/^/  /'
        if ! ask_yn "Перенастроить?"; then
            return
        fi
    else
        echo "${c_txt}Статус: не настроено${c_off}"
    fi

    require_cmd msmtp msmtp
    local host port user pass rcpt
    host=$(ask "SMTP-хост" "smtp.yandex.ru")
    port=$(ask "Порт" "465")
    user=$(ask "Логин")
    read -rsp "Пароль: " pass; echo
    rcpt=$(ask "Ящик получателя" "$user")
    local starttls="off"; [[ "$port" == "587" ]] && starttls="on"
    cat > /etc/msmtprc <<EOF
defaults
auth on
tls on
tls_starttls $starttls
logfile /var/log/msmtp.log

account default
host $host
port $port
from $user
user $user
password $pass
EOF
    chmod 600 /etc/msmtprc
    printf 'root: %s\n' "$rcpt" > /etc/aliases
    log "Настроено"
    read -rp "Enter — продолжить " _ || true
}

shell_history_setup() {
    while true; do
        clear
        echo "${c_mag}=== История shell ===${c_off}"
        if [[ -f /etc/profile.d/99-homeserver-history.sh ]]; then
            echo "${c_txt}Статус: включено${c_off}"
            echo "${c_txt}HISTSIZE: $(grep HISTSIZE /etc/profile.d/99-homeserver-history.sh | cut -d= -f2)${c_off}"
        else
            echo "${c_txt}Статус: выключено${c_off}"
        fi
        echo ""
        echo "${c_txt}1. Включить/отключить${c_off}"
        echo "${c_txt}2. Просмотреть историю в редакторе${c_off}"
        echo "${c_txt}0. Назад${c_off}"
        read -rp "Номер: " c || true
        case "$c" in
            1)
                if [[ -f /etc/profile.d/99-homeserver-history.sh ]]; then
                    rm -f /etc/profile.d/99-homeserver-history.sh
                    log "Отключено"
                else
                    cat > /etc/profile.d/99-homeserver-history.sh <<'EOF'
export HISTTIMEFORMAT="%F %T  "
export HISTSIZE=10000
export HISTFILESIZE=20000
export HISTCONTROL=ignoredups:erasedups
shopt -s histappend
PROMPT_COMMAND="history -a; history -c; history -r${PROMPT_COMMAND:+; $PROMPT_COMMAND}"
EOF
                    log "Включено"
                fi
                read -rp "Enter — продолжить " _ || true ;;
            2)
                require_cmd nano nano
                if [[ -f ~/.bash_history ]] && [[ -s ~/.bash_history ]]; then
                    nano ~/.bash_history
                else
                    echo "${c_txt}История пуста${c_off}"
                    if ask_yn "Добавить тестовую строку?"; then
                        echo "test_command_$(date +%s)" >> ~/.bash_history
                        log "Тестовая строка добавлена"
                    fi
                    read -rp "Enter — продолжить " _ || true
                fi ;;
            0) return 0 ;;
            *) warn "нет такого пункта" ;;
        esac
    done
}

setup_scheduled_reboot() {
    clear
    require_cmd crontab cron
    echo "${c_mag}=== Перезагрузка по расписанию ===${c_off}"
    local cron=/etc/cron.d/homeserver-reboot
    if [[ -f "$cron" ]]; then
        local schedule; schedule=$(cat "$cron" | grep -v '^#' | grep -v '^$' | head -1)
        echo "${c_txt}Текущее: $schedule${c_off}"
        echo ""
        echo "${c_txt}1. Выключить${c_off}"
        echo "${c_txt}2. Изменить${c_off}"
        echo "${c_txt}0. Назад${c_off}"
    else
        echo "${c_txt}Текущее: не настроено${c_off}"
        echo ""
        echo "${c_txt}1. Включить${c_off}"
        echo "${c_txt}0. Назад${c_off}"
    fi
    read -rp "Номер: " c || true
    case "$c" in
        1)
            if [[ -f "$cron" ]]; then
                rm -f "$cron"; log "Выключено"
            else
                local interval hour minute dow dom
                echo "${c_txt}Интервал:${c_off}"
                echo "${c_txt}  1. Ежедневно${c_off}"
                echo "${c_txt}  2. Еженедельно${c_off}"
                echo "${c_txt}  3. Ежемесячно${c_off}"
                interval=$(ask "1-3" "2")
                hour=$(ask "Час" "5")
                minute=$(ask "Минуты" "0")
                case "$interval" in
                    1) echo "$minute $hour * * * root /sbin/reboot" > "$cron"; log "Ежедневно в $hour:$minute" ;;
                    2)
                        echo "${c_txt}День недели:${c_off}"
                        echo "${c_txt}  1 — Понедельник${c_off}"
                        echo "${c_txt}  2 — Вторник${c_off}"
                        echo "${c_txt}  3 — Среда${c_off}"
                        echo "${c_txt}  4 — Четверг${c_off}"
                        echo "${c_txt}  5 — Пятница${c_off}"
                        echo "${c_txt}  6 — Суббота${c_off}"
                        echo "${c_txt}  7 — Воскресенье${c_off}"
                        dow=$(ask "День" "1")
                        echo "$minute $hour * * $dow root /sbin/reboot" > "$cron"
                        local day_names=("" "Понедельник" "Вторник" "Среда" "Четверг" "Пятница" "Суббота" "Воскресенье")
                        log "Еженедельно, ${day_names[$dow]} в $hour:$minute" ;;
                    3)
                        dom=$(ask "День месяца" "1")
                        echo "$minute $hour $dom * * root /sbin/reboot" > "$cron"
                        log "Ежемесячно, $dom-го в $hour:$minute" ;;
                esac
            fi
            read -rp "Enter — продолжить " _ || true ;;
        2)
            if [[ -f "$cron" ]]; then
                rm -f "$cron"
                local interval hour minute dow dom
                echo "${c_txt}Интервал:${c_off}"
                echo "${c_txt}  1. Ежедневно${c_off}"
                echo "${c_txt}  2. Еженедельно${c_off}"
                echo "${c_txt}  3. Ежемесячно${c_off}"
                interval=$(ask "1-3" "2")
                hour=$(ask "Час" "5")
                minute=$(ask "Минуты" "0")
                case "$interval" in
                    1) echo "$minute $hour * * * root /sbin/reboot" > "$cron"; log "Ежедневно в $hour:$minute" ;;
                    2)
                        echo "${c_txt}День недели:${c_off}"
                        echo "${c_txt}  1 — Понедельник${c_off}"
                        echo "${c_txt}  2 — Вторник${c_off}"
                        echo "${c_txt}  3 — Среда${c_off}"
                        echo "${c_txt}  4 — Четверг${c_off}"
                        echo "${c_txt}  5 — Пятница${c_off}"
                        echo "${c_txt}  6 — Суббота${c_off}"
                        echo "${c_txt}  7 — Воскресенье${c_off}"
                        dow=$(ask "День" "1")
                        echo "$minute $hour * * $dow root /sbin/reboot" > "$cron"
                        local day_names=("" "Понедельник" "Вторник" "Среда" "Четверг" "Пятница" "Суббота" "Воскресенье")
                        log "Еженедельно, ${day_names[$dow]} в $hour:$minute" ;;
                    3)
                        dom=$(ask "День месяца" "1")
                        echo "$minute $hour $dom * * root /sbin/reboot" > "$cron"
                        log "Ежемесячно, $dom-го в $hour:$minute" ;;
                esac
            fi
            read -rp "Enter — продолжить " _ || true ;;
        0) return 0 ;;
        *) warn "нет такого пункта" ;;
    esac
}

diag_menu() {
    clear
    echo "${c_mag}=== Диагностика VPS ===${c_off}"
    echo "${c_txt}1) vps-audit${c_off}"
    echo "${c_txt}2) ipregion${c_off}"
    echo "${c_txt}3) LemonBench${c_off}"
    echo "${c_txt}4) IP Quality${c_off}"
    echo "${c_txt}5) chkrootkit${c_off}"
    echo "${c_txt}6) rkhunter${c_off}"
    echo "${c_txt}0) Назад${c_off}"
    local n; n=$(ask "1-6" "")
    case "$n" in
        1) curl -O https://raw.githubusercontent.com/vernu/vps-audit/main/vps-audit.sh && chmod +x vps-audit.sh && ./vps-audit.sh ;;
        2) wget -O ipregion.sh https://ipregion.vrnt.xyz && chmod +x ipregion.sh && ./ipregion.sh ;;
        3) bash <(curl -fsSL https://raw.githubusercontent.com/LemonBench/LemonBench/main/LemonBench.sh) fast ;;
        4) bash <(curl -sL https://Check.Place) -EI ;;
        5) require_cmd chkrootkit chkrootkit && chkrootkit ;;
        6) require_cmd rkhunter rkhunter && rkhunter --check --skip-keypress ;;
        0) return 0 ;;
    esac
    read -rp "Enter — продолжить " _ || true
}

docker_menu() {
    clear
    while true; do
        local docker_status="не установлен"
        docker compose version >/dev/null 2>&1 && docker_status="установлен"

        echo "${c_mag}=== Docker ===${c_off}"
        echo "${c_txt}Статус: $docker_status${c_off}"
        if docker compose version >/dev/null 2>&1; then
            echo ""
            echo "${c_txt}Запущенные контейнеры:${c_off}"
            docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}" 2>/dev/null || echo "${c_txt}(нет запущенных)${c_off}"
        fi
        echo ""
        echo "${c_txt}1. Установка${c_off}"
        echo "${c_txt}2. Перезапуск контейнера${c_off}"
        echo "${c_txt}3. Пересоздание контейнера${c_off}"
        echo "${c_txt}4. Логи Docker${c_off}"
        echo "${c_txt}0. Назад${c_off}"
        read -rp "Номер: " c || true
        case "$c" in
            1) prep_system; read -rp "Enter — продолжить " _ || true ;;
            2)
                if ! docker compose version >/dev/null 2>&1; then warn "Docker не установлен"; continue; fi
                local containers=()
                mapfile -t containers < <(docker ps -a --format '{{.Names}}')
                if ((${#containers[@]} == 0)); then warn "контейнеров нет"; read -rp "Enter — продолжить " _ || true; continue; fi
                local i st
                for i in "${!containers[@]}"; do
                    st=$(docker inspect -f '{{.State.Status}}' "${containers[$i]}" 2>/dev/null)
                    printf '  %s%2d. %-32s %s%s\n' "${c_txt}" "$((i+1))" "${containers[$i]}" "$st" "${c_off}"
                done
                read -rp "Номер контейнера: " n || true
                if [[ "$n" =~ ^[0-9]+$ ]] && (( n >= 1 && n <= ${#containers[@]} )); then
                    docker restart "${containers[$((n-1))]}" \
                        && log "Контейнер ${containers[$((n-1))]} перезапущен" \
                        || warn "не удалось перезапустить"
                else
                    warn "нет такого контейнера"
                fi
                read -rp "Enter — продолжить " _ || true ;;
            3)
                if ! docker compose version >/dev/null 2>&1; then warn "Docker не установлен"; continue; fi
                local containers=()
                mapfile -t containers < <(docker ps -a --format '{{.Names}}')
                if ((${#containers[@]} == 0)); then warn "контейнеров нет"; read -rp "Enter — продолжить " _ || true; continue; fi
                local i st
                for i in "${!containers[@]}"; do
                    st=$(docker inspect -f '{{.State.Status}}' "${containers[$i]}" 2>/dev/null)
                    printf '  %s%2d. %-32s %s%s\n' "${c_txt}" "$((i+1))" "${containers[$i]}" "$st" "${c_off}"
                done
                read -rp "Номер контейнера: " n || true
                if [[ "$n" =~ ^[0-9]+$ ]] && (( n >= 1 && n <= ${#containers[@]} )); then
                    local name svc
                    name="${containers[$((n-1))]}"
                    svc=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.service"}}' "$name" 2>/dev/null)
                    if [[ -n "$svc" ]]; then
                        docker compose up -d --force-recreate "$svc" \
                            && log "Контейнер $name пересоздан" \
                            || warn "не удалось пересоздать $name"
                    else
                        warn "контейнер $name не из compose-проекта homeserver"
                    fi
                else
                    warn "нет такого контейнера"
                fi
                read -rp "Enter — продолжить " _ || true ;;
            4)
                journalctl -u docker --no-pager -n 50
                read -rp "Enter — продолжить " _ || true ;;
            0) return 0 ;;
            *) warn "нет такого пункта" ;;
        esac
    done
}

server_menu() {
    [[ $EUID -eq 0 ]] || { warn "нужен root"; return 1; }
    while true; do
        clear
        local tz; tz=$(timedatectl show --property=Timezone --value 2>/dev/null || echo '?')
        local pass_policy="выключена"; grep -q "pam_pwquality.so" /etc/pam.d/common-password 2>/dev/null && pass_policy="включена"
        local ssh_port; ssh_port=$(get_ssh_port)
        local ufw_status; ufw_status=$(ufw status 2>/dev/null | head -1 | awk '{print $2}' || echo '?')
        local swap_status; swap_status=$(swapon --show=SIZE --noheadings 2>/dev/null | head -1 || echo "нет")
        local sudo_log="выкл"; grep -q "^Defaults.*logfile.*sudo.log" /etc/sudoers 2>/dev/null && sudo_log="вкл"
        local root_mail="не настроено"; command -v msmtp >/dev/null && grep -qs "account default" /etc/msmtprc 2>/dev/null && root_mail="настроено"
        local shell_hist="выключено"; [[ -f /etc/profile.d/99-homeserver-history.sh ]] && shell_hist="включено"
        local unattended="выкл"; dpkg -l unattended-upgrades 2>/dev/null | grep -q '^ii' && unattended="вкл"
        local reboot="не настроено"; [[ -f /etc/cron.d/homeserver-reboot ]] && reboot="настроено"

        cat <<SUM
${c_mag}$(_t SRV00)${c_off}
  ${c_num}1.${c_off} ${c_txt}$(_t SRV00)${c_off}
  ${c_num}2.${c_off} ${c_txt}$(_t SRV01): $tz${c_off}
  ${c_num}3.${c_off} ${c_txt}$(_t SRV02): $pass_policy${c_off}
  ${c_num}4.${c_off} ${c_txt}$(_t SRV03)${c_off}
  ${c_num}5.${c_off} ${c_txt}$(_t SRV04): порт $ssh_port${c_off}
  ${c_num}6.${c_off} ${c_txt}$(_t SRV05): $ufw_status${c_off}
  ${c_num}7.${c_off} ${c_txt}$(_t SRV06)${c_off}
  ${c_num}8.${c_off} ${c_txt}$(_t SRV07)${c_off}
  ${c_num}9.${c_off} ${c_txt}$(_t SRV08): $swap_status${c_off}
  ${c_num}10.${c_off} ${c_txt}$(_t SRV09): $sudo_log${c_off}
  ${c_num}11.${c_off} ${c_txt}$(_t SRV10): $root_mail${c_off}
  ${c_num}12.${c_off} ${c_txt}$(_t SRV11): $shell_hist${c_off}
  ${c_num}13.${c_off} ${c_txt}$(_t SRV12): $unattended${c_off}
  ${c_num}14.${c_off} ${c_txt}$(_t SRV13): $reboot${c_off}
  ${c_num}15.${c_off} ${c_txt}$(_t SRV14)${c_off}
  ${c_num}0.${c_off} ${c_txt}Назад${c_off}

SUM
        read -rp "Номер: " c || true
        case "$c" in
            1) system_update ;;
            2) setup_timezone ;;
            3) configure_password_policy ;;
            4) create_user ;;
            5) ssh_settings_menu ;;
            6) ufw_settings_menu ;;
            7) fail2ban_menu ;;
            8) setup_network_bbr_ipv6_dns ;;
            9) swap_menu ;;
            10) sudo_logging_menu ;;
            11) root_mail_setup ;;
            12) shell_history_setup ;;
            13) unattended_upgrades_setup ;;
            14) setup_scheduled_reboot ;;
            15) diag_menu ;;
            0) return 0 ;;
            *) warn "нет такого пункта" ;;
        esac
    done
}

main() {
    [[ $EUID -eq 0 ]] || die "запустите от root: sudo bash $0"
    while true; do
        print_menu
        read -rp "Выбор: " choice || true
        case "$choice" in
            1) server_menu ;;
            2) docker_menu ;;
            3) front_nginx_menu ;;
            4) install_netdata ;;
            5) install_gitea ;;
            6) jitsi_menu ;;
            7) install_couchdb ;;
            8) install_radicale ;;
            9) install_sftpgo ;;
            10) install_syncthing ;;
            11) install_matrix ;;
            12) install_luanti ;;
            13) install_searxng ;;
            14) install_excalidraw ;;
            15) install_etherpad ;;
            16) install_mumble ;;
            17) install_classquiz ;;
            18) install_limesurvey ;;
            19) lang_menu ;;
            0) exit 0 ;;
            *) warn "нет такого пункта" ;;
        esac
    done
}

shopt -s nullglob
mods=("$SCRIPT_DIR"/modules/*.sh)
if [[ ${#mods[@]} -eq 0 ]]; then
    die "модули не найдены"
fi
for m in "${mods[@]}"; do source "$m"; done
shopt -u nullglob

main "$@"
