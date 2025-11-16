FROM postgres:18-trixie

ENV PGROONGA_VERSION=4.0.4-1
ENV POSTGRESQL_VERSION=18
RUN \
    apt update && \
    apt install -y -V lsb-release wget && \
    wget https://packages.apache.org/artifactory/arrow/debian/apache-arrow-apt-source-latest-$(lsb_release --codename --short).deb && \
    apt install -y -V ./apache-arrow-apt-source-latest-$(lsb_release --codename --short).deb && \
    rm apache-arrow-apt-source-latest-$(lsb_release --codename --short).deb && \
    wget https://packages.groonga.org/debian/groonga-apt-source-latest-$(lsb_release --codename --short).deb && \
    apt install -y -V ./groonga-apt-source-latest-$(lsb_release --codename --short).deb && \
    rm groonga-apt-source-latest-$(lsb_release --codename --short).deb && \
    apt update && \
    apt install -y -V \
    postgresql-${POSTGRESQL_VERSION}-pgdg-pgroonga=${PGROONGA_VERSION} \
    groonga-normalizer-mysql \
    groonga-token-filter-stem \
    groonga-tokenizer-mecab && \
    apt install -y -V postgis* && \
    apt clean && \
    rm -rf /var/lib/apt/lists/*
COPY ./initdb.sh /docker-entrypoint-initdb.d