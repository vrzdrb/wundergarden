#!/usr/bin/env bash
SYNCTHING_DATA="$DATA_DIR/syncthing"

# fallback если скрипт запущен не через wundergarden.sh
command -v rm_site >/dev/null 2>&1 || rm_site() {
  rm -f "$CONFIG_ROOT/config/nginx/conf.d/${1}.conf"
  nginx -s reload 2>/dev/null || true
}
command -v reload_nginx >/dev/null 2>&1 || reload_nginx() {
  nginx -s reload 2>/dev/null || true
}

# ===========================================================================
# Публикация порта синхронизации 22000/tcp+udp.
# Состояние хранится в .env: SYNCTHING_PUBLISH_SYNC=true|false.
# Рендерер — единственная точка правки compose: его вызывает и gen_compose()
# из 00-docker.sh (все модули загружаются до main, порядок определений не важен),
# и переключатель в меню. Поэтому перегенерация compose не откатывает выбор.
# ===========================================================================

# Печатает $COMPOSE_FILE с приведённой к $1 публикацией 22000 (файл не меняет).
# Идемпотентно: повторный прогон с тем же $1 даёт байт-в-байт тот же текст.
# Отступы внутри print — отступы YAML (4 и 6 пробелов), менять нельзя.
syncthing_render_compose_ports() {
  local want="${1:-true}"
  awk -v want="$want" '
    function emit_on() {
      print "      - \"22000:22000/tcp\""
      print "      - \"22000:22000/udp\""
    }
    function emit_off() {
      print "      # syncthing: 22000/tcp+udp не публикуется (SYNCTHING_PUBLISH_SYNC=false)"
    }
    BEGIN { if (want != "false") want = "true"; in_st = 0; in_p = 0; done = 0 }
    {
      if (in_st && ($0 ~ /^  [^[:space:]]/ || $0 ~ /^[^[:space:]]/)) {
        if (want == "true" && !done) { print "    ports:"; emit_on(); done = 1 }
        in_st = 0; in_p = 0
      }
      if (!in_st && $0 ~ /^  syncthing:[[:space:]]*$/) { in_st = 1; print; next }
      if (in_st) {
        if ($0 ~ /^    ports:[[:space:]]*$/) {
          in_p = 1; print
          if (!done) { if (want == "true") emit_on(); else emit_off(); done = 1 }
          next
        }
        if (in_p) {
          if ($0 ~ /^    [^[:space:]]/) in_p = 0
          else if ($0 ~ /22000:22000\/(tcp|udp)/) next
          else if ($0 ~ /^[[:space:]]*# syncthing: 22000/) next
        }
      }
      print
    }
    END { if (in_st && want == "true" && !done) { print "    ports:"; emit_on() } }
  ' "$COMPOSE_FILE"
}

# Что записано в compose: true|false|partial|unknown
syncthing_compose_publish() {
  [[ -f "$COMPOSE_FILE" ]] || { echo "unknown"; return 0; }
  awk '
    /^  syncthing:[[:space:]]*$/ { seen = 1; in_st = 1; next }
    in_st && (/^  [^[:space:]]/ || /^[^[:space:]]/) { in_st = 0; in_p = 0 }
    in_st && /^    ports:[[:space:]]*$/ { in_p = 1; next }
    in_p && /^    [^[:space:]]/ { in_p = 0 }
    in_p && /22000:22000\/tcp/ { tcp = 1 }
    in_p && /22000:22000\/udp/ { udp = 1 }
    END {
      if (!seen) print "unknown"
      else if (tcp && udp) print "true"
      else if (tcp || udp) print "partial"
      else print "false"
    }
  ' "$COMPOSE_FILE"
}

syncthing_container_id() {
  docker compose -f "$COMPOSE_FILE" ps -q syncthing 2>/dev/null | head -n1 || true
}

syncthing_running() {
  local id
  id="$(syncthing_container_id)"
  [[ -n "$id" ]] && return 0
  docker ps --format '{{.Names}}' 2>/dev/null | grep -qE '(^|[-_])syncthing(-[0-9]+)?$'
}

# Фактическая публикация 22000 у живого контейнера: true|false|partial|absent.
# Образ EXPOSE-ит 22000, поэтому непубликованные порты (null) отфильтрованы.
syncthing_live_publish() {
  local id ports
  id="$(syncthing_container_id)"
  [[ -n "$id" ]] || { echo "absent"; return 0; }
  ports="$(docker inspect -f '{{range $p, $b := .NetworkSettings.Ports}}{{if $b}}{{$p}} {{end}}{{end}}' "$id" 2>/dev/null || true)"
  if grep -q '22000/tcp' <<<"$ports" && grep -q '22000/udp' <<<"$ports"; then
    echo "true"
  elif grep -qE '22000/(tcp|udp)' <<<"$ports"; then
    echo "partial"
  else
    echo "false"
  fi
}

syncthing_publish_label() {
  case "$1" in
    true)    echo "опубликован" ;;
    false)   echo "не публикуется" ;;
    partial) echo "опубликован частично (один протокол)" ;;
    absent)  echo "контейнер не запущен" ;;
    *)       echo "не задан" ;;
  esac
}

