FROM node:22-alpine AS html-minifier

WORKDIR /app

RUN npm install --global html-minifier-terser@7.2.0
COPY view/index.html .
RUN html-minifier-terser index.html \
	--collapse-whitespace \
	--minify-css \
	--minify-js \
	--remove-comments \
	--remove-redundant-attributes \
	--remove-script-type-attributes \
	--use-short-doctype \
	--output index.min.html

# --------------------------------

FROM golang:1.27 AS base

WORKDIR /app

COPY pkg/kbbi/ ./pkg/kbbi/
COPY go.mod go.sum ./
RUN go mod download && go mod verify

FROM base AS deps-list
COPY . .
RUN CGO_ENABLED=0 go list -deps -f '{{if not (and .Module .Module.Main)}}{{.ImportPath}}{{end}}' ./cmd/kbbi > /deps.txt

# Compiling the dependencies in their own layer lets the build cache keep them
# until the imports change, so a release only compiles this module's packages.
FROM base AS deps
COPY --from=deps-list /deps.txt /deps.txt
RUN CGO_ENABLED=0 go build $(cat /deps.txt)

FROM deps AS builder
COPY . .
ARG VERSION
RUN CGO_ENABLED=0 go build -ldflags "-s -w -X github.com/raf555/kbbi-api/internal/version.Version=${VERSION}" -o main ./cmd/kbbi

# --------------------------------

FROM gcr.io/distroless/static-debian12

WORKDIR /app
COPY --from=builder /app/main .
COPY --from=html-minifier /app/index.min.html ./view/index.html
ENTRYPOINT ["./main"]
CMD []
