"""Mask Snowflake credentials in a log file before it is committed.

Usage (from the repo root, with .env loaded):
    python scripts/mask_logs.py <raw_log> <masked_log>
"""

import os
import re
import sys
from pathlib import Path

# Env vars whose values must never appear in a committed log
SECRETS = {
    "SNOWFLAKE_ACCOUNT": "<ACCOUNT>",
    "SNOWFLAKE_USER": "<USER>",
    "SNOWFLAKE_PASSWORD": "<PASSWORD>",
}


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    src, dst = Path(sys.argv[1]), Path(sys.argv[2])
    text = src.read_text()

    for var, placeholder in SECRETS.items():
        value = os.environ.get(var)
        if not value:
            sys.exit(f"{var} is not set; load .env first")
        # Case-insensitive: Snowflake often echoes identifiers in upper case
        text = re.sub(re.escape(value), placeholder, text, flags=re.IGNORECASE)

    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_text(text)
    print(f"masked {src} -> {dst}")


if __name__ == "__main__":
    main()
