# Instalador Live do Fedora bootc

Variante **live** do projeto principal: em vez de abrir direto no instalador, o ISO sobe uma sessão **GNOME mínima** (com autologin) e deixa o **Anaconda WebUI** disponível por um ícone no dash/área de trabalho. O sistema live pode ser usado normalmente (navegador, terminal, arquivos etc.); a instalação só grava no disco quando você abre o instalador e confirma.

## O que muda em relação à variante somente instalador

- `default.target` passa a ser `graphical.target` (GDM + GNOME), não `anaconda.target`.
- O GNOME é instalado pelo grupo `@gnome-desktop` com `group_package_types=mandatory`: entra só o conjunto obrigatório (GDM, gnome-shell, gnome-settings-daemon, gnome-control-center, Nautilus, ptyxis etc.), sem a suíte de aplicativos padrão (Caixas, Mapas, Clima, Agenda, Fotos...). Também ficam de fora `gnome-software` (loja de aplicativos), `gnome-text-editor` (editor padrão), `gnome-tour` (tour de boas-vindas), `malcontent-control` (controle dos pais) e `yelp` (visualizador de ajuda).
- `livesys-scripts` cria o usuário `liveuser`, configura autologin no GDM e coloca o atalho do instalador no dash.
- `livesys_session="gnome"` em `/etc/sysconfig/livesys`.
- O GRUB tem uma única entrada: ela roda o squashfs direto do pendrive (dmsquash-live), **sem** `rd.live.ram=1`; nada é copiado para a RAM, então o pendrive precisa continuar conectado durante o uso.
- `gnome-kiosk` **não** é instalado: o instalador é aberto pelo ícone **Install to Hard Drive** (em pt-BR, "Instalar no disco rígido") e roda a WebUI no Firefox da própria sessão GNOME, sem precisar de um compositor kiosk separado.
- O metapacote `anaconda-install-img-deps` (voltado a imagens boot.iso geradas pelo lorax, e que puxava o `gnome-kiosk`) foi substituído por `anaconda-install-env-deps` + os pacotes específicos realmente usados pelo instalador (bootc, bootupd, nm-connection-editor, ferramentas de SELinux etc.).
- Os papéis de parede padrão do Fedora 45 (`f45-backgrounds-base` e `f45-backgrounds-gnome`, sem os de KDE/MATE/XFCE/Budgie) e os extras do Workstation (`fedora-workstation-backgrounds`) são instalados; o papel de parede padrão do Fedora 45 é aplicado por sobrescrita de GSettings na área de trabalho (variantes clara e escura) e na tela de bloqueio.
- Áudio (`pipewire`, `pipewire-pulseaudio`, `wireplumber`), chaveiro (`gnome-keyring`), portais (`xdg-desktop-portal-gnome`), GVfs e as pastas padrão do usuário (`xdg-user-dirs-gtk`) são incluídos para a sessão funcionar por completo no live.
- `systemd-sysusers` roda na compilação para criar os usuários de sistema declarados pelos pacotes (`polkitd`, `systemd-coredump`, `tss` etc.) em `/etc/passwd`. No live, o `systemd-sysusers.service` pode ser pulado pela condição `ConditionNeedsUpdate=`, o que deixava o `polkitd` indefinido e fazia o `polkit.service` falhar com `Failed to determine credentials for user 'polkitd': Unknown user`.
- `anaconda-live` fornece o `/usr/bin/liveinst`, que abre a WebUI do Anaconda no Firefox.
- O `bootc` continua no `/usr/share/anaconda/interactive-defaults.ks`, então o instalador usa a imagem bootc (não o sistema de arquivos raiz do live).

## Pacotes incluídos no live

Além do GNOME mínimo e do Anaconda WebUI:

`gdisk`, `gparted`, `btrfs-progs`, `fsarchiver`, `partclone`, `smartmontools`, `lshw`, `firefox`, `featherpad`, `micro`, `ddrescue`, `nautilus`, `libnma`, `ibus-typing-booster`, `ibus-gtk4`, `pciutils`, `kmscon-freetype`, `unzip`, `zip`, `spice-vdagent`, `podman`, `skopeo`, `nmtui` (`NetworkManager-tui`), `nm-connection-editor`, `jq`, `fpaste`, `sysfsutils`, `git`, `tree`, `ripgrep` (`rg`), `btop`, `tmux`, `flatpak`, `libdnf5-plugin-appstream`, `dnf5-plugins`, `just` e `gum`.

> `kmscon-freetype` é um console em KMS: fica instalado, mas não é ativado por padrão (o live usa o GDM/GNOME).

## Como gerar o ISO

Dentro desta pasta:

