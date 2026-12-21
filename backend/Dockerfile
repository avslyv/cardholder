FROM golang:1.26-alpine AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -trimpath -o /cardholder ./cmd/server

FROM alpine:3.23
WORKDIR /app
COPY --from=build /cardholder /app/cardholder
USER 65532:65532
EXPOSE 8080
ENTRYPOINT ["/app/cardholder"]
