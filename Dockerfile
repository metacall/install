#
#	MetaCall Install Script by Parra Studios
#	Cross-platform set of scripts to install MetaCall infrastructure.
#
#	Copyright (C) 2016 - 2024 Vicente Eduardo Ferrer Garcia <vic798@gmail.com>
#
#	Licensed under the Apache License, Version 2.0 (the "License");
#	you may not use this file except in compliance with the License.
#	You may obtain a copy of the License at
#
#		http://www.apache.org/licenses/LICENSE-2.0
#
#	Unless required by applicable law or agreed to in writing, software
#	distributed under the License is distributed on an "AS IS" BASIS,
#	WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
#	See the License for the specific language governing permissions and
#	limitations under the License.
#

ARG METACALL_INSTALL_CERTS=certificates_local

FROM scratch AS testing

# Image descriptor
LABEL copyright.name="Vicente Eduardo Ferrer Garcia" \
	copyright.address="vic798@gmail.com" \
	maintainer.name="Vicente Eduardo Ferrer Garcia" \
	maintainer.address="vic798@gmail.com" \
	vendor="MetaCall Inc." \
	version="0.1"

# The proxy runs on the build host. Only its certificates are copied.
FROM --platform=$BUILDPLATFORM metacall/install_nginx AS certificates_local

# Remote certificates
FROM debian:bookworm-slim AS certificates_remote

RUN mkdir -p /etc/ssl/certs/

FROM ${METACALL_INSTALL_CERTS} AS certificates

# Debian Base (root)
FROM debian:bookworm-slim AS debian_root

ENV METACALL_INSTALL_DEBUG=1

COPY --from=certificates /etc/ssl/certs/ /etc/ssl/certs/

COPY test/ /test/

# Install dependencies and set up a sudo user without password
RUN apt-get update \
	&& apt-get install -y --no-install-recommends sudo curl wget ca-certificates \
	&& apt-get clean && rm -rf /var/lib/apt/lists/ \
	&& printf "\nca_directory=/etc/ssl/certs" | tee -a /etc/wgetrc \
	&& update-ca-certificates \
	&& adduser --disabled-password --gecos "" user \
	&& usermod -aG sudo user \
	&& echo "user ALL=(ALL) NOPASSWD:ALL" >> /etc/sudoers \
	&& chown -R user /test \
	&& chmod -R 700 /test

# Debian Base (user)
FROM debian_root AS debian_user

USER user

# Test install debian with root and wget from path
FROM debian_root AS test_debian_root_wget_from_path
ARG TARGETARCH

RUN wget https://github.com/metacall/distributable-linux/releases/latest/download/metacall-tarball-linux-${TARGETARCH}.tar.gz \
	&& wget -O - https://raw.githubusercontent.com/metacall/install/master/install.sh | bash -s -- --from-path /metacall-tarball-linux-${TARGETARCH}.tar.gz \
	&& metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)'

# Test install Debian with root and curl
FROM debian_root AS test_debian_root_curl

RUN curl -sL https://raw.githubusercontent.com/metacall/install/master/install.sh | bash \
	&& metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)'

# Test certificates in Debian with root (comparing against <!doctype html> in buffer format)
FROM test_debian_root_curl AS test_debian_root_certificates

RUN export WEB_RESULT="`printf 'load py /test/script.py\ninspect\ncall fetch_https(\"www.google.com\")\nexit' | metacall`" \
	&& export WEB_BUFFER="[\n   60,  33, 100, 111, 99,\n  116, 121, 112, 101, 32,\n  104, 116, 109, 108, 62\n]" \
	&& [ -z "${WEB_RESULT##*$WEB_BUFFER*}" ] || exit 1

# Test install Debian with root and wget
FROM debian_root AS test_debian_root_wget

RUN wget -O - https://raw.githubusercontent.com/metacall/install/master/install.sh | bash \
	&& metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)'

# Test install Debian without root and curl
FROM debian_user AS test_debian_user_curl

RUN curl -sL https://raw.githubusercontent.com/metacall/install/master/install.sh | bash \
	&& metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)'

# Test uninstall Debian without root and curl
FROM test_debian_user_curl AS test_debian_user_curl_uninstall

RUN curl -sL https://raw.githubusercontent.com/metacall/install/master/install.sh \
		| bash -s -- --uninstall \
	&& [ ! -f "/usr/local/bin/metacall" ]

# Test uninstall Debian without root and curl, checking if it preserves existing files
FROM debian_user AS test_debian_user_curl_uninstall_existing_files

