FROM amazonlinux:2023

ARG perlbrew_root=/opt/perlbrew

ARG perl_version=5.10.1
ARG perl_build_args=-Dusethreads

# Update system packages and install build tooling
RUN dnf update && \
    dnf upgrade -y && \
    dnf install -y gcc \
        awscli-2 \
        bzip2 \
        expat-devel \
        file \
        gcc-c++ \
        git \
        glibc-langpack-en \
        gzip \
        openssl \
        openssl-devel \
        patch \
        perl-deprecate \
        perl-ExtUtils-MakeMaker \
        procps-ng \
        tar \
        unzip \
        zip && \
    dnf clean all && \
    rm -rf /var/cache/dnf /tmp/*

ENV LANG="en_GB.UTF-8"
ENV LC_ALL="en_GB.UTF-8"

# Install Perlbrew to support Perl source build
ENV PERLBREW_ROOT="${perlbrew_root}"
RUN curl -L https://install.perlbrew.pl | bash

# Add Perlbrew to PATH environment variable
ENV PATH="${perlbrew_root}/bin:$PATH"

# Patch and build Perl from source tree using additional build arguments and install App::cpanminus
RUN source /opt/perlbrew/etc/bashrc && \
    perlbrew install -j 4 -v perl-${perl_version} ${perl_build_args} && \
    perlbrew install-cpanm -v && \
    perlbrew switch perl-${perl_version} && \
    perlbrew clean

# Install system-wide Perl modules
RUN source /opt/perlbrew/etc/bashrc && cpanm \
    Algorithm::Diff@1.1903 \
    Data::OptList@0.110 \
    Sub::Exporter@0.987 \
    Test::Deep@1.128 \
    Moose@2.2012

# Set local time zone
RUN unlink /etc/localtime && ln -s /usr/share/zoneinfo/Europe/London /etc/localtime