# UFW-правила 22000 следуют за публикацией. Идемпотентно.
syncthing_ufw_sync_ports() {
  local want="${1:-true}"
  command -v ufw >/dev/null 2>&1 || return 0
  if [[ "$want" == "true" ]]; then
    ufw status 2>/dev/null | grep -q "22000/tcp" \
      || ufw allow 22000/tcp comment 'Syncthing sync' >/dev/null 2>&1 \
      || warn "UFW: не удалось открыть 22000/tcp"
    ufw status 2>/dev/null | grep -q "22000/udp" \
      || ufw allow 22000/udp comment 'Syncthing sync' >/dev/null 2>&1 \
      || warn "UFW: не удалось открыть 22000/udp"
  else
    ufw delete allow 22000/tcp >/dev/null 2>&1 || true
    ufw delete allow 22000/udp >/dev/null 2>&1 || true
  fi
  ufw reload >/dev/null 2>&1 || true
}

# Идемпотентно применяет состояние публикации 22000/tcp+udp.
# $1 — true|false; $2 — "stage": только compose/.env/UFW, без пересоздания
# (первый деплой, где up -d выполняется ниже по коду).
syncthing_apply_publish() {
  local want="${1:-true}" mode="${2:-apply}"
  [[ "$want" == "false" ]] || want="true"
  [[ -f "$COMPOSE_FILE" ]] || { warn "не найден $COMPOSE_FILE — сначала пункт 2 (подготовка)"; return 1; }

  local tmp bak changed=0
  tmp="$(mktemp)"; bak="$(mktemp)"
  if ! syncthing_render_compose_ports "$want" > "$tmp"; then
    rm -f "$tmp" "$bak"
    warn "не удалось обработать $COMPOSE_FILE"
    return 1
  fi
  if cmp -s "$tmp" "$COMPOSE_FILE"; then
    log "compose: публикация 22000 уже в состоянии '$want' — правки не нужны"
  else
    cp -a "$COMPOSE_FILE" "$bak"
    cat "$tmp" > "$COMPOSE_FILE"
    if ! docker compose -f "$COMPOSE_FILE" config >/dev/null 2>&1; then
      cat "$bak" > "$COMPOSE_FILE"
      rm -f "$tmp" "$bak"
      warn "docker compose config отверг изменения — откат к прежнему compose"
      return 1
    fi
    changed=1
    log "compose: публикация 22000 -> $want"
  fi
  rm -f "$tmp" "$bak"

  update_env SYNCTHING_PUBLISH_SYNC "$want"
  export SYNCTHING_PUBLISH_SYNC="$want"
  syncthing_ufw_sync_ports "$want"
  [[ "$mode" == "stage" ]] && return 0

  local live after
  live="$(syncthing_live_publish)"
  if [[ $changed -eq 0 && "$live" == "$want" ]]; then
    log "Контейнер уже соответствует состоянию ($(syncthing_publish_label "$want")) — пересоздание не требуется"
    return 0
  fi
  [[ "$live" != "absent" ]] && warn "Контейнер syncthing будет пересоздан: синхронизация прервётся на несколько секунд"
  if ! docker compose -f "$COMPOSE_FILE" up -d --force-recreate syncthing; then
    warn "не удалось пересоздать syncthing"
    return 1
  fi
  after="$(syncthing_live_publish)"
  if [[ "$after" == "$want" ]]; then
    log "Порт 22000 tcp/udp: $(syncthing_publish_label "$want")"
  else
    warn "После пересоздания: $(syncthing_publish_label "$after"); ожидалось: $(syncthing_publish_label "$want")"
  fi
  return 0
}

