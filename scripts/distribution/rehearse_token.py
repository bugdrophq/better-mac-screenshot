"""Exercise the local altool parser with disposable inputs. No API requests."""

import os
import subprocess
import tempfile
from pathlib import Path
from unittest.mock import patch

from store_dispatch import Connect


def rehearse():
    with tempfile.TemporaryDirectory() as tmp:
        key = Path(tmp) / "AuthKey.p8"
        subprocess.run(["openssl", "genpkey", "-algorithm", "EC", "-pkeyopt",
                        "ec_paramgen_curve:P-256", "-out", key], check=True, capture_output=True)
        with patch.dict(os.environ, STORE_KEY_ID="ABCDEFGHIJ", STORE_ISSUER_ID="01234567-89ab-cdef-0123-456789abcdef"):
            # Construction invokes altool and validates the token shape. Never call the HTTP client.
            Connect(key)
    print("Local altool token generation and parsing passed.")


if __name__ == "__main__":
    rehearse()
