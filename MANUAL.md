# Manual de Dockerização para Ambiente PHP 5.6 Legado

Este manual descreve passo a passo como migrar um ambiente de desenvolvimento XAMPP/WAMP legado com múltiplos projetos PHP 5.6 para containers Docker, mantendo suporte a conexões MySQL, Firebird e SQL Server.

---

## 1. Instalação do Docker e Docker Compose

O objetivo é rodar este ambiente em Linux (seja em um servidor, desktop ou WSL2 no Windows).

### Passo 1: Atualizar o sistema
```bash
sudo apt-get update
sudo apt-get install ca-certificates curl gnupg
```

### Passo 2: Instalar o Docker Engine
```bash
# Adicionar a chave GPG oficial do Docker
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
sudo chmod a+r /etc/apt/keyrings/docker.gpg

# Configurar o repositório
echo \
  "deb [arch="$(dpkg --print-architecture)" signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
  "$(. /etc/os-release && echo "$VERSION_CODENAME")" stable" | \
  sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

# Instalar pacotes
sudo apt-get update
sudo apt-get install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
```

### Passo 3: Verificar instalação
```bash
docker --version
docker compose version
```
> **Nota:** Certifique-se de que seu usuário tenha permissão para rodar o Docker (adicione ao grupo `docker` com `sudo usermod -aG docker $USER`).

---

## 2. Estrutura Recomendada de Pastas

Para simular o comportamento do XAMPP onde todos os projetos ficam dentro de `htdocs`, usaremos a seguinte estrutura no servidor/máquina host:

```text
/home/usuario/php56/             <-- Pasta raiz do seu ambiente
├── docker/                      <-- Arquivos de configuração do Docker
│   └── Dockerfile              <-- Receita da imagem PHP 5.6 customizada
├── htdocs/                      <-- Pasta onde ficarão seus 20+ sistemas
│   ├── sistema1/
│   ├── sistema2/
│   └── index.php
└── docker-compose.yml           <-- Orquestrador dos containers
```

---

## 3. Criação do Dockerfile (PHP 5.6 + Extensões)

O PHP 5.6 chegou ao fim da vida (EOL), então precisamos ajustar os repositórios do Debian para conseguir instalar pacotes.

Crie o arquivo `docker/Dockerfile` com o seguinte conteúdo:

```dockerfile
FROM php:5.6-apache

# Ajustar repositórios do Debian Stretch (EOL) para archive.debian.org
RUN echo "deb http://archive.debian.org/debian stretch main" > /etc/apt/sources.list && \
    echo "deb http://archive.debian.org/debian-security stretch/updates main" >> /etc/apt/sources.list

# Instalar dependências do sistema
RUN apt-get update && apt-get install -y --force-yes \
    libpng-dev \
    libjpeg-dev \
    libfreetype6-dev \
    libmcrypt-dev \
    libxml2-dev \
    freetds-dev \
    freetds-bin \
    firebird-dev \
    libsybdb5 \
    git \
    && rm -rf /var/lib/apt/lists/*

# Configurar e instalar extensões PHP
# GD (Gráficos)
RUN docker-php-ext-configure gd --with-freetype-dir=/usr/include/ --with-jpeg-dir=/usr/include/

# SQL Server (FreeTDS) - Linkar bibliotecas
RUN ln -s /usr/lib/x86_64-linux-gnu/libsybdb.so /usr/lib/

# Configurar extensão MSSQL (Legado)
RUN docker-php-ext-configure mssql --with-libdir=lib/x86_64-linux-gnu

# Instalar extensões PHP
RUN docker-php-ext-install \
    mysql \
    mysqli \
    pdo \
    pdo_mysql \
    gd \
    mbstring \
    soap \
    interbase \
    pdo_dblib \
    mssql \
    mcrypt

# Habilitar mod_rewrite do Apache
RUN a2enmod rewrite

# Configuração básica do FreeTDS para compatibilidade
RUN echo "[global]\n\
tds version = 8.0\n\
text size = 64512\n\
client charset = UTF-8" > /etc/freetds/freetds.conf

WORKDIR /var/www/html
```

---

## 4. Criação do docker-compose.yml

