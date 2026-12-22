# Web app served by nginx.
#
# The build needs lib/firebase_options.dart; see docs/FIREBASE_SETUP.md. To
# just run the app, use the published image: ghcr.io/vaibhavhariramani/fitness_buddy

# The web output is the same on every platform, so build it only once.
FROM --platform=$BUILDPLATFORM ghcr.io/cirruslabs/flutter:3.29.2 AS build
WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get
COPY . .
RUN flutter build web --release --no-web-resources-cdn

FROM nginxinc/nginx-unprivileged:1.29-alpine
COPY docker/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/build/web /usr/share/nginx/html
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s CMD wget -q --spider http://127.0.0.1:8080/ || exit 1
