#!/usr/bin/bash
# ----------------------------------------------------------------------------
# Detecta a sessão gráfica da imagem e configura o autologin do liveuser no
# gerenciador de login informado em GERENCIADOR_DE_LOGIN.
#
# Uso:
#   live-login.sh <auto|gdm|sddm|lightdm|lxdm|plasmalogin|greetd|cosmic-greeter>
#
# Executado durante o build do Containerfile. Para testar fora do container,
# defina LIVE_ROOT apontando para uma árvore de arquivos fake.
# ----------------------------------------------------------------------------
set -euo pipefail

ROOT="${LIVE_ROOT:-/}"
[[ "$ROOT" == */ ]] || ROOT="$ROOT/"
MANAGER="${1:-auto}"

log() { echo "→ $*"; }
die() { echo "ERRO: $*" >&2; exit 1; }

case "$MANAGER" in
    auto|gdm|sddm|lightdm|lxdm|plasmalogin|greetd|cosmic-greeter) ;;
    *) die "gerenciador de login inválido: '$MANAGER'. Use auto, gdm, sddm, lightdm, lxdm, plasmalogin, greetd ou cosmic-greeter." ;;
esac

# ---------------------------------------------------------------------------
# Detecção do gerenciador de login
# ---------------------------------------------------------------------------
unit_path() {
    local name="$1"
    if [ -e "${ROOT}usr/lib/systemd/system/${name}.service" ]; then
        printf '/usr/lib/systemd/system/%s.service' "$name"
        return 0
    elif [ -e "${ROOT}lib/systemd/system/${name}.service" ]; then
        printf '/lib/systemd/system/%s.service' "$name"
        return 0
    fi
    return 1
}

detect_manager() {
    local link target base candidate
    for link in \
        "${ROOT}etc/systemd/system/display-manager.service" \
        "${ROOT}usr/lib/systemd/system/display-manager.service"; do
        if [ -L "$link" ] || [ -e "$link" ]; then
            target="$(readlink -f "$link" 2>/dev/null || true)"
            base="$(basename "$target" 2>/dev/null || true)"
            base="${base%.service}"
            case "$base" in
                gdm|sddm|lightdm|lxdm|plasmalogin|greetd|cosmic-greeter)
                    printf '%s' "$base"
                    return 0
                    ;;
            esac
        fi
    done

    for candidate in gdm sddm lightdm lxdm plasmalogin cosmic-greeter greetd; do
        if unit_path "$candidate" >/dev/null 2>&1; then
            printf '%s' "$candidate"
            return 0
        fi
    done
    return 1
}

if [ "$MANAGER" = auto ]; then
    MANAGER="$(detect_manager)" || \
        die "não foi possível detectar o gerenciador de login. Defina GERENCIADOR_DE_LOGIN no build.conf (gdm, sddm, lightdm, ...)."
    log "Gerenciador de login detectado: $MANAGER"
else
    unit_path "$MANAGER" >/dev/null 2>&1 || \
        die "o gerenciador de login '$MANAGER' não está instalado nesta imagem."
    log "Gerenciador de login: $MANAGER"
fi

# ---------------------------------------------------------------------------
# Detecção da sessão gráfica
# ---------------------------------------------------------------------------
declare -A SEEN=()
declare -a SESSIONS=()

add_session() {
    local name="${1%.desktop}"
    [ -n "$name" ] || return 0
    [ -n "${SEEN[$name]:-}" ] && return 0
    SEEN["$name"]=1
    SESSIONS+=("$name")
}

