FROM golang:1.25.0-alpine AS build

RUN apk update && apk add --no-cache git build-base libjpeg-turbo-dev libwebp-dev patch

WORKDIR /build

# Copiar apenas arquivos de dependências primeiro para cachear o download
COPY go.mod go.sum ./

# whatsmeow agora vem do proxy oficial (go.mau.fi/whatsmeow, sem replace local) —
# não há mais submódulo whatsmeow-lib para copiar.
RUN go mod download

# Copiar o restante do código
COPY . .

# Upstream whatsmeow fixes newer than the pinned version (see patches/)
RUN WM_DIR=$(go list -m -f '{{.Dir}}' go.mau.fi/whatsmeow) \
 && mkdir -p third_party \
 && cp -r "$WM_DIR" third_party/whatsmeow \
 && chmod -R u+w third_party/whatsmeow \
 && for p in patches/whatsmeow-*.patch; do patch -d third_party/whatsmeow -p1 --forward < "$p" || exit 1; done \
 && go mod edit -replace go.mau.fi/whatsmeow=./third_party/whatsmeow

ARG VERSION=dev
RUN CGO_ENABLED=1 go build -ldflags "-X main.version=${VERSION}" -o server ./cmd/evolution-go

FROM alpine:3.19.1 AS final

# poppler-utils provides pdftoppm, used to rasterize PDF page 1 for /send/media document thumbnails
RUN apk update && apk add --no-cache tzdata ffmpeg libjpeg-turbo libwebp poppler-utils

WORKDIR /app

COPY --from=build /build/server .
COPY --from=build /build/manager/dist ./manager/dist
COPY --from=build /build/VERSION ./VERSION

ENV TZ=America/Sao_Paulo

ENTRYPOINT ["/app/server"]
