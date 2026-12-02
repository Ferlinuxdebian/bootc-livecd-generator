# ----------------------------------------------------------------------------
# Container MÍNIMO do live.
#
# A base é a PRÓPRIA imagem bootc do usuário (LINK_DA_IMAGEM_PERSONALIZADA).
# Nada da área de trabalho é reinstalado: o live herda o GNOME/KDE/XFCE etc.
# que já existe na imagem. Aqui só entram o Anaconda WebUI e o suporte a live.
#
# ⚠️  A imagem base PRECISA ter ambiente gráfico. Sem GNOME/KDE/XFCE (ou
#     outro desktop), o live não abre o instalador. O build falha de
#     propósito nesse caso, com uma mensagem explicando o problema.
# ----------------------------------------------------------------------------
ARG CONTAINER_NAME=quay.io/fedora/fedora-bootc:45
FROM ${CONTAINER_NAME}

# Redeclarado para uso nos RUNs abaixo.
ARG CONTAINER_NAME

# Quando "true", exige a política de assinaturas de contêiner na instalação
# (equivalente a --enforce-container-sigpolicy no bootc install).
ARG ENFORCE_SIGPOLICY=false

# Sessão gráfica que o livesys deve configurar (gnome, kde, xfce, ...).
ARG LIVESYS_SESSION=gnome

# ---------------------------------------------------------------------------
# Verificação do ambiente gráfico
# ---------------------------------------------------------------------------
# Falha cedo (com mensagem clara) se a imagem não tiver um desktop instalado.
# Procura arquivos de sessão em /usr/share/wayland-sessions e/ou
# /usr/share/xsessions, que existem em qualquer ambiente gráfico real.
RUN found=0; \
    for dir in /usr/share/wayland-sessions /usr/share/xsessions; do \
        for file in "$dir"/*.desktop; do \
            [ -e "$file" ] && found=1; \
        done; \
    done; \
    if [ "$found" -eq 0 ]; then \
        echo "" >&2; \
        echo "==============================================================" >&2; \
        echo " ERRO: a imagem bootc não tem ambiente gráfico." >&2; \
        echo "" >&2; \
        echo " Este projeto gera um LIVE a partir da sua imagem, então ela" >&2; \
        echo " precisa ter GNOME, KDE, XFCE ou outro desktop já instalado." >&2; \
        echo " Instale a área de trabalho na imagem e gere o live novamente." >&2; \
        echo "==============================================================" >&2; \
        echo "" >&2; \
        exit 1; \
    fi

# ---------------------------------------------------------------------------
# Sessão do livesys
# ---------------------------------------------------------------------------
RUN case "$LIVESYS_SESSION" in \
        budgie|cinnamon|cosmic|gnome|i3|kde|lxde|lxqt|mate|miraclewm|soas|sway|xfce) ;; \
        *) \
            echo "ERRO: LIVESYS_SESSION inválida: '$LIVESYS_SESSION'." >&2; \
            echo "Use uma sessão existente na imagem (gnome, kde, xfce, ...)." >&2; \
            exit 1; \
        ;; \
    esac

# ---------------------------------------------------------------------------
# Anaconda WebUI + ferramentas do live
# ---------------------------------------------------------------------------
# anaconda-install-env-deps (e NÃO anaconda-install-img-deps) evita puxar o
# gnome-kiosk: o instalador roda dentro da sessão gráfica que já existe na
# imagem do usuário. Firefox é necessário para abrir a WebUI via liveinst.
RUN dnf install -qy \
    anaconda \
    anaconda-install-env-deps \
    anaconda-dracut \
    anaconda-live \
    dracut-config-generic \
    dracut-network \
    dracut-live \
    net-tools \
    grub2-efi-x64-cdboot \
    cockpit-ws \
    cockpit-bridge \
    anaconda-webui \
    bootc \
    bootupd \
    nm-connection-editor \
    device-mapper-multipath \
    nvme-cli \
    brltty \
    libselinux-utils \
    policycoreutils \
    policycoreutils-python-utils \
    selinux-policy-targeted \
    openssl \
    python3-pam \
    mesa-dri-drivers \
    default-fonts-core-sans \
    livesys-scripts \
    sudo \
    firefox \
    jq \
    xorrisofs \
    squashfs-tools \
    && dnf clean all

# Cria os usuários/grupos declarados nos arquivos sysusers.d dos pacotes
# (polkitd, systemd-coredump, tss, ...) em tempo de compilação. No live, o
# systemd-sysusers.service pode ser pulado pela condição ConditionNeedsUpdate=,
# deixando por exemplo o polkitd indefinido.
RUN systemd-sysusers

# ---------------------------------------------------------------------------
# Assinatura de contêiner na instalação (opcional)
# ---------------------------------------------------------------------------
# O comando kickstart `bootc` do Anaconda não expõe
# --enforce-container-sigpolicy, mas o bootc lê /etc/bootc/install no ambiente
# live. Quando ENFORCE_SIGPOLICY=true, ativamos a exigência por drop-in.
#
# Isto NÃO assina a imagem: apenas exige que a política de /etc/containers/
# policy.json aprove a assinatura no momento do bootc install.
RUN mkdir -p /etc/bootc/install && \
    if [ "$ENFORCE_SIGPOLICY" = "true" ]; then \
        printf '[install]\nenforce-container-sigpolicy = true\n' \
            > /etc/bootc/install/50-enforce-sigpolicy.toml; \
    else \
        rm -f /etc/bootc/install/50-enforce-sigpolicy.toml; \
    fi

# ---------------------------------------------------------------------------
# Configuração do ISO
# ---------------------------------------------------------------------------
RUN mkdir -p /boot/efi && cp -ra /usr/lib/efi/*/*/EFI /boot/efi