Este arquivo define como o container vai rodar. Ele mapeia a porta 80 e o volume de arquivos.

Crie o arquivo `docker-compose.yml` na raiz:

```yaml
services:
  # Container da Aplicação (Apache + PHP 5.6)
  app:
    build: 
      context: .
      dockerfile: docker/Dockerfile
    container_name: legado_php56
    ports:
      - "80:80"
    volumes:
      # Monta a pasta local 'htdocs' dentro do container
      - ./htdocs:/var/www/html
    environment:
      - ALLOW_OVERRIDE=true
    restart: unless-stopped
    # Descomente abaixo se precisar conectar ao host (para acessar bancos locais fora do docker)
    # extra_hosts:
    #   - "host.docker.internal:host-gateway"
```

---

## 5. Como Montar o Volume e Acessar Projetos

1.  Mova todas as pastas dos seus projetos (antigamente em `C:\xampp\htdocs`) para a pasta `htdocs` criada na estrutura acima.
2.  O Docker Compose já está configurado para espelhar essa pasta. Qualquer alteração feita no arquivo local reflete imediatamente no container.

### Acessando via Navegador

Como mapeamos a porta 80, o acesso é idêntico ao XAMPP:

*   **Raiz:** `http://localhost/` (Lista os arquivos se não houver index.php)
*   **Projeto A:** `http://localhost/projeto_a`
*   **Projeto B:** `http://localhost/projeto_b`

### Acessando de Outra Máquina (Rede Local)
Se você quer acessar este ambiente a partir de outro computador na mesma rede:

1.  Descubra o IP do seu servidor Linux:
    ```bash
    hostname -I
    ```
    (Exemplo de saída: `192.168.1.50`)

2.  No outro computador, abra o navegador e digite:
    `http://192.168.1.50/`
    ou
    `http://192.168.1.50/projeto_a`

> **Nota:** Se não abrir, verifique se o **Firewall** do servidor Linux está bloqueando a porta 80.
> Para liberar no Ubuntu/Debian: `sudo ufw allow 80`

## 10. Solução de Problemas (Troubleshooting)

### Erro: "Forbidden - You don't have permission to access / on this server"
Isso acontece por 2 motivos principais:

**Motivo 1: Permissões de Arquivo (Mais provável)**
Os arquivos copiados estão "trancados". Rode este comando para liberar acesso total (ambiente dev):
```bash
chmod -R 777 htdocs
```

**Motivo 2: Falta de arquivo index.php**
Se você apagou o arquivo `index.php` da raiz da pasta `htdocs` e só tem pastas de projetos lá dentro, o Apache tenta listar os diretórios, o que é bloqueado por segurança.
*   **Teste:** Tente acessar direto a pasta do projeto: `http://192.168.1.50/nome_do_projeto`
*   **Correção:** Crie um arquivo `index.php` vazio ou com um "Olá" na raiz de `htdocs`.

**Motivo 3: Listagem de Diretórios Desativada (Igual XAMPP)**
Se você quer ver a lista de pastas ao acessar o IP (comportamento padrão do XAMPP), você precisa ativar isso manualmente, pois o Docker bloqueia por segurança.
*   **Solução:** Crie um arquivo chamado `.htaccess` dentro da pasta `htdocs` com o conteúdo:
    ```apache
    Options +Indexes
    ```
    Isso forçará o Apache a mostrar a lista de pastas.

### Erro: "Internal Server Error" (Erro 500)
Significa que o PHP quebrou ou o `.htaccess` está com comando inválido.

**Como descobrir o erro real:**
1.  Rode no terminal:
    ```bash
    docker compose logs -f
    ```
2.  Atualize a página no navegador.
3.  O erro detalhado aparecerá no terminal (ex: `PHP Fatal error: Call to undefined function...`).

**Causas Comuns:**
*   **Erro de PHP:** Falta de conexão com banco, variável indefinida, etc.
*   **Erro no .htaccess:** Comandos antigos (Apache 2.2) que não funcionam no 2.4 (ex: `Order allow,deny`). Tente renomear o `.htaccess` para `.htaccess_bkp` e veja se o site carrega.

