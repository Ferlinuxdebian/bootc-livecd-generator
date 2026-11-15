# Define a receita padrão (executa ao digitar 'just')
default:
    just --list

# CONTAINER_NAME é a imagem bootc que será instalada pelo ISO.
# O segundo parâmetro (opcional) é ENFORCE_SIGPOLICY: "true" exige assinatura de
# contêiner; "false" (padrão) aceita imagens assinadas e não assinadas.
#
# Constrói a imagem de container do instalador live (ENFORCE_SIGPOLICY opcional).
build CONTAINER_NAME="quay.io/fedora/fedora-bootc:45" ENFORCE_SIGPOLICY="false":
    @[ "$(id -u)" -eq 0 ] || { echo "Erro: use root/sudo" 1>&2; exit 1; }
    @case "{{ENFORCE_SIGPOLICY}}" in true|false) ;; *) echo "Erro: ENFORCE_SIGPOLICY deve ser true ou false" 1>&2; exit 1;; esac
    @podman build -t localhost/bootc-live-iso-f45:latest \
        --build-arg CONTAINER_NAME={{CONTAINER_NAME}} \
        --build-arg ENFORCE_SIGPOLICY={{ENFORCE_SIGPOLICY}} \
        -f Containerfile .

# Cria o ISO live (GNOME + Anaconda WebUI).
create-iso:
    @[ "$(id -u)" -eq 0 ] || { echo "Erro: use root/sudo" 1>&2; exit 1; }
    @image-builder build \
        --bootc-ref localhost/bootc-live-iso-f45:latest \
        --bootc-default-fs ext4 \
        bootc-generic-iso