syncthing_ports_menu() {
  if [[ ! -d "$SYNCTHING_DATA" ]]; then
    warn "Syncthing не установлен — сначала пункт 1"
    read -rp "Enter — продолжить " _ || true
    return 0
  fi
  [[ -f "$ENV_FILE" ]] && load_env
  clear
  echo "${c_mag}=== Порт синхронизации 22000 (tcp/udp) ===${c_off}"
  echo "${c_txt}  в compose:    $(syncthing_publish_label "$(syncthing_compose_publish)")${c_off}"
  echo "${c_txt}  в контейнере: $(syncthing_publish_label "$(syncthing_live_publish)")${c_off}"
  echo ""
  echo "${c_txt}Опубликован — пиры подключаются к серверу напрямую (22000 доступен извне).${c_off}"
  echo "${c_txt}Не публикуется — только исходящие: к пирам с доступным адресом или через relay.${c_off}"
  echo ""
  echo "${c_txt}1. Открыть 22000 (публиковать tcp+udp)${c_off}"
  echo "${c_txt}2. Закрыть 22000 (не публиковать)${c_off}"
  echo "${c_txt}0. Назад${c_off}"
  local c
  read -rp "Номер: " c || true
  case "$c" in
    1) syncthing_apply_publish true || true ;;
    2) syncthing_apply_publish false || true ;;
    0) return 0 ;;
    *) warn "нет такого пункта" ;;
  esac
  read -rp "Enter — продолжить " _ || true
}

