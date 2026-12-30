FROM dart:3.13 AS build
WORKDIR /app
COPY . .
RUN dart pub get && dart compile exe bin/server.dart -o /server && mkdir /data

FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /server /server
COPY --from=build --chown=65532:65532 /data /data
COPY LICENSE /LICENSE
LABEL org.opencontainers.image.licenses="LicenseRef-MITNC-1.0"
USER 65532:65532
ENV PORT=8080 DATA_DIR=/data
EXPOSE 8080
VOLUME /data
ENTRYPOINT ["/server"]
