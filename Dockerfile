# KaBarangay: one container serves the API and the website.
#
# The website is built on the developer's PC (prepare-deploy.cmd puts it in
# hosting/web), because building Flutter needs more memory than Render's free
# build machine has. Here we only compile the Dart server.

# ---- 1. Compile the API -------------------------------------------------------
FROM debian:bookworm-slim AS build
ARG DART_VERSION=3.13.2
RUN apt-get update && apt-get install -y --no-install-recommends curl unzip ca-certificates \
    && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL -o /tmp/dart.zip \
      "https://storage.googleapis.com/dart-archive/channels/stable/release/${DART_VERSION}/sdk/dartsdk-linux-x64-release.zip" \
    && unzip -q /tmp/dart.zip -d /opt && rm /tmp/dart.zip
ENV PATH="/opt/dart-sdk/bin:${PATH}"
WORKDIR /src
COPY pubspec.yaml pubspec.lock ./
COPY packages/shared_models packages/shared_models
COPY backend backend
# The Flutter app is not needed for the server: leave it out of the workspace.
RUN sed -i '/apps\/kabarangay/d; /packages\/shared_ui/d' pubspec.yaml \
    && dart pub get \
    && mkdir -p /out \
    && dart compile exe backend/bin/server.dart -o /out/server

# ---- 2. Small runtime image ---------------------------------------------------
FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --uid 10001 app
WORKDIR /app
COPY --from=build /out/server /app/server
COPY hosting/web /app/web
COPY backend/migrations /app/migrations
RUN mkdir -p /app/uploads && chown -R app /app
USER app
ENV PORT=8080 WEB_DIR=/app/web UPLOADS_DIR=/app/uploads RUN_MIGRATIONS=true SMS_MODE=simulated
EXPOSE 8080
CMD ["/app/server"]