collect_sessions() {
    local dir file
    for dir in "${ROOT}usr/share/wayland-sessions" "${ROOT}usr/share/xsessions"; do
        for file in "$dir"/*.desktop; do
            [ -e "$file" ] || continue
            add_session "$(basename "$file")"
        done
    done
    [ "${#SESSIONS[@]}" -gt 0 ]
}

session_exists() {
    [ -n "${SEEN[$1]:-}" ]
}

config_value() {
    local file="$1" key="$2"
    [ -f "$file" ] || return 1
    sed -nE "s/^[[:space:]]*${key}[[:space:]]*=[[:space:]]*(.*)$/\1/p" "$file" \
        | tail -n 1 \
        | sed -E "s/[[:space:]]*#.*$//; s/^[\"']//; s/[\"']$//"
}

hint_session() {
    local hint="" value file
    case "$MANAGER" in
        sddm)
            for file in "${ROOT}etc/sddm.conf" "${ROOT}etc/sddm.conf.d"/*.conf; do
                [ -f "$file" ] || continue
                value="$(config_value "$file" Session || true)"
                [ -n "$value" ] && hint="$value"
            done
            ;;
        lightdm)
            for file in "${ROOT}etc/lightdm/lightdm.conf" "${ROOT}etc/lightdm/lightdm.conf.d"/*.conf; do
                [ -f "$file" ] || continue
                value="$(config_value "$file" user-session || true)"
                [ -n "$value" ] && hint="$value"
            done
            ;;
        plasmalogin)
            for file in "${ROOT}etc/plasmalogin.conf" "${ROOT}etc/plasmalogin.conf.d"/*.conf; do
                [ -f "$file" ] || continue
                value="$(config_value "$file" Session || true)"
                [ -n "$value" ] && hint="$value"
            done
            ;;
        gdm)
            hint="$(config_value "${ROOT}etc/gdm/custom.conf" FallbackSession || true)"
            ;;
        greetd|cosmic-greeter)
            if [ -f "${ROOT}etc/greetd/cosmic-greeter.toml" ]; then
                hint="cosmic"
            fi
            ;;
    esac
    hint="${hint%.desktop}"
    [ -n "$hint" ] && printf '%s' "$hint"
    return 0
}

choose_session() {
    local hint="$1" candidate
    local -a preferred=()

    if [ -n "$hint" ] && session_exists "$hint"; then
        printf '%s' "$hint"
        return 0
    fi

    case "$MANAGER" in
        gdm)
            preferred=(gnome gnome-xorg gnome-classic mate xfce cinnamon plasma)
            ;;
        sddm)
            preferred=(plasma plasma-wayland mate lxqt xfce cinnamon budgie-desktop cosmic sway miracle-wm i3)
            ;;
        lightdm)
            preferred=(mate xfce cinnamon LXDE lxde lxqt soas gnome)
            ;;
        lxdm)
            preferred=(LXDE lxde mate xfce cinnamon lxqt gnome)
            ;;
        plasmalogin)
            preferred=(plasma plasma-wayland)
            ;;
        greetd|cosmic-greeter)
            preferred=(cosmic)
            ;;
    esac

    for candidate in "${preferred[@]}"; do
        if session_exists "$candidate"; then
            printf '%s' "$candidate"
            return 0
        fi
    done

    printf '%s' "${SESSIONS[0]}"
}

livesys_key() {
    case "$1" in
        gnome|gnome-xorg|gnome-classic|gnome-classic-wayland|gnome-wayland) printf gnome ;;
        plasma|plasma-wayland) printf kde ;;
        mate) printf mate ;;
        xfce) printf xfce ;;
        cinnamon|cinnamon2d) printf cinnamon ;;
        LXDE|lxde) printf lxde ;;
        lxqt|lxqt-wayland) printf lxqt ;;
        budgie-desktop|budgie) printf budgie ;;
        cosmic) printf cosmic ;;
        i3|i3-with-shmlog) printf i3 ;;
        sway) printf sway ;;
        soas) printf soas ;;
        miracle-wm|miraclewm) printf miraclewm ;;
        *) return 1 ;;
    esac
}

collect_sessions || \
    die "a imagem não tem nenhuma sessão gráfica em /usr/share/wayland-sessions ou /usr/share/xsessions."

HINT="$(hint_session)"
SESSION="$(choose_session "$HINT")"
KEY="$(livesys_key "$SESSION")" || \
    die "sessão gráfica '$SESSION' não reconhecida. Use uma sessão suportada pelo livesys (GNOME, KDE, MATE, XFCE, Cinnamon, LXDE, LXQt, Budgie, COSMIC, i3, Sway, SoaS ou MiracleWM)."

[ -f "${ROOT}usr/libexec/livesys/sessions.d/livesys-${KEY}" ] || \
    die "o livesys não tem suporte para a sessão '$KEY' (${ROOT}usr/libexec/livesys/sessions.d/livesys-${KEY} não existe)."

log "Sessão gráfica detectada: $SESSION (livesys: $KEY)"

# ---------------------------------------------------------------------------
# livesys: define a sessão que será configurada no boot
# ---------------------------------------------------------------------------
mkdir -p "${ROOT}etc/sysconfig"
printf 'livesys_session="%s"\n' "$KEY" > "${ROOT}etc/sysconfig/livesys"

# ---------------------------------------------------------------------------
# display-manager.service: usa o gerenciador escolhido
# ---------------------------------------------------------------------------
UNIT_PATH="$(unit_path "$MANAGER")" || \
    die "não encontrei a unit systemd do gerenciador '$MANAGER'."
mkdir -p "${ROOT}etc/systemd/system"
ln -sfn "$UNIT_PATH" "${ROOT}etc/systemd/system/display-manager.service"

# ---------------------------------------------------------------------------
# Autologin do liveuser no gerenciador escolhido
# ---------------------------------------------------------------------------
ini_set() {
    local file="$1" section="$2" key="$3" value="$4"
    mkdir -p "$(dirname "$file")"
    if [ ! -f "$file" ]; then
        printf '[%s]\n%s=%s\n' "$section" "$key" "$value" > "$file"
        return 0
    fi
    awk -v section="$section" -v key="$key" -v value="$value" '
        BEGIN { in_section = 0; found_section = 0; done = 0 }
        /^[[:space:]]*\[/ {
            if (in_section && !done) { print key "=" value; done = 1 }
            line = $0
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
            in_section = (line == "[" section "]")
            if (in_section) found_section = 1
            print
            next
        }
        {
            if (in_section) {
                line = $0
                k = line
                sub(/[[:space:]]*=.*/, "", k)
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", k)
                if (k == key) next
            }
            print
        }
        END {
            if (in_section && !done) { print key "=" value; done = 1 }
            if (!found_section) { print "[" section "]"; print key "=" value }
        }
    ' "$file" > "$file.tmp" && mv "$file.tmp" "$file"
}

