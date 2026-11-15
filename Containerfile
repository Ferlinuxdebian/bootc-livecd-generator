FROM quay.io/fedora/fedora-bootc:45

# Imagem bootc que será instalada pelo ISO. O ambiente live em si é construído
# a partir do fedora-bootc + GNOME + Anaconda, independentemente da imagem
# instalada.
ARG CONTAINER_NAME=quay.io/fedora/fedora-bootc:45

# Quando "true", exige que a política de contêineres requeira assinaturas
# (equivalente a --enforce-container-sigpolicy no bootc install).
ARG ENFORCE_SIGPOLICY=false

# --- Sessão live do GNOME -----------------------------------------------------
# GNOME mínimo: instala apenas os pacotes *obrigatórios* do grupo de comps
# (@gnome-desktop), sem a suíte de aplicativos padrão (Caixas, Mapas, Clima,
# Agenda, Fotos, ...). Também exclui a loja de aplicativos, o editor de
# texto, o tour, o painel de controle dos pais e o visualizador de ajuda, que
# não são desejados nesta imagem live.
# O livesys-scripts cria o liveuser, habilita o autologin no GDM e expõe o
# atalho do Anaconda no dash do GNOME.
RUN dnf install -qy \
    --setopt=group_package_types=mandatory \
    --exclude=gnome-software \
    --exclude=gnome-text-editor \
    --exclude=gnome-tour \
    --exclude=malcontent-control \
    --exclude=yelp \
    @gnome-desktop \
    f45-backgrounds-base \
    f45-backgrounds-gnome \
    fedora-workstation-backgrounds \
    livesys-scripts \
    sudo \
    NetworkManager-wifi \
    wpa_supplicant \
    xdg-desktop-portal-gnome \
    xdg-user-dirs-gtk \
    gvfs-fuse \
    gnome-keyring \
    pipewire \
    pipewire-pulseaudio \
    pipewire-alsa \
    wireplumber

# --- Ferramentas do live -----------------------------------------------------
# Ferramentas de disco, editores, navegador, agente de integração com o host e
# utilitários incluídos na sessão live.
RUN dnf install -qy \
    gdisk \
    gparted \
    btrfs-progs \
    fsarchiver \
    partclone \
    smartmontools \
    lshw \
    firefox \
    featherpad \
    micro \
    ddrescue \
    nautilus \
    libnma \
    ibus-typing-booster \
    ibus-gtk4 \
    pciutils \
    kmscon-freetype \
    unzip \
    zip \
    spice-vdagent \
    podman \
    skopeo \
    NetworkManager-tui \
    bootc \
    fpaste \
    sysfsutils \
    git \
    tree \
    ripgrep \
    btop \
    tmux \
    flatpak \
    libdnf5-plugin-appstream \
    dnf5-plugins \
    just \
    gum \
    ptyxis

# --- Instalador Anaconda WebUI -----------------------------------------------
# De propósito, NÃO instalamos o anaconda-install-img-deps: esse metapacote é
# destinado a imagens boot.iso geradas pelo lorax e puxa o gnome-kiosk, que
# esta imagem live não usa (a WebUI roda dentro da sessão GNOME pelo ícone do
# liveinst). O anaconda-install-env-deps traz as ferramentas de armazenamento e
# de sistemas de arquivos de que o instalador precisa; os pacotes abaixo são o
# subconjunto do img-deps usado neste fluxo.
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
    jq

# estas são ferramentas de compilação necessárias. Se você usar um container
# de compilação separado, elas devem ser instaladas nele
RUN dnf install -qy \
    xorrisofs \
    squashfs-tools

RUN dnf clean all

# Cria os usuários/grupos declarados nos arquivos sysusers.d dos pacotes
# (polkitd, systemd-coredump, tss, ...) em tempo de compilação. Na imagem live,
# o systemd-sysusers.service pode ser pulado pela condição ConditionNeedsUpdate=,
# deixando por exemplo o polkitd indefinido e fazendo o polkit.service falhar
# com "Failed to determine credentials for user 'polkitd'".
RUN systemd-sysusers

# O comando kickstart `bootc` do Anaconda (F45) não expõe a opção
# --enforce-container-sigpolicy, mas o bootc lê a configuração de instalação em
# /etc/bootc/install no ambiente live. Quando ENFORCE_SIGPOLICY=true, exigimos
# que o /etc/containers/policy.json requeira assinaturas; sem uma política que
# faça isso, o pull da imagem é rejeitado (a política padrão do Fedora usa
# insecureAcceptAnything).
RUN mkdir -p /etc/bootc/install && \
    if [ "$ENFORCE_SIGPOLICY" = "true" ]; then \
        printf '[install]\nenforce-container-sigpolicy = true\n' \
            > /etc/bootc/install/50-enforce-sigpolicy.toml; \
    else \
        rm -f /etc/bootc/install/50-enforce-sigpolicy.toml; \
    fi

# Usa o papel de parede padrão do Fedora 45 na sessão live (variantes clara e
# escura na área de trabalho e a mesma imagem na tela de bloqueio).
RUN cat > /usr/share/glib-2.0/schemas/90-fedora-background.gschema.override <<'EOF'
[org.gnome.desktop.background]
picture-uri='file:///usr/share/backgrounds/f45/default/f45-01-day.jxl'
picture-uri-dark='file:///usr/share/backgrounds/f45/default/f45-01-night.jxl'