### Erro: "Invalid command '\xef\xbb\xbfRewriteEngine'"
Isso significa que o arquivo `.htaccess` foi salvo no Windows com codificação **"UTF-8 com BOM"**. O Linux não entende esses caracteres invisíveis no começo do arquivo.

**Solução Rápida (Linux):**
Rode este comando para limpar os caracteres invisíveis de todos os arquivos `.htaccess`:
```bash
find . -name ".htaccess" -type f -exec sed -i '1s/^\xEF\xBB\xBF//' {} +
```

**Solução (Windows):**
Abra o arquivo no Notepad++ ou VS Code e salve como **"UTF-8 sem BOM"**.

### Erro: "Call to undefined function mssql_connect()"
Se você já mudou o driver para `mssql` e continua recebendo este erro, significa que o container antigo (sem suporte a MSSQL) ainda está rodando ou o servidor está usando o Dockerfile antigo.

**Solução Obrigatória:**
1.  **Copie novamente** a pasta `docker` e o arquivo `docker-compose.yml` do seu Windows para o servidor Linux (substituindo os antigos).
    *   *Eu atualizei esses arquivos no seu Windows, mas o Linux não sabe disso magicamente.*
2.  Reconstrua o container no servidor:
    ```bash
    docker compose up -d --build
    ```

**Verificação:**
Para ter certeza que instalou, crie um arquivo `info.php` com `<?php phpinfo(); ?>` e busque por "mssql" na página, ou rode no terminal:
```bash
docker compose exec app php -m | grep mssql
```
Se não aparecer nada, o build falhou ou você não rodou com `--build`.

### Erro: "Call to undefined function sqlsrv_connect()"
Este erro acontece porque a função `sqlsrv_connect` é do driver oficial da Microsoft para Windows. No Linux (PHP 5.6), usamos o driver `mssql` (FreeTDS).

**Solução (CodeIgniter):**
1.  Edite o arquivo de configuração de banco de dados do seu projeto (geralmente `application/config/database.php`).
2.  Mude o driver de `'sqlsrv'` para `'mssql'`:
    ```php
    $db['default']['dbdriver'] = 'mssql';
    ```
    *(Nota: Se usar PDO, mude para 'pdo' e o subdriver para 'dblib')*
3.  **Reconstrua o container:** Como adicionei suporte a MSSQL agora, você precisa rodar:
    ```bash
    docker compose up -d --build
    ```

---

## 6. Comandos Principais

Abra o terminal na pasta onde está o `docker-compose.yml` e use:

### Subir o ambiente
Este comando constrói a imagem (na primeira vez) e inicia o container.
```bash
docker compose up -d
```
*   `-d`: Roda em segundo plano (detached).

### Verificar logs
Se algo der errado ou para ver erros do PHP/Apache:
```bash
docker compose logs -f
```

### Entrar no container
Para rodar comandos dentro do Linux do container (ex: instalar algo manualmente, verificar arquivos):
```bash
docker compose exec app bash
```

### Reiniciar o ambiente (Derrubar e Subir)
Se algo travar ou você mudar configurações:
```bash
docker compose down
docker compose up -d
```

### Forçar recriação da imagem
Se você alterou o `Dockerfile` (ex: adicionou uma nova extensão), precisa reconstruir:
```bash
docker compose up -d --build
```

---

## 7. Dicas para Sistemas Legados

### Conexão com Banco de Dados
Como os sistemas agora rodam dentro de um container isolado, `localhost` refere-se ao próprio container, não à sua máquina.

*   **Para conectar num banco na sua máquina (Host):**
    *   Host: `host.docker.internal` (configure isso no seu `database.php` ou `config.php`).
*   **Para conectar num banco em outro servidor da rede:**
    *   Host: IP do servidor (ex: `192.168.1.50`). O container tem acesso à rede externa por padrão.

### Permissões de Arquivos
O Apache no container roda geralmente como usuário `www-data` (ID 33). No Linux, pode haver conflito de permissão de escrita (ex: uploads, logs).
*   **Solução rápida (Dev):** Dê permissão total na pasta `htdocs` local: `chmod -R 777 htdocs`.
*   **Solução correta:** Alinhar o UID do usuário do container com o seu usuário local (avançado).

