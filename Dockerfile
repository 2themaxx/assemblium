# Assemblium - Sub-100 KB static x86-64 Assembly web browser in a FROM scratch image
# Build: docker build -t assemblium .
# Run:   docker run --rm assemblium --headless --markdown https://example.com
FROM scratch
COPY assemblium /assemblium
ENTRYPOINT ["/assemblium"]