case "$MANAGER" in
    gdm)
        ini_set "${ROOT}etc/gdm/custom.conf" daemon AutomaticLoginEnable True
        ini_set "${ROOT}etc/gdm/custom.conf" daemon AutomaticLogin liveuser
        ini_set "${ROOT}etc/gdm/custom.conf" daemon FallbackSession "$SESSION"
        ;;
    sddm)
        SDDM_CONF="${ROOT}etc/sddm.conf.d/99-live-autologin.conf"
        mkdir -p "$(dirname "$SDDM_CONF")"
        printf '[Autologin]\nUser=liveuser\nSession=%s.desktop\nRelogin=false\n' "$SESSION" > "$SDDM_CONF"
        ;;
    lightdm)
        LIGHTDM_CONF="${ROOT}etc/lightdm/lightdm.conf.d/99-live-autologin.conf"
        mkdir -p "$(dirname "$LIGHTDM_CONF")"
        printf '[Seat:*]\nautologin-user=liveuser\nautologin-user-timeout=0\nuser-session=%s\n' "$SESSION" > "$LIGHTDM_CONF"
        ;;
    lxdm)
        ini_set "${ROOT}etc/lxdm/lxdm.conf" base autologin liveuser
        ini_set "${ROOT}etc/lxdm/lxdm.conf" base timeout 0
        case "$SESSION" in
            LXDE|lxde)   SESSION_CMD=/usr/bin/startlxde ;;
            mate)        SESSION_CMD=/usr/bin/mate-session ;;
            xfce)        SESSION_CMD=/usr/bin/startxfce4 ;;
            cinnamon)    SESSION_CMD=/usr/bin/cinnamon-session ;;
            gnome*)      SESSION_CMD=/usr/bin/gnome-session ;;
            lxqt*)       SESSION_CMD=/usr/bin/startlxqt ;;
            *)           SESSION_CMD="" ;;
        esac
        [ -n "$SESSION_CMD" ] && \
            ini_set "${ROOT}etc/lxdm/lxdm.conf" base session "$SESSION_CMD"
        ;;
    plasmalogin)
        ini_set "${ROOT}etc/plasmalogin.conf" Autologin User liveuser
        ini_set "${ROOT}etc/plasmalogin.conf" Autologin Session "$SESSION.desktop"
        ;;
    greetd|cosmic-greeter)
        # O livesys-cosmic grava [initial_session] em /etc/greetd/cosmic-greeter.toml
        # no boot. Para outras sessões, o greetd precisaria de configuração manual.
        [ "$KEY" = cosmic ] || \
            die "'$MANAGER' só é configurado automaticamente para COSMIC."
        ;;
esac

log "Autologin configurado para liveuser em $MANAGER (sessão $SESSION)."
