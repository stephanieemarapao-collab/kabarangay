# KaBarangay: one container serves the API and the website.
# Build:  docker build -t kabarangay .
# Run:    docker run -p 8080:8080 -e DATABASE_URL=... kabarangay

# ---- 1. Build the website and compile the API -------------------------------
FROM debian:bookworm-slim AS build
# Same Flutter version as development, straight from the official repository.
ARG FLUTTER_VERSION=3.47.2
RUN apt-get update && apt-get install -y --no-install-recommends \
      git curl unzip xz-utils ca-certificates \
    && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch ${FLUTTER_VERSION} https://github.com/flutter/flutter.git /flutter
ENV PATH="/flutter/bin:/flutter/bin/cache/dart-sdk/bin:${PATH}"
RUN git config --global --add safe.directory /flutter \
    && flutter config --no-analytics --enable-web \
    && flutter precache --web
WORKDIR /src
COPY . .
RUN flutter pub get
# The website talks to the server it was loaded from.
RUN cd apps/kabarangay && flutter build web --release --dart-define=API_URL=same-origin \
      -o /out/web
RUN dart compile exe backend/bin/server.dart -o /out/server

# ---- 2. Small runtime image ---------------------------------------------------
FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --uid 10001 app
WORKDIR /app
COPY --from=build /out/server /app/server
COPY --from=build /out/web /app/web
COPY backend/migrations /app/migrations
RUN mkdir -p /app/uploads && chown -R app /app
USER app
ENV PORT=8080 WEB_DIR=/app/web UPLOADS_DIR=/app/uploads RUN_MIGRATIONS=true SMS_MODE=simulated
EXPOSE 8080
CMD ["/app/server"]