```bash
cd ~/Projetos/fedora-bootc-installer-live

# A imagem passada aqui é a imagem bootc que será INSTALADA pelo ISO.
# O ambiente live em si é fedora-bootc + GNOME mínimo + Anaconda.
sudo just build ghcr.io/ferlinuxdebian/bootc-gnome-minimal-f45:latest

sudo just create-iso
```

O ISO final é criado em `bootc-generic-iso/`.

> Se você usar a imagem padrão (`quay.io/fedora/fedora-bootc:45`), o live terá GNOME, mas o sistema instalado será o fedora-bootc puro. Para instalar a sua imagem GNOME, passe a referência dela no `just build`.

## Verificação de assinatura (opcional)

Por padrão (`ENFORCE_SIGPOLICY=false`), o instalador aceita tanto imagens assinadas quanto não assinadas — a política padrão do Fedora é `insecureAcceptAnything`.

Para exigir assinatura na instalação, passe `true` como segundo parâmetro do `just build`:

```bash
sudo just build ghcr.io/ferlinuxdebian/bootc-gnome-minimal-f45:latest true
sudo just create-iso
```

Isso grava `/etc/bootc/install/50-enforce-sigpolicy.toml` com `enforce-container-sigpolicy = true`, que é lido pelo `bootc install` no momento da instalação. O comando kickstart `bootc` do Anaconda no Fedora 45 não aceita `--enforce-container-sigpolicy`, por isso usamos esse drop-in.

> **Atenção:** habilitar a exigência não cria a política de assinatura. Com o `policy.json` padrão do Fedora (`insecureAcceptAnything`), o bootc rejeita o pull e a instalação não prossegue. Para aceitar imagens assinadas, forneça um `/etc/containers/policy.json` que requeira assinaturas, por exemplo:

```json
{
  "default": [{"type": "reject"}],
  "transports": {
    "docker": {
      "ghcr.io/ferlinuxdebian": [
        {
          "type": "sigstoreSigned",
          "keyPath": "/etc/pki/sigstore/cosign.pub",
          "signedIdentity": {"type": "matchRepoDigestOrExact"}
        }
      ]
    }
  }
}
```

Ajuste o namespace (`ghcr.io/ferlinuxdebian`) e o caminho da chave pública do cosign conforme o seu caso.

## Como usar o live

- O usuário é `liveuser`, com autologin e `sudo` sem senha.
- No dash do GNOME aparece o ícone **Install to Hard Drive** (em pt-BR, "Instalar no disco rígido") — o `livesys-gnome` renomeia o arquivo para `anaconda.desktop`. Também há um atalho em `~/Desktop/install-fedora.desktop` para ambientes que mostram ícones na área de trabalho.
- Clicar no ícone abre o **Anaconda WebUI** no Firefox. A instalação só começa depois que você escolhe o disco e confirma.
- O live não altera o disco até a instalação.

## RAM

O live roda direto do pendrive: o squashfs é montado via `dmsquash-live` e as escritas vão para um overlay em memória, sem copiar o sistema inteiro para a RAM. Por isso o pendrive precisa permanecer conectado. Com GNOME + Firefox + Anaconda, **4 GB de RAM** é o mínimo prático e **8 GB** deixa confortável.

> Se quiser carregar tudo na RAM (mais rápido depois do boot, mas exige muito mais memória e permite remover o pendrive), adicione `rd.live.ram=1` ao `linux:` da entrada no `iso.yaml` do `Containerfile`. Para um ISO GNOME + Anaconda, isso significa reservar pelo menos ~6–8 GB só para a cópia do squashfs.

## Instalação offline (opcional)

Por padrão o `bootc` puxa a imagem do registro de contêineres (`registry:...`), então o live precisa de rede. Para instalar sem internet, embuta a imagem no ISO:

```bash
sudo image-builder build \
  --bootc-ref localhost/bootc-live-iso-f45:latest \
  --bootc-installer-payload-ref ghcr.io/ferlinuxdebian/bootc-gnome-minimal-f45:latest \
  --bootc-default-fs ext4 \
  bootc-generic-iso
```

E troque o kickstart para usar `containers-storage:`:

```kickstart
bootc --source-imgref containers-storage:ghcr.io/ferlinuxdebian/bootc-gnome-minimal-f45:latest \
      --target-imgref ghcr.io/ferlinuxdebian/bootc-gnome-minimal-f45:latest
```

## Observações

- `f45-backgrounds-base`/`f45-backgrounds-gnome` são específicos do Fedora 45. Se mudar a versão base, ajuste os nomes (ex.: `f46-backgrounds-base`/`f46-backgrounds-gnome`).
- O ISO fica maior que a variante somente instalador por causa do GNOME, Firefox e Anaconda.
- Teste em VM antes de gravar o pendrive:
  ```bash
  qemu-system-x86_64 -enable-kvm -m 8192 -cdrom bootc-generic-iso/*.iso -boot d
  ```
