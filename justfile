# Lista os comandos disponíveis (executa ao digitar 'just').
default:
    @just --list

# Constrói o live e gera o ISO usando o build.conf.
iso:
    @scripts/build-live.sh

# Só constrói a imagem de container do live (sem gerar o ISO).
build:
    @scripts/build-live.sh --live-only

# Só gera o ISO, reaproveitando o live já construído.
create-iso:
    @scripts/build-live.sh --iso-only

# Valida o build.conf (não precisa de root).
check:
    @scripts/build-live.sh --check