install_syncthing() {
  ensure_prepared
  check_dependencies
  log "=== Syncthing ==="
  local gui_mode="local" gui_user="${SYNCTHING_GUI_AUTH:-admin:changeme}" gui_pass="" \
    devname="$(hostname)" syncdir="${SYNCTHING_SYNC_DIR:-$CONFIG_ROOT/data/syncthing/sync}" SUB_SYNC="${SUB_SYNC:-sync.$DOMAIN}" \
    rescan="${SYNCTHING_RESCAN:-3600}"
  gui_pass="${gui_user#*:}"; gui_user="${gui_user%%:*}"
  local publish="${SYNCTHING_PUBLISH_SYNC:-true}"
  [[ "$publish" == "false" ]] || publish="true"
  # GUI слушает только loopback и отдаёт plain HTTP; авторизация — STGUIAUTH.
  # local: только SSH-туннель; public: сайт на nginx:8443 (TLS на nginx);
  # proxy: SNI-маршрут stream -> xray REALITY (VLESS терминирует xray;
  # браузеров xray пробрасывает в dest 127.0.0.1:8443 — тот же сайт nginx)
  local proxy_port="${SYNCTHING_PROXY_PORT:-7443}"
  local gui_port="${SYNCTHING_GUI_BIND##*:}"
  [[ "$gui_port" =~ ^[0-9]+$ ]] || gui_port="8384"
  if [[ -f "$CONFIG_ROOT/config/nginx/stream.d/61-sync-proxy.conf" ]]; then
    gui_mode="proxy"
  elif [[ -n "${SUB_SYNC:-}" ]]; then
    gui_mode="public"
  fi
  while true; do
    local gui_descr="только localhost (SSH-туннель)"
    [[ "$gui_mode" == "public" ]] && gui_descr="субдомен https://$SUB_SYNC (через nginx)"
    [[ "$gui_mode" == "proxy" ]] && gui_descr="субдомен https://$SUB_SYNC (через прокси 127.0.0.1:$proxy_port)"
    local pub_descr="опубликован (входящие соединения пиров)"
    [[ "$publish" == "true" ]] || pub_descr="не публикуется (только исходящие соединения)"
    clear
    cat <<SUM
${c_mag} --- Настройки Syncthing ---${c_off}
${c_num}1.${c_off} ${c_txt}GUI: $gui_descr${c_off}
${c_num}2.${c_off} ${c_txt}Логин/пароль GUI: $gui_user /${c_off}
${c_num}3.${c_off} ${c_txt}Имя устройства: $devname${c_off}
${c_num}4.${c_off} ${c_txt}Папка синхронизации по умолчанию: $syncdir${c_off}
${c_num}5.${c_off} ${c_txt}Интервал пересборки папки: ${rescan} с${c_off}
${c_num}6.${c_off} ${c_txt}Порт GUI (loopback): $gui_port${c_off}
${c_num}7.${c_off} ${c_txt}Порт 22000 tcp/udp: $pub_descr${c_off}
${c_num}8.${c_off} ${c_txt}Логи${c_off}
${c_num}9.${c_off} ${c_txt}Установить${c_off}
${c_num}10.${c_off} ${c_txt}Удалить${c_off}
${c_num}0.${c_off} ${c_txt}Назад${c_off}
SUM
    read -rp "$(_t PROMPT_SETTINGS)" c || true
    case "$c" in
      1)
        echo "${c_txt} 1) только localhost — GUI через SSH-туннель (безопаснее)${c_off}"
        echo "${c_txt} 2) субдомен напрямую через nginx (HTTPS терминирует nginx)${c_off}"
        echo "${c_txt} 3) субдомен через промежуточный прокси xray REALITY (для браузеров TLS терминирует nginx:8443)${c_off}"
        case "$(ask "1/2/3" "1")" in
          2) gui_mode="public"
            local sub_in
            sub_in="$(ask "Поддомен GUI (без домена)" "${SUB_SYNC%%.*}")"
            [[ "$sub_in" == *.* ]] && SUB_SYNC="$sub_in" || SUB_SYNC="$sub_in.$DOMAIN"
            update_env SUB_SYNC "$SUB_SYNC"; dns_hint "$SUB_SYNC" ;;
          3) gui_mode="proxy"
            local sub_in
            sub_in="$(ask "Поддомен GUI (без домена)" "${SUB_SYNC%%.*}")"
            [[ "$sub_in" == *.* ]] && SUB_SYNC="$sub_in" || SUB_SYNC="$sub_in.$DOMAIN"
            update_env SUB_SYNC "$SUB_SYNC"; dns_hint "$SUB_SYNC"
            proxy_port="$(ask "Порт inbound промежуточного прокси xray на loopback (на него nginx направит SNI)" "$proxy_port")"
            update_env SYNCTHING_PROXY_PORT "$proxy_port" ;;
          *) gui_mode="local" ;;
        esac ;;
      2)
        gui_user="$(ask "Логин GUI" "$gui_user")"
        while :; do
          gui_pass="$(ask "Пароль GUI (Enter — сгенерировать; без символа ':')" "$(gen_pass)")"
          [[ "$gui_pass" != *:* ]] && break
          warn "пароль не должен содержать ':' — это разделитель в STGUIAUTH"
        done ;;
      3) devname="$(ask "Имя устройства (видят пиры при синхронизации)" "$devname")" ;;
      4) syncdir="$(ask "Хост-путь папки (сюда кладите .kdbx от KeePass)" "$syncdir")" ;;
      5)
        echo "${c_txt}Как часто Syncthing сканирует папку на изменения.${c_off}"
        echo "${c_txt}0 — только события файловой системы (самый экономный, на Linux надёжен);${c_off}"
        echo "${c_txt}3600 — раз в час (дефолт); значения ниже — чаще сканирование и больше CPU на больших папках.${c_off}"
        local rs; rs="$(ask "Интервал, секунд" "$rescan")"
        [[ "$rs" =~ ^[0-9]+$ ]] && rescan="$rs" || warn "нужно число — оставляю $rescan" ;;
      6)
        local gp; gp="$(ask "Порт GUI на 127.0.0.1 (dest для промежуточного прокси)" "$gui_port")"
        if [[ "$gp" =~ ^[0-9]+$ && "$gp" -ge 1 && "$gp" -le 65535 ]]; then
          gui_port="$gp"
        else
          warn "некорректный порт — оставляю $gui_port"
        fi ;;
      7)
        echo "${c_txt} 1) публиковать 22000/tcp+udp — пиры подключаются к серверу напрямую${c_off}"
        echo "${c_txt}    (порт должен быть доступен извне: проброс на роутере / правило UFW)${c_off}"
        echo "${c_txt} 2) не публиковать — сервер сам ходит к пирам и через relay;${c_off}"
        echo "${c_txt}    входящие подключения невозможны, порт на хосте не слушается${c_off}"
        local pc
        pc="$(ask "1/2" "$([[ "$publish" == "true" ]] && echo 1 || echo 2)")"
        case "$pc" in
          2) publish="false" ;;
          *) publish="true" ;;
        esac
        # Если Syncthing уже развёрнут — применяем сразу, идемпотентно.
        if [[ -d "$SYNCTHING_DATA" && -n "$(syncthing_container_id)" ]]; then
          syncthing_apply_publish "$publish" || true
          read -rp "Enter — продолжить " _ || true
        fi ;;
      8) logs_menu syncthing ;;
      9) break ;;
      10) remove_syncthing || true; return 0 ;;
      0) return 0 ;;
      *) warn "нет такого пункта" ;;
    esac
  done
  update_env SYNCTHING_GUI_AUTH "$gui_user:$gui_pass"
  update_env SYNCTHING_GUI_BIND "127.0.0.1:$gui_port"
  update_env SYNCTHING_SYNC_DIR "$syncdir"; update_env SYNCTHING_RESCAN "$rescan"
  mkdir -p "$syncdir" "$DATA_DIR/syncthing"
  chown -R 1000:1000 "$syncdir" "$DATA_DIR/syncthing" 2>/dev/null || true
  # Порты синхронизации в UFW: 22000 следует за выбранной публикацией
  require_cmd ufw ufw
  syncthing_ufw_sync_ports "$publish"
  ufw status 2>/dev/null | grep -q "21027/udp" || ufw allow 21027/udp comment 'Syncthing discovery' >/dev/null 2>&1 && log "UFW: порт 21027/udp открыт" || warn "Ошибка UFW"
  ufw reload >/dev/null 2>&1 || true
  # compose приводим к выбранному состоянию ДО первого up -d: контейнер сразу
  # создаётся с нужной публикацией, без лишнего пересоздания.
  syncthing_apply_publish "$publish" stage || die "не удалось применить настройку публикации порта 22000"
  docker compose -f "$COMPOSE_FILE" up -d syncthing
  # Официальный образ хранит конфиг в /var/syncthing/config ->
  # на хосте это $DATA_DIR/syncthing/config/config.xml (старое расположение тоже учитываем)
  local st_cfg="$DATA_DIR/syncthing/config/config.xml"
  [[ -f "$DATA_DIR/syncthing/config.xml" ]] && st_cfg="$DATA_DIR/syncthing/config.xml"
  # Ожидание инициализации Syncthing (до 30 секунд)
  log "Ожидание инициализации Syncthing..."
  for i in {1..15}; do
    if [[ -f "$st_cfg" ]]; then
      log "config.xml найден (попытка $i/15): $st_cfg"
      break
    fi
    sleep 2
  done
  # GUI должен отдавать plain HTTP — TLS терминирует nginx/промежуточный прокси.
  # Иначе за прокси браузер получает self-signed сертификат Syncthing.
  if [[ -f "$st_cfg" ]] && grep -q 'tls="true"' "$st_cfg"; then
    sed -i 's|tls="true"|tls="false"|' "$st_cfg"
    docker compose -f "$COMPOSE_FILE" restart syncthing
    log "TLS в GUI отключён, контейнер перезапущен"
  fi
  local key devid
  key=$(grep -oPm1 '(?<=<apikey>)[^<]+' "$st_cfg" 2>/dev/null || true)
  if [[ -n "$key" ]]; then
    # Ждём готовности API (до 20 секунд)
    log "Ожидание готовности API Syncthing..."
    for i in {1..10}; do
      if curl -s -m 2 -H "X-API-Key: $key" http://127.0.0.1:$gui_port/rest/system/version >/dev/null 2>&1; then
        log "API готов (попытка $i/10)"
        break
      fi
      sleep 2
    done
    devid=$(curl -s -m 5 -H "X-API-Key: $key" http://127.0.0.1:$gui_port/rest/config/devices \
      | grep -oE '[A-Z0-9]{7}(-[A-Z0-9]{7}){7}' | head -1)
    if [[ -n "$devid" ]]; then
      curl -s -m 5 -o /dev/null -X PATCH -H "X-API-Key: $key" -H 'Content-Type: application/json' \
        "http://127.0.0.1:$gui_port/rest/config/devices/$devid" -d "{\"name\":\"$devname\"}" \
        && log "Имя устройства: $devname" || warn "Имя устройства не применилось — задайте в GUI."
    else
      warn "Device ID не получен — имя задайте в GUI."
    fi
  else
    warn "API key не получен — настройте имя устройства вручную в GUI"
  fi
  if [[ -n "$key" ]]; then
    local fid
    while IFS= read -r fid; do
      [[ -z "$fid" ]] && continue
      curl -s -m 5 -o /dev/null -X PATCH -H "X-API-Key: $key" -H 'Content-Type: application/json' \
        "http://127.0.0.1:$gui_port/rest/config/folders/$fid" -d "{\"rescanIntervalS\":$rescan}" \
        || warn "не удалось применить интервал к папке '$fid' — задайте в GUI (Folder -> Advanced)"
    done < <(curl -s -m 5 -H "X-API-Key: $key" http://127.0.0.1:$gui_port/rest/config/folders \
      | grep -oE '"id"[[:space:]]*:[[:space:]]*"[^"]+"' | sed -E 's/.*"id"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/')
  fi
  local map_file="$CONFIG_ROOT/config/nginx/stream.d/00-map.conf"
  local proxy_conf="$CONFIG_ROOT/config/nginx/stream.d/61-sync-proxy.conf"
  if [[ "$gui_mode" == "public" ]]; then
    # Единственный слой авторизации — STGUIAUTH самого Syncthing
    # (защищает GUI и через субдомен, и через SSH-туннель)
    rm -f "$proxy_conf"
    sed -i "/stream_syncthing;/d" "$map_file" 2>/dev/null || true
    add_site 60-sync "server {
  listen 127.0.0.1:8443 ssl;
  server_name $SUB_SYNC;
  ssl_certificate     $CONFIG_ROOT/config/nginx/certs/fullchain.pem;
  ssl_certificate_key $CONFIG_ROOT/config/nginx/certs/privkey.pem;
  location / {
    proxy_pass http://127.0.0.1:$gui_port;
    include $CONFIG_ROOT/config/nginx/proxy_common.conf;
  }
}"
  elif [[ "$gui_mode" == "proxy" ]]; then
    # Сайт на 8443 ОБЯЗАТЕЛЕН: браузер — не-REALITY клиент, xray пробрасывает
    # его handshake в dest, поэтому TLS с валидным сертификатом терминирует nginx.
    add_site 60-sync "server {
  listen 127.0.0.1:8443 ssl;
  server_name $SUB_SYNC;
  ssl_certificate     $CONFIG_ROOT/config/nginx/certs/fullchain.pem;
  ssl_certificate_key $CONFIG_ROOT/config/nginx/certs/privkey.pem;
  location / {
    proxy_pass http://127.0.0.1:$gui_port;
    include $CONFIG_ROOT/config/nginx/proxy_common.conf;
  }
}"
    # SNI-маршрут stream: sync.$DOMAIN -> промежуточный прокси на loopback
    printf 'upstream stream_syncthing { server 127.0.0.1:%s; }\n' "$proxy_port" > "$proxy_conf"
    sed -i "/stream_syncthing;/d" "$map_file" 2>/dev/null || true
    sed -i "s|^    default web_tls;|    $SUB_SYNC stream_syncthing;\n    default web_tls;|" "$map_file"
    nginx -t >/dev/null 2>&1 && reload_nginx || die "ошибка конфигурации nginx (stream-маршрут)"
  else
    rm -f "$CONFIG_ROOT/config/nginx/conf.d/60-sync.conf" "$proxy_conf"
    sed -i "/stream_syncthing;/d" "$map_file" 2>/dev/null || true
    reload_nginx
  fi
  # Вывод параметров подключения
  local gui_via="публичный доступ"
  [[ "$gui_mode" == "proxy" ]] && gui_via="через промежуточный прокси 127.0.0.1:$proxy_port"
  local ports_line="Порты: 22000 tcp/udp (опубликованы) + 21027/udp (UFW)"
  local -a pub_note=()
  if [[ "$publish" == "true" ]]; then
    pub_note=("  Входящие подключения пиров к серверу возможны (22000/tcp+udp)")
  else
    ports_line="Порты: 22000 tcp/udp НЕ публикуются + 21027/udp (UFW)"
    pub_note=(
      "  22000 не опубликован: входящие подключения невозможны."
      "  Синхронизация — исходящие соединения к пирам и/или через relay."
      "  Включить публикацию: меню Syncthing -> пункт 7.")
  fi
  if [[ "$gui_mode" != "local" ]]; then
    local dest_lines=()
    [[ "$gui_mode" == "proxy" ]] && dest_lines+=(
      "  xray: SNI $SUB_SYNC -> inbound 127.0.0.1:$proxy_port (REALITY)"
      "  dest в конфиге xray (fallback для браузеров): 127.0.0.1:8443")
    show_connection_info "Syncthing" \
      "GUI ($gui_via):" \
      "  URL: https://$SUB_SYNC" \
      "  GUI слушает на хосте: 127.0.0.1:$gui_port" \
      "${dest_lines[@]}" \
      "  Логин: $gui_user" \
      "  Пароль: $gui_pass" \
      "" \
      "Папка синхронизации: $syncdir" \
      "$ports_line" \
      "${pub_note[@]}" \
      "" \
      "Рабочая область для создания папок: /var/syncthing" \
      "  Папка синхронизации по умолчанию: /var/syncthing/Sync (= $syncdir на хосте)" \
      "  Метка папки на сервере и клиенте должна совпадать" \
      "  побайтово, включая регистр (например: Sync)" \
      "" \
      "Для синхронизации с другими устройствами:" \
      "  1. Откройте GUI" \
      "  2. Add Remote Device -> обмен Device ID" \
      "  3. Выберите папку для синхронизации"
    log_connection_params "Syncthing" \
      "GUI URL: https://$SUB_SYNC" \
      "GUI на хосте: 127.0.0.1:$gui_port" \
      "${dest_lines[@]}" \
      "Логин: $gui_user" \
      "Пароль: $gui_pass" \
      "Папка: $syncdir" \
      "$ports_line"
  else
    show_connection_info "Syncthing" \
      "GUI (через SSH-туннель):" \
      "  Команда:  ssh -L $gui_port:localhost:$gui_port ${SUDO_USER:-user}@$DOMAIN" \
      "  Затем в браузере: http://localhost:$gui_port" \
      "  Логин: $gui_user" \
      "  Пароль: $gui_pass" \
      "" \
      "Папка синхронизации: $syncdir" \
      "$ports_line" \
      "${pub_note[@]}" \
      "" \
      "Рабочая область для создания папок: /var/syncthing" \
      "  Папка синхронизации по умолчанию: /var/syncthing/Sync (= $syncdir на хосте)" \
      "  Метка папки на сервере и клиенте должна совпадать" \
      "  побайтово, включая регистр (например: Sync)" \
      "" \
      "Для синхронизации с другими устройствами:" \
      "  1. Откройте GUI через SSH-туннель" \
      "  2. Add Remote Device -> обмен Device ID" \
      "  3. Выберите папку для синхронизации"
    log_connection_params "Syncthing" \
      "GUI: ssh -L $gui_port:localhost:$gui_port user@$DOMAIN -> http://localhost:$gui_port" \
      "Логин: $gui_user" \
      "Пароль: $gui_pass" \
      "Папка: $syncdir" \
      "$ports_line"
  fi
}

