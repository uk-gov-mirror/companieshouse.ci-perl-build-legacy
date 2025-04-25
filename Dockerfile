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
# and Test::Harness (the latter provides a TAP harness for running tests with the 'prove' command)
RUN source /opt/perlbrew/etc/bashrc && \
    perlbrew install -v perl-${perl_version} ${perl_build_args} && \
    perlbrew install-cpanm -v && \
    perlbrew use perl-${perl_version} && \
    cpanm Test::Harness && \
    perlbrew clean

# Set local time zone
RUN unlink /etc/localtime && ln -s /usr/share/zoneinfo/Europe/London /etc/localtime
