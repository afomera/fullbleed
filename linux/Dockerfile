# Native pkg/ui build and virtual X11 display for macOS and Linux developers.
FROM debian:trixie-slim
ARG TARGETARCH
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl openssl unzip git make clang lld libc6-dev libwayland-dev libxkbcommon-dev \
    libxcb1-dev libxcb-randr0-dev libfontconfig-dev libharfbuzz-dev libfribidi-dev libfreetype-dev \
    libdbus-1-dev mesa-vulkan-drivers libvulkan1 fonts-dejavu-core fonts-inter \
    xvfb xauth xdotool x11-apps imagemagick && rm -rf /var/lib/apt/lists/*
RUN set -eux; case "$TARGETARCH" in \
    arm64) cpu=arm64; gpu=aarch64; blood_sha=5dfb7513c951b806aa32caf6c2bfedefd07e509571634624f5f27062ad219870; gpu_sha=015fcdf1dbae82e614a783cc38017e5399ae0927a889fe9b69c9b664bc61b47a ;; \
    amd64) cpu=x86_64; gpu=x86_64; blood_sha=48d8559540831112ae35d5699db990eec5176566eee8e3ac29505fd34e62c1e6; gpu_sha=95a4d90c071005a98d03eab348beaa6b07e16eb00d1dcdb9f8348f75eb97ec5a ;; \
    *) exit 1 ;; esac; \
    curl -fsSL --retry 3 "https://github.com/anomalyco/blood/releases/download/v0.0.26/blood-0.0.26-linux-$cpu.tar.gz" -o /tmp/blood.tar.gz; \
    echo "$blood_sha  /tmp/blood.tar.gz" | sha256sum -c -; \
    mkdir /opt/blood; tar xzf /tmp/blood.tar.gz -C /opt/blood; \
    curl -fsSL --retry 3 "https://github.com/gfx-rs/wgpu-native/releases/download/v29.0.1.1/wgpu-linux-$gpu-release.zip" -o /tmp/wgpu.zip; \
    echo "$gpu_sha  /tmp/wgpu.zip" | sha256sum -c -; \
    unzip -q /tmp/wgpu.zip 'include/*' 'lib/libwgpu_native.so' -d /usr/local; ldconfig; \
    rm /tmp/blood.tar.gz /tmp/wgpu.zip
RUN apt-get update && apt-get install -y --no-install-recommends liblzma-dev && rm -rf /var/lib/apt/lists/*
RUN apt-get update && apt-get install -y --no-install-recommends \
    libcurl4-openssl-dev libgdk-pixbuf-2.0-dev webp-pixbuf-loader librsvg2-common zenity dbus-x11 weasyprint \
    && rm -rf /var/lib/apt/lists/*
RUN apt-get update && apt-get install -y --no-install-recommends \
    libgtk-4-1 wayland-protocols libwayland-bin libatk-bridge2.0-dev at-spi2-core python3-pyatspi \
    weston gir1.2-gtk-4.0 x11-xserver-utils fonts-noto-cjk xclip wl-clipboard patchelf \
    && rm -rf /var/lib/apt/lists/*
ENV PATH=/opt/blood:$PATH
WORKDIR /work
