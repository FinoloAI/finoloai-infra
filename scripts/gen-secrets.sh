#!/usr/bin/env sh
# Print fresh secrets in .env format:   ./scripts/gen-secrets.sh >> .env
# Needs Python 3 with the `cryptography` package, or Docker (falls back to a container).
set -eu

gen() {
python3 - <<'EOF'
import secrets, base64, os
print(f"POSTGRES_PASSWORD={secrets.token_urlsafe(32)}")
print(f"JWT_SECRET={secrets.token_urlsafe(48)}")
# Fernet key = urlsafe base64 of 32 random bytes
print(f"ENCRYPTION_KEY={base64.urlsafe_b64encode(os.urandom(32)).decode()}")
EOF
}

if command -v python3 >/dev/null 2>&1; then
  gen
else
  docker run --rm -i python:3.12-alpine python3 - <<'EOF'
import secrets, base64, os
print(f"POSTGRES_PASSWORD={secrets.token_urlsafe(32)}")
print(f"JWT_SECRET={secrets.token_urlsafe(48)}")
print(f"ENCRYPTION_KEY={base64.urlsafe_b64encode(os.urandom(32)).decode()}")
EOF
fi
