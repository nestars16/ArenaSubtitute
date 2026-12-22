FROM rust:1.90-trixie AS toolchain
RUN apt-get update && apt-get install -y --no-install-recommends \
    lld qt6-base-dev qt6-declarative-dev qt6-multimedia-dev \
    qt6-shadertools-dev qt6-shader-baker qt6-wayland \
    qml6-module-qtquick qml6-module-qtquick-controls qml6-module-qtquick-layouts \
    qml6-module-qtquick-dialogs qml6-module-qtquick-window qml6-module-qtquick-templates \
    qml6-module-qtqml-workerscript qml6-module-qtmultimedia \
    libgl1-mesa-dri libegl1 mesa-utils mesa-va-drivers vainfo \
    fonts-dejavu-core ffmpeg xvfb xauth \
    && rm -rf /var/lib/apt/lists/*
ENV QMAKE=/usr/bin/qmake6 QT_VERSION_MAJOR=6 QT_QUICK_CONTROLS_STYLE=Basic QT_MEDIA_BACKEND=ffmpeg LANG=C.UTF-8
WORKDIR /app
FROM toolchain AS app
COPY . .
RUN --mount=type=cache,target=/usr/local/cargo/registry --mount=type=cache,target=/app/target \
    bash scripts/compile-effects.sh && cargo build --release --locked && cargo test --release --locked \
    && cp target/release/arena-substitute /usr/local/bin/arena-substitute
CMD ["arena-substitute"]