RUN sudo mkdir -p /gnu \
	&& curl -sL https://raw.githubusercontent.com/metacall/install/master/install.sh | bash \
	&& metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)' \
	&& curl -sL https://raw.githubusercontent.com/metacall/install/master/install.sh \
		| bash -s -- --uninstall \
	&& [ ! -f "/usr/local/bin/metacall" ] \
	&& [ -d /gnu ]

# Test install debug Debian without root and curl
FROM debian_user AS test_debian_user_curl_debug

RUN curl -sL https://raw.githubusercontent.com/metacall/install/master/install.sh | bash -s -- --debug \
	&& metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)'

# TODO:
# When implementing timestamp support:
#
# Create a test that has a /gnu folder, then install metacall, then update the mtime of a random file
# from metacall installation, then uninstall and then verify that /gnu and the random file that has been
# update are still present after the uninstall process

# Test certificates in Debian with user (comparing against <!doctype html> in buffer format)
FROM test_debian_user_curl AS test_debian_user_certificates

RUN export WEB_RESULT="`printf 'load py /test/script.py\ninspect\ncall fetch_https(\"www.google.com\")\nexit' | metacall`" \
	&& export WEB_BUFFER="[\n   60,  33, 100, 111, 99,\n  116, 121, 112, 101, 32,\n  104, 116, 109, 108, 62\n]" \
	&& [ -z "${WEB_RESULT##*$WEB_BUFFER*}" ] || exit 1

# Test install Debian without root and wget
FROM debian_user AS test_debian_user_wget

RUN wget -O - https://raw.githubusercontent.com/metacall/install/master/install.sh | bash \
	&& metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)'

# Test reinstall Debian without root and wget
FROM test_debian_user_wget AS test_debian_user_wget_reinstall

RUN wget -O - https://raw.githubusercontent.com/metacall/install/master/install.sh | bash -s -- --update \
	&& metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)'

# Test pip installation
FROM test_debian_user_wget AS test_debian_user_pip

RUN metacall pip3 install -r /test/requirements.txt \
	&& metacall /test/requirements.py | grep '123456'

# Test npm installation
FROM test_debian_user_wget AS test_debian_user_npm

WORKDIR /test

RUN metacall npm install \
	&& metacall /test/package.js | grep 'eyJhbGciOiJIUzI1NiJ9.eWVldA.bS3dTiCfusUIIqeH3484ByiBZC_cH0y8G5vonpPdqXA'

# Test PYTHONPATH
FROM test_debian_user_wget AS test_debian_user_pythonpath

RUN metacall /test/async.py | grep 'Async Done'

# Fedora Base (root)
FROM fedora:latest AS fedora_root

ENV METACALL_INSTALL_DEBUG=1

COPY --from=certificates /etc/ssl/certs/ /etc/pki/ca-trust/source/anchors/

COPY test/ /test/

# Install dependencies and set up a sudo user without password
RUN dnf update -y \
	&& dnf install -y sudo curl wget ca-certificates findutils util-linux gawk \
	&& dnf clean all \
	&& printf "\nca_directory=/etc/ssl/certs" | tee -a /etc/wgetrc \
	&& update-ca-trust extract \
	&& adduser user \
	&& usermod -aG wheel user \
	&& echo "user ALL=(ALL) NOPASSWD:ALL" >> /etc/sudoers \
	&& chown -R user /test \
	&& chmod -R 700 /test

# Fedora Base (user)
FROM fedora_root AS fedora_user

USER user

# Test install Fedora with root and curl
FROM fedora_root AS test_fedora_root_curl

RUN curl -sL https://raw.githubusercontent.com/metacall/install/master/install.sh | bash \
	&& metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)'

# Test install Fedora with root and wget
FROM fedora_root AS test_fedora_root_wget

RUN wget -O - https://raw.githubusercontent.com/metacall/install/master/install.sh | bash \
	&& metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)'

# Test install Fedora without root and curl
FROM fedora_user AS test_fedora_user_curl

RUN curl -sL https://raw.githubusercontent.com/metacall/install/master/install.sh | bash \
	&& metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)'

# Test install Fedora without root and wget
FROM fedora_user AS test_fedora_user_wget

RUN wget -O - https://raw.githubusercontent.com/metacall/install/master/install.sh | bash \
	&& metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)'

# Test uninstall Fedora
FROM test_fedora_user_wget AS test_fedora_user_wget_uninstall

RUN wget -O - https://raw.githubusercontent.com/metacall/install/master/install.sh \
	| sh -s -- --uninstall \
	&& [ ! -f "/usr/local/bin/metacall" ]

# Alpine Base (root)
FROM alpine:latest AS alpine_root