syncthing_container_logs() {
  docker compose -f "$COMPOSE_FILE" logs --tail 50 -f syncthing 2>/dev/null &
  local pid=$!
  read -rp "Enter — остановить просмотр логов " _ || true
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
}

remove_syncthing() {
  [[ -d "$SYNCTHING_DATA" ]] || { warn "Syncthing не установлен"; read -rp "Enter — продолжить " _ || true; return 1; }
  ask_yn "Удалить Syncthing? Настройки и данные синхронизации будут потеряны." || return 0
  docker compose -f "$COMPOSE_FILE" down --volumes syncthing 2>/dev/null || true
  rm_site 60-sync
  rm -f "$CONFIG_ROOT/config/nginx/stream.d/61-sync-proxy.conf"
  sed -i "/stream_syncthing;/d" "$CONFIG_ROOT/config/nginx/stream.d/00-map.conf" 2>/dev/null || true
  reload_nginx
  ufw delete allow 22000/tcp >/dev/null 2>&1 || true
  ufw delete allow 22000/udp >/dev/null 2>&1 || true
  ufw delete allow 21027/udp >/dev/null 2>&1 || true
  rm -rf "$SYNCTHING_DATA"
  update_env SUB_SYNC ""; update_env SYNCTHING_PROXY_PORT ""
  log "Syncthing удалён"
  read -rp "Enter — продолжить " _ || true
}

