#!/usr/bin/env bash
# ----------------------------------------------------------------------------
# Gera o ISO live a partir do build.conf.
#
# A imagem bootc do usuário é usada como BASE do sistema live. Este script
# apenas monta o container (Anaconda WebUI + suporte a live) e chama o
# image-builder.
#
# Uso:
#   sudo just iso          # constrói o live e gera o ISO
#   sudo just build        # só a imagem de container do live
#   sudo just create-iso   # só o ISO (reaproveita o live já construído)
#   just check             # valida o build.conf (não precisa de root)
#
# Saída: output/<IMAGE_NAME>.iso
# ----------------------------------------------------------------------------
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
OUTPUT_DIR="$ROOT_DIR/output"

MODE="all"

usage() {
    cat <<'EOF'
Uso: scripts/build-live.sh [opção]

  (sem opção)        Constrói o live e gera o ISO.
  --live-only        Constrói apenas a imagem de container do live.
  --iso-only         Gera apenas o ISO, usando o live já construído.
  --check            Valida o build.conf e mostra a configuração.
  -h, --help         Mostra esta ajuda.
EOF
}

erro() {
    echo "ERRO: $*" >&2
    exit 1
}

trim() {
    local valor="$1"
    valor="${valor#"${valor%%[![:space:]]*}"}"
    valor="${valor%"${valor##*[![:space:]]}"}"
    printf '%s' "$valor"
}

for arg in "$@"; do
    case "$arg" in
        --check)                       MODE="check" ;;
        --live-only|--build)           MODE="live" ;;
        --iso-only|--iso|--create-iso) MODE="iso" ;;
        -h|--help)                     usage; exit 0 ;;
        *)
            echo "ERRO: opção desconhecida: $arg" >&2
            echo >&2
            usage >&2
            exit 2
            ;;
    esac
done

# ---------------------------------------------------------------------------
# Localiza e lê o arquivo de configuração
# ---------------------------------------------------------------------------
CONF=""
for candidato in "$ROOT_DIR/build.conf" "$ROOT_DIR/build.env" "$ROOT_DIR/build.yaml"; do
    if [[ -f "$candidato" ]]; then
        CONF="$candidato"
        break
    fi
done
[[ -n "$CONF" ]] || erro "arquivo de configuração não encontrado. Crie build.conf na raiz do repositório."
CONF_NAME="$(basename "$CONF")"

IMAGE_NAME=""
LINK=""
ASSINADA=""
LOGIN_MANAGER="auto"