RUN mkdir -p /usr/lib/image-builder/bootc && \
    printf '%s\n' \
        'label: "Fedora-bootc-Live"' \
        'grub2:' \
        '  timeout: 10' \
        '  entries:' \
        '    - name: "Iniciar imagem bootc Live (sua imagem)"' \
        '      linux: ${kernelpath} ${root}' \
        '      initrd: ${initrdpath}' \
        > /usr/lib/image-builder/bootc/iso.yaml

# O instalador instala a mesma imagem que deu origem ao live.
RUN printf '%s\n' \
    "bootc --source-imgref registry:${CONTAINER_NAME} --target-imgref ${CONTAINER_NAME}" \
    > /usr/share/anaconda/interactive-defaults.ks

# ---------------------------------------------------------------------------
# Ajustes que normalmente o lorax faria para o Anaconda
# ---------------------------------------------------------------------------
RUN echo "install:x:0:0:root:/root:/usr/libexec/anaconda/run-anaconda" >> /etc/passwd && \
    echo "install::14438:0:99999:7:::" >> /etc/shadow && \
    passwd -d root

RUN mv /usr/share/anaconda/list-harddrives-stub /usr/bin/list-harddrives && \
    rm -f /usr/lib/systemd/system-generators/systemd-gpt-auto-generator

# ---------------------------------------------------------------------------
# Sessão live
# ---------------------------------------------------------------------------
# livesys-scripts cria o liveuser, configura autologin no gerenciador de
# display e adiciona o instalador ao dash/área de trabalho.
RUN printf 'livesys_session="%s"\n' "$LIVESYS_SESSION" > /etc/sysconfig/livesys

# O liveinst fica visível mesmo antes do livesys rodar.
RUN sed -i 's/^NoDisplay=true/NoDisplay=false/' /usr/share/applications/liveinst.desktop

# Sobe em graphical.target (o gerenciador de display da própria imagem).
RUN ln -sf /usr/lib/systemd/system/graphical.target /etc/systemd/system/default.target

# Se a imagem não tiver o display-manager.service habilitado, tenta habilitar
# o primeiro gerenciador de display conhecido que existir nela.
RUN if [ ! -e /etc/systemd/system/display-manager.service ] && \
       [ ! -e /usr/lib/systemd/system/display-manager.service ]; then \
        for dm in gdm sddm lightdm lxdm greetd cosmic-greeter; do \
            if [ -e "/usr/lib/systemd/system/${dm}.service" ]; then \
                ln -sf "/usr/lib/systemd/system/${dm}.service" \
                    /etc/systemd/system/display-manager.service; \
                break; \
            fi; \
        done; \
    fi

# O livesys cria o liveuser e o autologin antes do display-manager iniciar.
RUN mkdir -p /etc/systemd/system/multi-user.target.wants && \
    ln -sf /usr/lib/systemd/system/livesys.service \
        /etc/systemd/system/multi-user.target.wants/livesys.service && \
    ln -sf /usr/lib/systemd/system/livesys-late.service \
        /etc/systemd/system/multi-user.target.wants/livesys-late.service

# O liveuser só existe em tempo de boot; concede sudo sem senha desde já.
RUN printf 'liveuser ALL=(ALL) NOPASSWD:ALL\n' > /etc/sudoers.d/liveuser && \
    chmod 440 /etc/sudoers.d/liveuser

# Atalho na Área de Trabalho do liveuser (o livesys-gnome também adiciona ao
# dash; aqui deixamos um arquivo para ambientes que mostram ícones).
RUN mkdir -p /etc/skel/Desktop && \
    cp /usr/share/applications/liveinst.desktop /etc/skel/Desktop/install-fedora.desktop && \
    sed -i 's/^NoDisplay=true/NoDisplay=false/' /etc/skel/Desktop/install-fedora.desktop

# No live, não atualiza o próprio bootloader, não roda o firstboot e não
# aplica atualizações da imagem por cima do overlay temporário.
RUN ln -sf /dev/null /etc/systemd/system/bootloader-update.service && \
    ln -sf /dev/null /etc/systemd/system/systemd-firstboot.service && \
    ln -sf /dev/null /etc/systemd/system/bootc-fetch-apply-updates.timer

# ---------------------------------------------------------------------------
# initramfs com suporte a live (dmsquash-live) e Anaconda
# ---------------------------------------------------------------------------
RUN mkdir -p "$(realpath /root)" && \
    kernel=$(kernel-install list --json pretty | jq -r '.[] | select(.has_kernel == true) | .version') && \
    DRACUT_NO_XATTR=1 dracut --force -v --zstd --reproducible --no-hostonly \
        --add "anaconda dmsquash-live livenet" \
        "/usr/lib/modules/${kernel}/initramfs.img" "${kernel}"

# Permite que o pipewire rode como root no ambiente live.
RUN mkdir -p /etc/systemd/user/pipewire.service.d && \
    printf '%s\n' '[Unit]' 'ConditionUser=' \
        > /etc/systemd/user/pipewire.service.d/allowroot.conf

RUN mkdir -p /etc/systemd/user/pipewire.socket.d && \
    printf '%s\n' '[Unit]' 'ConditionUser=' \
        > /etc/systemd/user/pipewire.socket.d/allowroot.conf