### VirtualHosts (Opcional)
Se você usava domínios como `sistema.local`, pode configurar VirtualHosts criando um arquivo `vhosts.conf` e mapeando-o para `/etc/apache2/sites-enabled/` via volumes, mas para manter a simplicidade e compatibilidade com a estrutura de pastas do XAMPP (`localhost/pasta`), a configuração padrão acima é ideal.

---

## 8. Versionamento com Git (Pull/Push)

Esta é uma dúvida comum. Existem duas formas de trabalhar com Git neste ambiente:

### Opção A: Git na sua Máquina (Recomendado)
Como a pasta `htdocs` está mapeada dentro do container, você **não precisa** rodar o git lá dentro.
Use o Git instalado no seu computador (Host), ou ferramentas visuais como GitKraken, VS Code, SourceTree.

1.  No seu terminal local, navegue até a pasta do projeto: `cd htdocs/meu-projeto`
2.  Rode `git pull`, `git push` normalmente.
3.  O código atualizado aparece instantaneamente para o servidor Apache dentro do container.

**Vantagem:** Não precisa configurar chaves SSH nem senhas dentro do container.

### Opção B: Git dentro do Container
Se você realmente precisa rodar comandos git de dentro do container (ex: scripts de deploy automatizado):

1.  A imagem Docker criada neste manual já inclui o `git` instalado.
2.  Entre no container:
    ```bash
    docker compose exec app bash
    ```
3.  Navegue até a pasta: `cd /var/www/html/meu-projeto`
4.  Rode os comandos git.
    *   **Atenção:** Você precisará digitar suas credenciais (usuário/senha) ou configurar chaves SSH dentro do container a cada reinicialização, pois o container é efêmero (perde dados que não estão nos volumes ao ser recriado).

---

## 9. Como Transferir Arquivos (Windows -> Linux)

Esta etapa depende de onde seu Linux está rodando.

### Cenário A: Servidor Remoto (VPS, Cloud, Outra máquina)
A forma mais fácil é usar o **FileZilla** (ou WinSCP) via SFTP.

> **Importante:** Você **NÃO** precisa instalar nada no servidor Linux. O servidor já tem o serviço SSH que aceita a conexão. O FileZilla é instalado apenas no **seu Windows**.

1.  Instale o **FileZilla Client** no seu Windows.
2.  Abra o FileZilla e configure:
    *   **Host:** IP do servidor Linux (ex: `192.168.1.50` ou `meusite.com`)
    *   **Usuário/Senha:** Os mesmos que você usa para entrar no terminal.
    *   **Porta:** `22` (SFTP).
3.  Clique em **Conexão Rápida**.
4.  No lado esquerdo (Windows), navegue até `C:\xampp\htdocs`.
5.  No lado direito (Linux), navegue até a pasta criada: `/home/seu_usuario/php56/htdocs`.
6.  Arraste as pastas dos projetos da esquerda para a direita.

> **Dica de Ouro:** Se tiver muitos arquivos pequenos, **compacte (zipe)** tudo numa pasta única no Windows (`projetos.zip`).
> Prefira usar **.ZIP**, pois o Linux abre nativamente com `unzip projetos.zip`.
>
> **Se usar .RAR:** O Linux não abre .rar por padrão. Você precisará instalar o descompactador antes:
> 1. `sudo apt-get install unrar`
> 2. `unrar x projetos.rar`

### Dúvida Comum: "Posso usar o PuTTY?"
O **PuTTY** serve apenas para digitar comandos (terminal), ele não envia arquivos.
Porém, se você instalou o pacote completo do PuTTY, você tem uma ferramenta chamada `pscp` (linha de comando) ou pode instalar o **WinSCP**.

*   **Recomendação:** Baixe o **WinSCP** ou **FileZilla**. Eles usam a mesma conexão SSH do PuTTY (porta 22), mas permitem arrastar e soltar arquivos visualmente.

### Cenário B: WSL2 (Linux dentro do Windows)
Se você está rodando o Linux no próprio Windows via WSL, você pode acessar os arquivos do Windows diretamente pelo terminal.

