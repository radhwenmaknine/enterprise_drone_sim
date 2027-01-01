"""Database backup utility with timestamped rotation for PostgreSQL or SQLite."""
import datetime
import os
import shutil
import subprocess
import sys


def backup_database(db_url: str, backup_dir: str = "./backups", keep: int = 7) -> str:
    os.makedirs(backup_dir, exist_ok=True)
    ts = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%d_%H%M%S")
    if db_url.startswith("sqlite:///"):
        src = db_url.replace("sqlite:///", "", 1)
        dst = os.path.join(backup_dir, f"eds_backup_{ts}.sqlite3")
        shutil.copy2(src, dst)
    else:
        dst = os.path.join(backup_dir, f"eds_backup_{ts}.sql")
        subprocess.run(["pg_dump", db_url, "-f", dst], check=True)

    files = sorted(f for f in os.listdir(backup_dir) if f.startswith("eds_backup_"))
    for old in files[:-keep]:
        os.remove(os.path.join(backup_dir, old))
    return dst


if __name__ == "__main__":
    url = os.getenv("EDS_DATABASE_URL", "sqlite:///./eds_local.sqlite3")
    out = backup_database(url)
    print(f"Backup written: {out}")