ler_config() {
    local raw linha chave valor numero=0

    while IFS= read -r raw || [[ -n "$raw" ]]; do
        numero=$((numero + 1))

        linha="${raw%$'\r'}"
        [[ "$linha" =~ ^[[:space:]]*# ]] && continue
        [[ "$linha" =~ ^[[:space:]]*$ ]] && continue

        linha="${linha%%#*}"
        linha="$(trim "$linha")"
        [[ -z "$linha" ]] && continue

        # Aceita CHAVE=valor (formato do template) e CHAVE: valor.
        if [[ "$linha" == *=* ]]; then
            chave="$(trim "${linha%%=*}")"
            valor="$(trim "${linha#*=}")"
        elif [[ "$linha" == *:* ]]; then
            chave="$(trim "${linha%%:*}")"
            valor="$(trim "${linha#*:}")"
        else
            erro "$CONF_NAME, linha $numero: esperava CHAVE=valor (encontrado: '$linha')."
        fi

        # Remove aspas, se houver.
        if [[ "$valor" == \"*\" && "$valor" == *\" ]]; then
            valor="${valor:1:${#valor}-2}"
        elif [[ "$valor" == \'*\' && "$valor" == *\' ]]; then
            valor="${valor:1:${#valor}-2}"
        fi

        case "$chave" in
            IMAGE_NAME)                   IMAGE_NAME="$valor" ;;
            LINK_DA_IMAGEM_PERSONALIZADA) LINK="$valor" ;;
            ASSINADA_COM_CONSIG)          ASSINADA="${valor,,}" ;;
            GERENCIADOR_DE_LOGIN)         LOGIN_MANAGER="${valor,,}" ;;
            *)
                erro "$CONF_NAME, linha $numero: chave desconhecida '$chave'. Use IMAGE_NAME, LINK_DA_IMAGEM_PERSONALIZADA, ASSINADA_COM_CONSIG e GERENCIADOR_DE_LOGIN."
                ;;
        esac
    done < "$CONF"
}

validar() {
    ler_config

    [[ -n "$IMAGE_NAME" ]] || erro "defina IMAGE_NAME em $CONF_NAME."
    if [[ ! "$IMAGE_NAME" =~ ^[a-z0-9][a-z0-9._-]*$ ]]; then
        erro "IMAGE_NAME inválido: '$IMAGE_NAME'. Use letras minúsculas, números, ponto, hífen e sublinhado."
    fi

    [[ -n "$LINK" ]] || erro "defina LINK_DA_IMAGEM_PERSONALIZADA em $CONF_NAME."
    [[ "$LINK" != *[[:space:]]* ]] || erro "o link da imagem não pode conter espaços."
    [[ "$LINK" == */* ]] || erro "use o link completo, com registro e repositório (ex.: ghcr.io/usuario/imagem:latest)."
    if [[ ! "$LINK" =~ @sha256:[a-f0-9]{64}$ && ! "$LINK" =~ :[A-Za-z0-9_][A-Za-z0-9._-]*$ ]]; then
        erro "o link da imagem precisa terminar com uma tag (:latest) ou um digest (@sha256:...)."
    fi

    case "$ASSINADA" in
        true|false) ;;
        *) erro "ASSINADA_COM_CONSIG deve ser true ou false (valor: '$ASSINADA')." ;;
    esac

    case "$LOGIN_MANAGER" in
        auto|gdm|sddm|lightdm|lxdm|plasmalogin|greetd|cosmic-greeter) ;;
        *) erro "GERENCIADOR_DE_LOGIN inválido: '$LOGIN_MANAGER'. Use auto, gdm, sddm, lightdm, lxdm, plasmalogin, greetd ou cosmic-greeter." ;;
    esac
}

exigir_root() {
    [[ "$(id -u)" -eq 0 ]] || erro "execute com root/sudo. Exemplo: sudo just iso"
}

exigir_podman() {
    command -v podman >/dev/null 2>&1 || \
        erro "podman não encontrado. Instale com: sudo dnf install -y podman"
}

# ---------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------
LIVE_IMAGE=""

construir_live() {
    exigir_podman
    LIVE_IMAGE="localhost/bootc-live-${IMAGE_NAME}:latest"

    echo "→ Construindo o live a partir da SUA imagem bootc"
    echo "   imagem base (precisa ter ambiente gráfico): $LINK"
    echo "   gerenciador de login:                       $LOGIN_MANAGER"
    echo "   exige assinatura na instalação:             $ASSINADA"
    echo "   imagem do live:                             $LIVE_IMAGE"
    echo

    podman build \
        --security-opt label=disable \
        -t "$LIVE_IMAGE" \
        --build-arg "CONTAINER_NAME=$LINK" \
        --build-arg "ENFORCE_SIGPOLICY=$ASSINADA" \
        --build-arg "LOGIN_MANAGER=$LOGIN_MANAGER" \
        -f "$ROOT_DIR/Containerfile" \
        "$ROOT_DIR"
}

gerar_iso() {
    [[ -n "$LIVE_IMAGE" ]] || LIVE_IMAGE="localhost/bootc-live-${IMAGE_NAME}:latest"
    mkdir -p "$OUTPUT_DIR"

    echo
    echo "→ Gerando o ISO live a partir de $LIVE_IMAGE"
    echo

    if command -v image-builder >/dev/null 2>&1; then
        image-builder build \
            --bootc-ref "$LIVE_IMAGE" \
            --bootc-default-fs ext4 \
            --output-dir "$OUTPUT_DIR" \
            --output-name "$IMAGE_NAME" \
            bootc-generic-iso || erro "falha ao gerar o ISO."
    else
        echo "image-builder não está instalado; usando o container oficial."
        exigir_podman
        podman run --privileged --rm --pull=newer \
            --security-opt label=disable \
            -v /var/lib/containers/storage:/var/lib/containers/storage \
            -v "$OUTPUT_DIR:/output" \
            ghcr.io/osbuild/image-builder-cli:latest \
            build \
            --bootc-ref "$LIVE_IMAGE" \
            --bootc-default-fs ext4 \
            --output-dir /output \
            --output-name "$IMAGE_NAME" \
            bootc-generic-iso || erro "falha ao gerar o ISO."
    fi

    local iso
    iso="$(find "$OUTPUT_DIR" -type f -name '*.iso' -printf '%T@ %p\n' 2>/dev/null \
        | sort -n | tail -n1 | cut -d' ' -f2- || true)"
    [[ -n "$iso" && -f "$iso" ]] || erro "o build terminou, mas nenhum .iso foi encontrado em $OUTPUT_DIR."

    local destino="$OUTPUT_DIR/$IMAGE_NAME.iso"
    if [[ "$iso" != "$destino" ]]; then
        mv -f "$iso" "$destino"
    fi

    if [[ -n "${SUDO_USER:-}" ]] && id -u "$SUDO_USER" >/dev/null 2>&1; then
        chown -R "$SUDO_USER:$(id -gn "$SUDO_USER")" "$OUTPUT_DIR" 2>/dev/null || true
    fi

    echo
    echo "ISO gerado: $destino"
    echo "Imagem base do live (e imagem instalada por ele): $LINK"
}

# ---------------------------------------------------------------------------
# Execução
# ---------------------------------------------------------------------------
validar

if [[ "$MODE" == "check" ]]; then
    echo "$CONF_NAME válido:"
    echo "  IMAGE_NAME=$IMAGE_NAME"
    echo "  LINK_DA_IMAGEM_PERSONALIZADA=$LINK"
    echo "  GERENCIADOR_DE_LOGIN=$LOGIN_MANAGER"
    echo "  ASSINADA_COM_CONSIG=$ASSINADA"
    echo "  saída: output/$IMAGE_NAME.iso"
    echo
    echo "AVISO: a imagem acima é a BASE do live e precisa ter ambiente gráfico"
    echo "       (GNOME, KDE, XFCE, ...). Este projeto não instala o desktop."
    echo "       A sessão gráfica será detectada automaticamente na imagem."
    exit 0
fi

exigir_root

case "$MODE" in
    live)
        construir_live
        echo
        echo "Imagem do live pronta: $LIVE_IMAGE"
        echo "Para gerar o ISO: sudo just create-iso"
        ;;
    iso)
        gerar_iso
        ;;
    all)
        construir_live
        gerar_iso
        ;;
esac
