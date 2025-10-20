# syntax=docker/dockerfile:1.19.0

FROM centos:6.7 AS prebuild

RUN sed -i '/^mirrorlist/s/^/#/;/^#baseurl/{s/#//;s/mirror.centos.org\/centos\/$releasever/linuxsoft.cern.ch\/centos-vault\/6.7/}' /etc/yum.repos.d/CentOS-Base.repo

RUN yum install -y unzip

# Note versions of AWS CLI >2.17.51 require glibc 2.14
RUN curl --tlsv1 "https://awscli.amazonaws.com/awscli-exe-linux-x86_64-2.17.51.zip" -o "awscliv2.zip" && \
    unzip awscliv2.zip && \
    ./aws/install && \
    rm -rf ./aws && \
    rm -f awscliv2.zip

RUN --mount=type=secret,id=aws-access-key-id,env=AWS_ACCESS_KEY_ID \
    --mount=type=secret,id=aws-secret-access-key,env=AWS_SECRET_ACCESS_KEY \
    mkdir /rpms \
    && aws s3 cp s3://ch-public-rpms/xerces-c-legacy-2.7.0-3.x86_64.rpm /rpms \
    && aws s3 cp s3://ch-public-rpms/oracle-instantclient11.2-basic-11.2.0.4.0-1.x86_64.rpm /rpms \
    && aws s3 cp s3://ch-public-rpms/oracle-instantclient11.2-devel-11.2.0.4.0-1.x86_64.rpm /rpms \
    && aws s3 cp s3://ch-public-rpms/oracle-instantclient11.2-sqlplus-11.2.0.4.0-1.x86_64.rpm /rpms

FROM centos:6.7

ARG node_js_version=v6.17.1
ARG node_js_package=node-${node_js_version}-linux-x64
ARG ruby_main_version=2.3
ARG ruby_version=ruby-${ruby_main_version}.4
ARG bundler_version=1.15.0

ENV LC_ALL="en_GB.utf-8"
ENV LANG="en_GB.utf-8"

RUN sed -i '/^mirrorlist/s/^/#/;/^#baseurl/{s/#//;s/mirror.centos.org\/centos\/$releasever/linuxsoft.cern.ch\/centos-vault\/6.7/}' /etc/yum.repos.d/CentOS-Base.repo

RUN yum install -y \
    bzip2 \
    centos-release-scl \
    expat-devel \
    file \
    gcc \
    gcc-c++ \
    git \
    httpd-devel \
    libaio \
    libxslt-devel-1.1.26 \
    mod_perl \
    openssl-devel \
    patch \
    perl-core \
    tar \
    texlive-latex \
    unzip \
    zip

RUN sed -i '/^baseurl/s/mirror.centos.org\/centos\/6/linuxsoft.cern.ch\/centos-vault\/6.7/' /etc/yum.repos.d/{CentOS-SCLo-scl-rh.repo,CentOS-SCLo-scl.repo}

RUN yum update -y \
    ca-certificates \
    curl \
    nss

RUN curl -L http://cpanmin.us -o /usr/local/bin/cpanm \
    && chmod u+x /usr/local/bin/cpanm

RUN yum install -y epel-release

# Sub::Exporter is an unversioned transitive dependency with breaking changes;
# dependency chain: Moose -> Test::CleanNamespaces -> Sub::Exporter
RUN cpanm -v Algorithm::Diff@1.1903 \
    Data::OptList@0.110 \
    Term::ANSIColor@2.02 \
    Test::Deep@1.130 \
    Sub::Exporter@0.987 \
    Moose@2.2013 \
    Devel::Declare@0.006022 \
    ExtUtils::XSBuilder@0.28 \
    Apache::Test@1.43 \
    ModPerl::MM \
    Apache2::Cookie@2.13

RUN curl --tlsv1 -kLO https://nodejs.org/download/release/${node_js_version}/${node_js_package}.tar.gz \
    && tar -C /usr/local -zxf ${node_js_package}.tar.gz \
    && rm -f ${node_js_package}.tar.gz

ENV PATH=/usr/local/${node_js_package}/bin:$PATH

RUN curl --tlsv1 -kLO https://cache.ruby-lang.org/pub/ruby/${ruby_main_version}/${ruby_version}.tar.gz -o ${ruby_version}.tar.gz \
    && tar -xzf ${ruby_version}.tar.gz \
    && rm -f ${ruby_version}.tar.gz \
    && cd ${ruby_version} \
    && ./configure --with-destdir=/ \
    && make \
    && make install

RUN gem install bundler:${bundler_version}

RUN sed -i '/^mirrorlist/s/^/#/;/^#baseurl/{s/#//;s/download/dl/;s/epel/archive\/epel/}' /etc/yum.repos.d/epel.repo

RUN yum install -y \
    libapreq2

RUN curl --tlsv1 "https://awscli.amazonaws.com/awscli-exe-linux-x86_64-2.17.51.zip" -o "awscliv2.zip" \
    && unzip awscliv2.zip \
    && ./aws/install \
    && rm -rf ./aws \
    && rm -f awscliv2.zip

COPY --from=prebuild /rpms /rpms
RUN rpm -i /rpms/xerces-c-legacy-2.7.0-3.x86_64.rpm \
    && rpm -i /rpms/oracle-instantclient11.2-basic-11.2.0.4.0-1.x86_64.rpm \
    && rpm -i /rpms/oracle-instantclient11.2-devel-11.2.0.4.0-1.x86_64.rpm \
    && rpm -i /rpms/oracle-instantclient11.2-sqlplus-11.2.0.4.0-1.x86_64.rpm \
    && rm -rf /rpms

# Update linker cache for Oracle Instant Client libraries
RUN echo "/usr/lib/oracle/11.2/client64/lib" > /etc/ld.so.conf.d/oracle-instantclient.conf \
    && ldconfig

ENV ORACLE_HOME=/usr/lib/oracle/11.2/client64
