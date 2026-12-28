# Assemblium v0.6.0 — 596.6 KB static x86-64 NASM Assembly web browser in a FROM scratch image
# Build: docker build -t assemblium .
# Run:   docker run --rm -v /etc/ssl/certs/ca-certificates.crt:/etc/ssl/certs/ca-certificates.crt:ro assemblium --headless --markdown https://example.com
FROM scratch
COPY assemblium /assemblium
ENTRYPOINT ["/assemblium"]
