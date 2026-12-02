# Live do Fedora bootc a partir da sua imagem (template)

[![Use this template](https://img.shields.io/badge/Use%20this-template-2ea44f?logo=github)](https://github.com/Ferlinuxdebian/fedora-bootc-installer-live/generate)
![feito com bootc](https://img.shields.io/badge/feito_com-bootc-51A2DA)
![live + Anaconda WebUI](https://img.shields.io/badge/live-Anaconda_WebUI-3fb950)

Este repositório gera um **ISO live** a partir da **sua imagem bootc**. O live
sobe a sua própria imagem (com a área de trabalho que ela já tem) e oferece o
**Anaconda WebUI** para instalar essa mesma imagem no disco.

Você só altera **um arquivo**: o `build.conf`. O resto já está pronto.

---

# ⚠️ AVISO MUITO IMPORTANTE

## A imagem bootc precisa ter ambiente gráfico

**O live é construído usando a SUA imagem como base (`FROM`).** Ele **não
instala GNOME, KDE, XFCE nem qualquer outro desktop**. Se a imagem não tiver
ambiente gráfico, **o build falha de propósito** com uma mensagem clara; e,
mesmo que o ISO fosse gerado, **o live não abriria o instalador**, porque não
existe sessão gráfica para executar o Anaconda WebUI.

Antes de usar este projeto, confirme que a imagem em
`LINK_DA_IMAGEM_PERSONALIZADA`:

- ✅ **tem um ambiente gráfico completo** (GNOME, KDE, XFCE, Cinnamon, MATE,
  Budgie, LXQt etc.);
- ✅ **tem um gerenciador de display** (GDM, SDDM, LightDM etc.) ou um
  mecanismo equivalente de autologin;
- ✅ é **Fedora-based**, pois o live instala pacotes com `dnf`;
- ✅ é **pública**, pois o runner do GitHub precisa baixá-la.

Se a imagem for apenas um servidor/minimal sem desktop, **não use este
template**: primeiro crie uma imagem bootc com ambiente gráfico (por exemplo,
com o template [gnome-minimal](https://github.com/Ferlinuxdebian/gnome-minimal)).

> O `Containerfile` contém uma verificação que **falha de propósito** quando
> não encontra nenhum arquivo de sessão gráfica em
> `/usr/share/wayland-sessions` ou `/usr/share/xsessions`.

---

## 1. Como funciona

```
build.conf
   │
   │  LINK_DA_IMAGEM_PERSONALIZADA = ghcr.io/usuario/minha-imagem:latest
   ▼
Containerfile  →  FROM ghcr.io/usuario/minha-imagem:latest
   │              (sua imagem: GNOME/KDE/XFCE já instalado)
   │
   │  adiciona apenas: Anaconda WebUI, livesys, dmsquash-live,
   │                   Firefox, ferramentas de instalação
   │  detecta o desktop (GNOME/MATE/KDE/...) e grava o autologin
   │  no gerenciador de login definido no build.conf
   ▼
imagem live local  →  image-builder  →  output/<IMAGE_NAME>.iso
```

O container é **mínimo de propósito**: ele **não reinstala a área de
trabalho**. Apenas acrescenta o que falta para transformar a sua imagem em um
ambiente live com instalador:

- Anaconda WebUI + `anaconda-live`;
- `livesys-scripts` (usuário `liveuser`, autologin, atalho do instalador);
- initramfs com `dmsquash-live` (roda o squashfs direto do pendrive);
- Firefox para abrir a WebUI;
- ferramentas de disco, rede e SELinux necessárias à instalação.

### Qual instalador este template usa?

**Anaconda WebUI**, não o Anaconda GTK (instalador legado). O live abre a
interface web do Anaconda no Firefox, dentro da sessão gráfica da sua imagem.
O `Containerfile` instala `anaconda-webui`, `cockpit-ws`, `cockpit-bridge` e
`firefox`; o `/usr/bin/liveinst` do Fedora 45 detecta
`/usr/share/cockpit/anaconda-webui` e inicia a WebUI.

> Se você procura o instalador **GTK legado**, ele é outro projeto
> (`generic-iso-anacondaGTK` / `anaconda-bootc-isos`), não este.

### Diferença em relação ao `anaconda-webui-bootc-installer`

| Projeto | Base do live | O que instala no disco |
| --- | --- | --- |
| `anaconda-webui-bootc-installer` | `fedora-bootc` + GNOME/Anaconda montados pelo projeto | a imagem bootc configurada |
| **este projeto** | **a sua própria imagem bootc** | **a mesma imagem bootc** |

Aqui o live e o sistema instalado são a mesma imagem. Por isso ela precisa ter
o desktop pronto.

---

## 2. Crie o seu repositório

No GitHub, clique em **Use this template** (**Usar este modelo**) **→ Create a
new repository**.

---

## 3. Altere o `build.conf`

### Opção A — direto no GitHub (sem instalar nada)

1. Abra o seu repositório no GitHub.
2. Clique em `build.conf`.
3. Clique no lápis (**Edit this file**).
4. Troque os valores.
5. Clique em **Commit changes**.

O build começa automaticamente.

### Opção B — clonando com Git

```bash
git clone https://github.com/SEU-USUARIO/SEU-REPOSITORIO.git
cd SEU-REPOSITORIO
nano build.conf      # ou use o editor que preferir
git add build.conf
git commit -m "Configura a imagem do live"
git push origin main
```

O build começa no push.

### O que tem no `build.conf`

```bash
IMAGE_NAME=bootc-gnome-minimal-f45
LINK_DA_IMAGEM_PERSONALIZADA=ghcr.io/ferlinuxdebian/bootc-gnome-minimal-f45:latest
GERENCIADOR_DE_LOGIN=auto
ASSINADA_COM_CONSIG=true
```

| Variável | O que colocar |
| --- | --- |
| `IMAGE_NAME` | Nome da imagem live local. Também vira o nome do ISO: `output/<IMAGE_NAME>.iso`. Use só minúsculas, números, ponto, hífen e sublinhado. |
| `LINK_DA_IMAGEM_PERSONALIZADA` | Link **completo** da imagem bootc que será a **base do live** e o sistema **instalado**: `registro/repositório:tag` ou `registro/repositório@sha256:...`. **Ela precisa ter ambiente gráfico.** |
| `GERENCIADOR_DE_LOGIN` | Gerenciador de login (display manager) da imagem: `auto` (detecta), `gdm`, `sddm`, `lightdm`, `lxdm`, `plasmalogin`, `greetd` ou `cosmic-greeter`. A sessão gráfica (GNOME, MATE, KDE, XFCE...) é detectada automaticamente na imagem. |
| `ASSINADA_COM_CONSIG` | `true` exige que a imagem seja assinada na instalação. `false` aceita qualquer imagem. Se a sua imagem não for assinada, use `false`. |

Exemplo com uma imagem GNOME:

```bash
IMAGE_NAME=minha-imagem-live
LINK_DA_IMAGEM_PERSONALIZADA=ghcr.io/joao/minha-imagem:latest
GERENCIADOR_DE_LOGIN=gdm
ASSINADA_COM_CONSIG=false
```

Exemplo com uma imagem KDE:

```bash
IMAGE_NAME=minha-imagem-kde-live
LINK_DA_IMAGEM_PERSONALIZADA=ghcr.io/joao/minha-imagem-kde:latest
GERENCIADOR_DE_LOGIN=sddm
ASSINADA_COM_CONSIG=false
```

### Exemplo: MATE com SDDM

Se a sua imagem tem MATE e usa **SDDM** (em vez do LightDM padrão dos spins
MATE), configure apenas o gerenciador de login:

```bash
IMAGE_NAME=minha-imagem-mate-live
LINK_DA_IMAGEM_PERSONALIZADA=ghcr.io/joao/minha-imagem-mate:latest
GERENCIADOR_DE_LOGIN=sddm
ASSINADA_COM_CONSIG=false
```

O desktop MATE é detectado sozinho (`/usr/share/xsessions/mate.desktop`). O
script grava o drop-in de autologin do SDDM
(`/etc/sddm.conf.d/99-live-autologin.conf` com `Session=mate.desktop`), porque
o `livesys-mate` do Fedora só configura o LightDM.

> **A sessão gráfica não é mais perguntada no `build.conf`.** O script
> `container/live-login.sh` detecta o desktop automaticamente e usa o
> `GERENCIADOR_DE_LOGIN` para saber onde gravar o autologin do `liveuser`.
> O log do build mostra a detecção, por exemplo:
> `Sessão gráfica detectada: mate (livesys: mate)`.

> **Lembre-se:** se a imagem não tiver desktop, o live não funciona. Esse é o
> requisito mais importante deste projeto.

---

## 4. Baixe o ISO

1. Abra a aba **Actions** e acompanhe o build **Gerar ISO live**.
2. Na mesma execução, abra a seção **Artifacts**.
3. Baixe o arquivo `<IMAGE_NAME>.iso`.

É **um único arquivo**, sem partes para juntar. Ele fica disponível por
**90 dias** (o máximo do GitHub Actions). Em repositórios públicos, o
armazenamento de artefatos é gratuito.

---

## 5. Rodar localmente (opcional)

Em uma máquina Fedora com Podman:

```bash
sudo dnf install -y just podman
sudo just iso
```

O ISO fica em `output/<IMAGE_NAME>.iso`.

Para testar a configuração sem gerar nada:

```bash
just check
```

Para construir só a imagem do live, sem o ISO:

```bash
sudo just build
```

---

## 6. Como usar o live

- O usuário é `liveuser`, com autologin e `sudo` sem senha.
- A sessão gráfica é a mesma da sua imagem (GNOME, MATE, KDE, XFCE...), detectada
  automaticamente no build.
- O autologin é gravado no gerenciador de login definido em
  `GERENCIADOR_DE_LOGIN`.
- O instalador aparece no dash e como **Install to Hard Drive** / **Instalar no
  disco rígido** (também em `~/Desktop/install-fedora.desktop`).
- Clicar no ícone abre o **Anaconda WebUI** no Firefox.
- O live **não altera o disco** até você escolher o disco e confirmar.
- O ISO roda direto do pendrive via `dmsquash-live`: o pendrive precisa
  permanecer conectado durante o uso. As escritas vão para um overlay em
  memória; nada é copiado inteiro para a RAM.

> Com um desktop completo + Firefox + Anaconda, **4 GB de RAM** é o mínimo
> prático e **8 GB** deixa confortável.

---

## 7. Requisitos da imagem (resumo)

| Requisito | Por quê |
| --- | --- |
| Ambiente gráfico instalado | O live é a sua imagem; sem desktop, não há sessão para o Anaconda WebUI. |
| Gerenciador de login (GDM/SDDM/LightDM/...) | O `liveuser` precisa de autologin; informe-o em `GERENCIADOR_DE_LOGIN` (ou use `auto`). |
| Sessão gráfica reconhecida | O desktop é detectado automaticamente; precisa ser uma sessão suportada pelo `livesys`. |
| Base Fedora | O container instala pacotes com `dnf`. |
| Imagem pública | O GitHub Actions precisa baixar a imagem. |
| Imagem bootc válida | O `image-builder` usa os labels e o kernel da imagem. |

Se o build falhar com a mensagem **“ERRO: a imagem bootc não tem ambiente
gráfico”**, é exatamente este requisito que está faltando.

---

## 8. Verificação de assinatura (opcional)

Por padrão (`ASSINADA_COM_CONSIG=true`), o instalador exige que a política de
contêineres aprove a assinatura da imagem. Se a sua imagem **não** for
assinada, use:

```bash
ASSINADA_COM_CONSIG=false
```

A flag grava `/etc/bootc/install/50-enforce-sigpolicy.toml` com
`enforce-container-sigpolicy = true`, lido pelo `bootc install`.

> **Atenção:** exigir assinatura **não cria** a política de assinatura. Com o
> `/etc/containers/policy.json` padrão do Fedora (`insecureAcceptAnything`), o
> pull é rejeitado e a instalação não prossegue. Para aceitar imagens
> assinadas, forneça uma política que requeira assinaturas, por exemplo:

```json
{
  "default": [{"type": "reject"}],
  "transports": {
    "docker": {
      "ghcr.io/ferlinuxdebian": [
        {
          "type": "sigstoreSigned",
          "keyPath": "/etc/pki/sigstore/cosign.pub",
          "signedIdentity": { "type": "matchRepoDigestOrExact" }
        }
      ]
    }
  }
}
```

Ajuste o namespace (`ghcr.io/ferlinuxdebian`) e o caminho da chave pública do
cosign conforme o seu caso.

---

## 9. Problemas comuns

**O build falha dizendo que a imagem não tem ambiente gráfico**
A imagem em `LINK_DA_IMAGEM_PERSONALIZADA` não tem desktop instalado. Crie ou
use uma imagem bootc com GNOME/KDE/XFCE antes de gerar o live.

**O ISO inicia, mas não aparece o instalador**
A sessão gráfica do live não subiu ou o autologin não foi configurado. Confira
no log do build a linha `Sessão gráfica detectada: ...` e veja se o
`GERENCIADOR_DE_LOGIN` corresponde ao gerenciador real da imagem
(`gdm`, `sddm`, `lightdm`, ...). Depois, veja o log do boot (`journalctl`).

**A imagem usa MATE com SDDM. Vai funcionar?**
Sim. Use `GERENCIADOR_DE_LOGIN=sddm`. O MATE é detectado automaticamente e o
projeto grava o autologin do SDDM, que o `livesys-mate` sozinho não faria
(ele configura apenas LightDM).

**O build falha com `mount: /run/osbuild/containers/storage: permission denied`**
O workflow precisa rodar no Ubuntu 24.04. Ele já está fixado em
`ubuntu-24.04`; não troque para `ubuntu-latest`.

**Não consigo baixar a imagem na instalação**
A imagem precisa ser pública. Se for privada, torne o pacote público no
GHCR/quay.io ou use um registro acessível pelo live.

**O ISO não aparece em Artifacts**
Veja o build em **Actions**. Se o build passou mas o artefato falhou, confira
se o arquivo foi gerado em `output/`. Em repositórios privados, um ISO grande
pode estourar a cota de armazenamento; use um repositório público.

**A instalação recusa a imagem com `ASSINADA_COM_CONSIG=true`**
A imagem não está assinada ou a assinatura não é aceita pela política. Use
`false` se a imagem não for assinada.

**Quero o instalador sem sessão live**
Use o template
[anaconda-webui-bootc-installer](https://github.com/Ferlinuxdebian/anaconda-webui-bootc-installer).

---

## 10. Observações

- O ISO fica maior que um instalador tradicional porque contém o desktop
  completo, Firefox e Anaconda.
- O `Containerfile` não fixa a versão do Fedora: ela vem da sua imagem. Se a
  imagem mudar de versão, os nomes de pacotes e o initramfs acompanham.
- Teste em VM antes de gravar o pendrive:

  ```bash
  qemu-system-x86_64 -enable-kvm -m 8192 -cdrom output/*.iso -boot d
  ```

- Para instalar sem internet, embuta a imagem no ISO e ajuste o kickstart para
  usar `containers-storage:` (veja a documentação do
  [anaconda-webui-bootc-installer](https://github.com/Ferlinuxdebian/anaconda-webui-bootc-installer)).

---

## Licença

CC BY 4.0 — veja `LICENSE.md`.