syncthing_menu() {
  while true; do
    local st="не установлен"
    if [[ -d "$SYNCTHING_DATA" && -n "$(ls -A "$SYNCTHING_DATA" 2>/dev/null)" ]]; then
      st="не активен"
      if syncthing_running; then
        st="активен"
      fi
    fi
    local live pub
    live="$(syncthing_live_publish)"
    if [[ "$st" == "не установлен" ]]; then
      pub="—"
    elif [[ "$live" == "absent" ]]; then
      pub="$(syncthing_publish_label "$(syncthing_compose_publish)") (по конфигу)"
    else
      pub="$(syncthing_publish_label "$live")"
    fi
    cat <<SUM
${c_mag} --- Syncthing | статус: ${st} | порт 22000: ${pub} ---${c_off}
${c_num}1.${c_off} ${c_txt}Установка / переустановка${c_off}
${c_num}2.${c_off} ${c_txt}Порт 22000 tcp/udp: ${pub} — открыть/закрыть${c_off}
${c_num}3.${c_off} ${c_txt}Логи контейнера (последние 50 строк + реальное время)${c_off}
${c_num}4.${c_off} ${c_txt}Удалить${c_off}
${c_num}0.${c_off} ${c_txt}Назад${c_off}
SUM
    read -rp "$(_t PROMPT_SETTINGS)" c || true
    case "$c" in
      1) install_syncthing ;;
      2) syncthing_ports_menu ;;
      3) syncthing_container_logs ;;
      4) remove_syncthing || true ;;
      0) return 0 ;;
      *) warn "нет такого пункта"; read -rp "Enter — продолжить " _ || true ;;
    esac
  done
}
