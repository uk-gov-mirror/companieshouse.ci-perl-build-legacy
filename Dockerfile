# syntax=docker/dockerfile:1.19.0

FROM amazonlinux:2023

# Install build dependencies
RUN dnf update -y \
    && dnf install -y \
        awscli \
        expat-devel \
        gcc \
        gdbm-devel \
        git \
        gzip \
        libaio \
        libnsl \
        libtool \
        libxcrypt-compat \
        libxslt \
        make \
        openssl-devel \
        patch \
        pcre-devel \
        perl \
        tar \
        zlib-devel \
    && dnf clean all \
    && rm -rf /var/cache/dnf /tmp/*

# Install Oracle Instant Client and Apache Xerces
RUN --mount=type=secret,id=aws-access-key-id,env=AWS_ACCESS_KEY_ID \
    --mount=type=secret,id=aws-secret-access-key,env=AWS_SECRET_ACCESS_KEY \
    mkdir /rpms \
    && aws s3 cp s3://ch-public-rpms/xerces-c-legacy-2.7.0-3.x86_64.rpm /rpms \
    && aws s3 cp s3://ch-public-rpms/oracle-instantclient11.2-basic-11.2.0.4.0-1.x86_64.rpm /rpms \
    && aws s3 cp s3://ch-public-rpms/oracle-instantclient11.2-devel-11.2.0.4.0-1.x86_64.rpm /rpms \
    && aws s3 cp s3://ch-public-rpms/oracle-instantclient11.2-sqlplus-11.2.0.4.0-1.x86_64.rpm /rpms \
    && rpm -i /rpms/* \
    && rm -rf /rpms

ENV ORACLE_HOME=/usr/lib/oracle/11.2/client64

# Update linker cache for Oracle Instant Client libraries
RUN echo "/usr/lib/oracle/11.2/client64/lib" > /etc/ld.so.conf.d/oracle-instant-client.conf \
   && ldconfig

WORKDIR /usr/src

# Compile Perl 5.10.1; explicit compiler options are set here to mimic those
# of the Perl interpreter in our previous build environment as closely as possible 
# which should avoid compatibility issues with XS modules in chl-perl-deps artifacts
COPY patches/0001-pp-guard-fix-for-old-glibc-bug-libcrypt /root
RUN curl -LO https://www.cpan.org/src/5.0/perl-5.10.1.tar.gz \
    && tar xzf perl-5.10.1.tar.gz \
    && cd perl-5.10.1 \
    && mv /root/0001-pp-guard-fix-for-old-glibc-bug-libcrypt . \
    && patch -p1 < 0001-pp-guard-fix-for-old-glibc-bug-libcrypt \
    && ./Configure -des \
        -Doptimize='-O2 -g -pipe -Wall -Wp,-D_FORTIFY_SOURCE=2 -fexceptions -fstack-protector --param=ssp-buffer-size=4 -m64 -mtune=generic' \
        -DDEBUGGING=-g \
        -Dversion=5.10.1 \
        -Dmyhostname=localhost \
        -Dperladmin=root@localhost \
        -Dcc=gcc \
        -Dcf_by='Companies House ci-perl-build-legacy project build' \
        -Dprefix=/usr \
        -Dvendorprefix=/usr \
        -Dsiteprefix=/usr/local \
        -Dsitelib=/usr/local/share/perl5 \
        -Dsitearch=/usr/local/lib64/perl5 \
        -Dprivlib=/usr/share/perl5 \
        -Darchlib=/usr/lib64/perl5 \
        -Dvendorlib=/usr/share/perl5/vendor_perl \
        -Dvendorarch=/usr/lib64/perl5/vendor_perl \
        -Dinc_version_list=5.10.0 \
        -Darchname=x86_64-linux-thread-multi \
        -Dlibpth='/usr/local/lib64 /lib64 /usr/lib64' \
        -Duseshrplib \
        -Dusethreads \
        -Duseithreads \
        -Duselargefiles \
        -Dd_dosuid \
        -Dd_semctl_semun \
        -Di_db \
        -Ui_ndbm \
        -Di_gdbm \
        -Di_shadow \
        -Di_syslog \
        -Dman3ext=3pm \
        -Duseperlio \
        -Dinstallusrbinperl=n \
        -Ubincompat5005 \
        -Uversiononly \
        -Dpager=/usr/bin/less \
        -Dd_gethostent_r_proto \
        -Ud_endhostent_r_proto \
        -Ud_sethostent_r_proto \
        -Ud_endprotoent_r_proto \
        -Ud_setprotoent_r_proto \
        -Ud_endservent_r_proto \
        -Ud_setservent_r_proto \
        -Dscriptdir=/usr/bin \
        -Dusesitecustomize \
    && make \
    && make install \
    && rm -rf perl-5.10.1*

ENV PATH="/opt/perl-5.10.1/bin:${PATH}"

# Compile Apache HTTP Server 2.2.15
RUN curl -LO https://archive.apache.org/dist/httpd/httpd-2.2.15.tar.gz \
    && tar xzf httpd-2.2.15.tar.gz \
    && cd httpd-2.2.15 \
    && ./configure --prefix=/opt/apache2.2 --enable-so --enable-mods-shared=all \
    && make \
    && make install \
    && rm -rf httpd-2.2.15*

ENV PATH="/opt/apache2.2/bin:${PATH}"

# Compile mod_perl 2.0.4
RUN curl -LO  https://archive.apache.org/dist/perl/mod_perl-2.0.4.tar.gz \
    && tar xzf mod_perl-2.0.4.tar.gz \
    && cd mod_perl-2.0.4 \
    && perl Makefile.PL MP_APXS=/opt/apache2.2/bin/apxs \
    && make \
    && make install \
    && rm -rf mod_perl-2.0.4*

# Dependency fixes

# libgdbm.so.2 is a dependency of perl5/x86_64-linux-thread-multi/auto/XML/LibXSLT/LibXSLT.so; this is a
# workaround at best and the ABI may not be compatible
RUN ln -s /lib64/libgdbm.so.6 /lib64/libgdbm.so.2

# libgcrypt.so.11 is a dependency of perl5/x86_64-linux-thread-multi/auto/XML/LibXSLT/LibXSLT.so
RUN curl -LO https://rpmfind.net/linux/atrpms/sl6-x86_64/atrpms/testing/libgcrypt11-1.4.0-15.el6.x86_64.rpm \
    && rpm -i libgcrypt11-1.4.0-15.el6.x86_64.rpm \
    && rm libgcrypt11-1.4.0-15.el6.x86_64.rpm

# libdb-4.7.so is a dependency of perl5/x86_64-linux-thread-multi/auto/XML/LibXSLT/LibXSLT.so; these packages are
# sourced from Amazon Linux 2 and should remain compatible with amazonlinux:2023
RUN curl -LO https://cdn.amazonlinux.com/2/core/2.0/x86_64/6b0225ccc542f3834c95733dcf321ab9f1e77e6ca6817469771a8af7c49efe6c/../../../../../blobstore/d22888ce0d27d957602f52ad9fccc147f05ad22040cb1b907e43e6fc566475a0/compat-db-headers-4.7.25-28.amzn2.noarch.rpm \
    && rpm -i compat-db-headers-4.7.25-28.amzn2.noarch.rpm \
    && rm compat-db-headers-4.7.25-28.amzn2.noarch.rpm \
    && curl -LO https://cdn.amazonlinux.com/2/core/2.0/x86_64/6b0225ccc542f3834c95733dcf321ab9f1e77e6ca6817469771a8af7c49efe6c/../../../../../blobstore/6a417ef550454869b1444d62bf8588079775d890ceb44a43a636aa9145e6337a/compat-db47-4.7.25-28.amzn2.x86_64.rpm \
    && rpm -i compat-db47-4.7.25-28.amzn2.x86_64.rpm \
    && rm compat-db47-4.7.25-28.amzn2.x86_64.rpm

# Install libapreq2 (provides libapreq2.so.3, Apache2::Request, and Apache2::Cookie)
RUN curl -LO https://www.apache.org/dist/httpd/libapreq/libapreq2-2.17.tar.gz \
    && tar -xzf libapreq2-2.17.tar.gz \
    && cd libapreq2-2.17 \
    && perl Makefile.PL --with-apache2-apxs=/opt/apache2.2/bin/apxs \
    && make \
    && make install \
    && rm -rf libapreq2-2.17*

# Update linker cache for Apache HTTP Server (includes libapreq2 libraries)
RUN echo "/opt/apache2.2/lib" > /etc/ld.so.conf.d/httpd.conf \
    && ldconfig

# Set local time zone
RUN unlink /etc/localtime && ln -s /usr/share/zoneinfo/Europe/London /etc/localtime

# Set system locale
RUN dnf install -y glibc-langpack-en
ENV LANG="en_GB.UTF-8"
ENV LC_ALL="en_GB.UTF-8"
