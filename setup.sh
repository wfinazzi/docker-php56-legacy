#!/bin/bash

# Script de Instalação Automática do Ambiente PHP 5.6 Legado
# Execute este script no servidor Linux para criar toda a estrutura automaticamente.

# Define o nome da pasta principal
PROJECT_DIR="php56"

echo ">>> Criando estrutura de pastas em ./$PROJECT_DIR..."
mkdir -p "$PROJECT_DIR/docker"
mkdir -p "$PROJECT_DIR/htdocs"

# Entra na pasta
cd "$PROJECT_DIR"

echo ">>> Criando Dockerfile..."
cat > docker/Dockerfile << 'EOF'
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

# Instalar extensões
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
    mcrypt

# Habilitar mod_rewrite do Apache
RUN a2enmod rewrite

# Configuração básica do FreeTDS para compatibilidade
RUN echo "[global]\n\
tds version = 8.0\n\
text size = 64512\n\
client charset = UTF-8" > /etc/freetds/freetds.conf

WORKDIR /var/www/html
EOF

echo ">>> Criando docker-compose.yml..."
cat > docker-compose.yml << 'EOF'
services:
  app:
    build: 
      context: .
      dockerfile: docker/Dockerfile
    container_name: legado_php56
    ports:
      - "80:80"
    volumes:
      - ./htdocs:/var/www/html
    environment:
      - ALLOW_OVERRIDE=true
    restart: unless-stopped
    # extra_hosts:
    #   - "host.docker.internal:host-gateway"
EOF

echo ">>> Criando arquivo de teste index.php..."
cat > htdocs/index.php << 'EOF'
<?php
echo "<h1>Ambiente PHP 5.6 Configurado com Sucesso!</h1>";
echo "<p>Este arquivo foi gerado automaticamente pelo script de setup.</p>";
echo "<h3>Extensões Carregadas:</h3><ul>";
foreach (get_loaded_extensions() as $ext) { echo "<li>$ext</li>"; }
echo "</ul>";
phpinfo();
?>
EOF

echo ">>> Estrutura criada com sucesso!"
echo ""
echo "Para iniciar o ambiente, execute:"
echo "  cd $PROJECT_DIR"
echo "  docker compose up -d"
echo ""
echo "Depois, coloque seus projetos dentro da pasta '$PROJECT_DIR/htdocs'."
