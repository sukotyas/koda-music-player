# The computer that builds Koda for Linux. Ubuntu 22.04 is deliberately old:
# what is built here also runs on newer systems, but not the other way around.
# See tool/build_linux.sh for how it is used.
FROM ubuntu:22.04

# Keep downloaded packages, so that a changed list doesn't fetch them all again.
RUN rm -f /etc/apt/apt.conf.d/docker-clean
RUN --mount=type=cache,id=koda-apt,target=/var/cache/apt/archives \
    apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates clang cmake curl dpkg-dev file git libgtk-3-dev \
        libstdc++-12-dev lld llvm ninja-build pkg-config rpm unzip xz-utils zip \
    && rm -rf /var/lib/apt/lists/*

ENV PATH=/koda/flutter/bin:$PATH PUB_CACHE=/koda/packages
RUN git config --global --add safe.directory '*'
WORKDIR /koda