[org.gnome.desktop.screensaver]
picture-uri='file:///usr/share/backgrounds/f45/default/f45-01-day.jxl'
EOF

RUN glib-compile-schemas /usr/share/glib-2.0/schemas

RUN mkdir -p /boot/efi && cp -ra /usr/lib/efi/*/*/EFI /boot/efi

# ---

# algumas configurações para o nosso ISO

RUN mkdir -p /usr/lib/image-builder/bootc

# Entrada única: sessão GNOME mínima, rodando direto do pendrive (dmsquash-live).
# Nada é copiado para a RAM. O instalador é iniciado pelo ícone da área de
# trabalho e roda dentro da sessão GNOME (sem gnome-kiosk).
RUN cat <<'EOF' > /usr/lib/image-builder/bootc/iso.yaml
label: "Fedora-bootc-Live"
grub2:
  timeout: 10
  entries:
    - name: "Instalar Imagem BOOTC personalizada Live com GNOME"
      linux: ${kernelpath} ${root}
      initrd: ${initrdpath}
EOF

# algumas configurações para o anaconda

COPY <<EOT /usr/share/anaconda/interactive-defaults.ks
bootc --source-imgref registry:${CONTAINER_NAME} --target-imgref ${CONTAINER_NAME}
EOT

# ---

# estas coisas normalmente são feitas pelo `lorax` para o `anaconda` funcionar;
# isto é o mínimo necessário

RUN echo "install:x:0:0:root:/root:/usr/libexec/anaconda/run-anaconda" >> /etc/passwd && \
    echo "install::14438:0:99999:7:::" >> /etc/shadow && \
    passwd -d root

RUN mv /usr/share/anaconda/list-harddrives-stub /usr/bin/list-harddrives && \
    rm -v /usr/lib/systemd/system-generators/systemd-gpt-auto-generator

# --- Configuração da sessão live ----------------------------------------------

# Diz ao livesys-scripts para configurar uma sessão GNOME.
RUN printf 'livesys_session="gnome"\n' > /etc/sysconfig/livesys

# Deixa o instalador visível antes mesmo do livesys rodar (o livesys-gnome
# também renomeia para anaconda.desktop e adiciona aos favoritos do dash).
RUN sed -i 's/^NoDisplay=true/NoDisplay=false/' /usr/share/applications/liveinst.desktop

# Inicia no GNOME em vez do anaconda.target.
RUN ln -sf /usr/lib/systemd/system/graphical.target /etc/systemd/system/default.target && \
    ln -sf /usr/lib/systemd/system/gdm.service /etc/systemd/system/display-manager.service

# O livesys cria o liveuser e o autologin do GDM antes do display-manager iniciar.
RUN mkdir -p /etc/systemd/system/multi-user.target.wants && \
    ln -sf /usr/lib/systemd/system/livesys.service \
        /etc/systemd/system/multi-user.target.wants/livesys.service && \
    ln -sf /usr/lib/systemd/system/livesys-late.service \
        /etc/systemd/system/multi-user.target.wants/livesys-late.service

# O liveuser é criado no boot pelo livesys; concede sudo sem senha desde já.
RUN printf 'liveuser ALL=(ALL) NOPASSWD:ALL\n' > /etc/sudoers.d/liveuser && \
    chmod 440 /etc/sudoers.d/liveuser

# O livesys-gnome já coloca o instalador no dash do GNOME. Também deixa um
# atalho na Área de Trabalho do novo usuário para ambientes que exibem ícones.
RUN mkdir -p /etc/skel/Desktop && \
    cp /usr/share/applications/liveinst.desktop /etc/skel/Desktop/install-fedora.desktop && \
    sed -i 's/^NoDisplay=true/NoDisplay=false/' /etc/skel/Desktop/install-fedora.desktop

# O ISO live não deve tentar atualizar o próprio bootloader nem rodar o firstboot.
RUN ln -sf /dev/null /etc/systemd/system/bootloader-update.service && \
    ln -sf /dev/null /etc/systemd/system/systemd-firstboot.service

# O sistema live mantém /etc/yum.repos.d para continuar utilizável para outras
# tarefas. O Anaconda instala a partir da origem bootc no registro de
# contêineres, não desses repositórios.

RUN mkdir "$(realpath /root)" && \
    kernel=$(kernel-install list --json pretty | jq -r '.[] | select(.has_kernel == true) | .version') && \
    DRACUT_NO_XATTR=1 dracut --force -v --zstd --reproducible --no-hostonly \
        --add "anaconda dmsquash-live livenet" \
        "/usr/lib/modules/${kernel}/initramfs.img" "${kernel}"

RUN mkdir /etc/systemd/user/pipewire.service.d/
COPY <<EOT /etc/systemd/user/pipewire.service.d/allowroot.conf
[Unit]
ConditionUser=
EOT

RUN mkdir /etc/systemd/user/pipewire.socket.d/
COPY <<EOT /etc/systemd/user/pipewire.socket.d/allowroot.conf
[Unit]
ConditionUser=
EOT
