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