1.  Abra o terminal do seu Linux (Ubuntu/Debian).
2.  Rode o comando de cópia:
    ```bash
    # Copia tudo do XAMPP para a pasta do projeto atual
    cp -r /mnt/c/xampp/htdocs/* ~/php56/htdocs/
    ```
    *(Nota: `/mnt/c/` é como o Linux enxerga seu Disco C:)*

### Erro: "service 'web' is not running" ou Container Caindo
Se você roda `docker compose up -d`, mas logo depois ele morre (Exit 1), o comando `exec` não vai funcionar.

**Como descobrir o motivo da morte:**
Rode o container sem o modo "detached" (sem o `-d`) para ver o erro na tela:
```bash
docker compose up
```
*(Para sair, use Ctrl+C)*.

Erros comuns que derrubam o container:
*   Porta 80 já em uso por outro serviço (Apache/Nginx do servidor).
*   Erro de sintaxe grave no Apache.

### Erro: "Session: Configured save path '' is not a directory"
O CodeIgniter está tentando salvar a sessão numa pasta que não existe ou não tem permissão.

**Solução:**
1.  Edite o arquivo `application/config/config.php` do seu projeto.
2.  Procure por `$config['sess_save_path']`.
3.  Altere para:
    ```php
    $config['sess_save_path'] = '/tmp';
    ```
    *(A pasta `/tmp` sempre existe no Linux e tem permissão de escrita).*

### Erro: "Unable to locate the model you have specified: Login_model"
Este é o erro mais clássico de migração Windows -> Linux.

*   **No Windows:** `Login_model.php`, `login_model.php` e `LOGIN_MODEL.PHP` são o mesmo arquivo.
*   **No Linux:** Eles são arquivos diferentes. O Linux é *Case Sensitive* (diferencia maiúsculas de minúsculas).

**Solução:**
O CodeIgniter (e boas práticas PHP) exige que a **Classe** e o **Arquivo** tenham a inicial maiúscula.
1.  Vá na pasta `application/models/`.
2.  Renomeie `login_model.php` (tudo minúsculo) para `Login_model.php` (Primeira letra maiúscula).
3.  Faça o mesmo para Controllers e Libraries se der erro similar.

### Erro: "A conexão foi recusada" ao usar HTTPS
O Docker que configuramos roda apenas na porta **80 (HTTP)**. Não configuramos certificado SSL (HTTPS) neste manual.

*   **Errado:** `https://10.0.140.131/painel` (Vai recusar a conexão)
*   **Certo:** `http://10.0.140.131/painel` (Sem o 's')

**Solução:**
Verifique a URL no navegador. Se o Chrome estiver forçando HTTPS, tente abrir numa aba anônima ou limpar o cache.

### Erro: "Cannot modify header information - headers already sent"
Este erro diz exatamente onde está o problema: "output started at .../util_helper.php:749".
Isso acontece porque existe algum espaço em branco, quebra de linha ou caractere invisível (BOM) **antes** do PHP tentar redirecionar a página.

**Solução:**
1.  Abra o arquivo mencionado no erro (ex: `application/helpers/util_helper.php` ou `Template.php`).
2.  **Verifique a linha 1:** Se houver qualquer espaço antes de `<?php`, apague.
3.  **Verifique a última linha:** Se o arquivo termina com `?>`, remova essa tag.
    *   Se não tiver tag de fechamento, garanta que não há linhas em branco extras no final do arquivo.

**Variação: "output started at .../core/Exceptions.php"**
Isso significa que ocorreu um **outro erro** antes (ex: Banco de dados, Arquivo não encontrado) e o CodeIgniter tentou exibir esse erro.
*   **Solução:** Ignore o aviso dos headers e procure pelo **erro real** que está aparecendo na tela (geralmente acima desse aviso) ou nos logs.

---

## 11. Resumo da Migração

1.  Instale Docker e Compose.
2.  Crie as pastas `docker` e `htdocs`.
3.  Copie os arquivos `Dockerfile` e `docker-compose.yml`.
4.  Coloque seus projetos em `htdocs`.
5.  Rode `docker compose up -d`.
6.  Ajuste as strings de conexão dos bancos de dados (host) se necessário.
