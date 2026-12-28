# Assemblium v0.8.0 — Under-1-MB static x86-64 NASM Assembly web browser in a FROM scratch image
# Build: docker build -t assemblium .
# Run:   docker run --rm -v /etc/ssl/certs/ca-certificates.crt:/etc/ssl/certs/ca-certificates.crt:ro assemblium --headless --markdown https://example.com
FROM scratch
COPY assemblium /assemblium
ENTRYPOINT ["/assemblium"]