ENV METACALL_INSTALL_DEBUG=1

COPY --from=certificates /etc/ssl/certs/ /etc/ssl/certs/

COPY test/ /test/

# Install dependencies and set up a sudo user without password
# musl-utils provides getconf LONG_BIT for 32-bit userspace on a 64-bit kernel.
RUN apk update \
	&& apk add --no-cache sudo curl wget ca-certificates musl-utils \
	&& rm -rf /var/cache/apk/* \
	&& printf "\nca_directory=/etc/ssl/certs" | tee -a /etc/wgetrc \
	&& update-ca-certificates \
	&& adduser --disabled-password --gecos "" user \
	&& echo "user ALL=(ALL) NOPASSWD:ALL" >> /etc/sudoers \
	&& chown -R user /test \
	&& chmod -R 700 /test

# Alpine Base (user)
FROM alpine_root AS alpine_user

USER user

# Test install Alpine with root and curl
FROM alpine_root AS test_alpine_root_curl

RUN curl -sL https://raw.githubusercontent.com/metacall/install/master/install.sh | sh \
	&& metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)'

# Test install Alpine with root and wget
FROM alpine_root AS test_alpine_root_wget

RUN wget -O - https://raw.githubusercontent.com/metacall/install/master/install.sh | sh \
	&& metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)'

# Test install Alpine without root and curl
FROM alpine_user AS test_alpine_user_curl

RUN curl -sL https://raw.githubusercontent.com/metacall/install/master/install.sh | sh \
	&& metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)'

# Test install Alpine without root and wget
FROM alpine_user AS test_alpine_user_wget

RUN wget -O - https://raw.githubusercontent.com/metacall/install/master/install.sh | sh \
	&& metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)'

# Test update Alpine
FROM test_alpine_user_wget AS test_alpine_user_wget_update

RUN wget -O - https://raw.githubusercontent.com/metacall/install/master/install.sh \
	| sh -s -- --update \
	| grep 'MetaCall has been installed'

# Test uninstall Alpine
FROM test_alpine_user_wget AS test_alpine_user_wget_uninstall

RUN wget -O - https://raw.githubusercontent.com/metacall/install/master/install.sh \
	| sh -s -- --uninstall \
	&& [ ! -f "/usr/local/bin/metacall" ]

# BusyBox Base
FROM busybox:stable-uclibc AS test_busybox

ENV METACALL_INSTALL_DEBUG=1

# Busybox wget fails with self signed certificates so we avoid the tests
FROM test_busybox AS busybox_fail_certificates_local

# Test install BusyBox fail due to lack of SSL implementation in wget (if it fails, then the test passes)
FROM test_busybox AS busybox_fail_certificates_remote

RUN wget -O - https://raw.githubusercontent.com/metacall/install/master/install.sh | sh \
	|| if [ $? -ne 0 ]; then exit 0; else exit 1; fi

FROM busybox_fail_${METACALL_INSTALL_CERTS} AS test_busybox_fail

# BusyBox Base (with sources)
FROM test_busybox AS test_busybox_base

COPY test/ /test/

# Busybox wget fails with self signed certificates so we avoid the tests
FROM test_busybox_base AS busybox_without_certificates_local
FROM busybox_without_certificates_local AS busybox_uninstall_without_certificates_local

# Test install BusyBox without certificates
FROM test_busybox_base AS busybox_without_certificates_remote

RUN wget --no-check-certificate -O - https://raw.githubusercontent.com/metacall/install/master/install.sh \
	| sh -s -- --no-check-certificate \
	&& sh /usr/local/bin/metacall /test/script.js | grep '123456' \
	&& metacall deploy --version | grep -e '^v.*\..*\..*' \
	&& metacall faas --version | grep -e '^v.*\..*\..*' \
	&& printf "load mock test.mock\ninspect\nexit" \
		| metacall \
		| grep -e 'function three_str(a_str, b_str, c_str)'

# Test uninstall BusyBox without certificates
FROM busybox_without_certificates_remote AS busybox_uninstall_without_certificates_remote

RUN wget --no-check-certificate -O - https://raw.githubusercontent.com/metacall/install/master/install.sh \
	| sh -s -- --no-check-certificate --uninstall \
	&& [ ! -f "/usr/local/bin/metacall" ]

# Test install BusyBox
FROM busybox_without_${METACALL_INSTALL_CERTS} AS test_busybox_without_certificates

# Test uninstall BusyBox
FROM busybox_uninstall_without_${METACALL_INSTALL_CERTS} AS test_busybox_uninstall_without_certificates
