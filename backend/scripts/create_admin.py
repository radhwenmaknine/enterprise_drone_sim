"""CLI utility to securely provision an administrator or instructor account."""
import argparse
import os
import sys

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

from app.auth import hash_password  # noqa: E402
from app.database import Base, SessionLocal, engine  # noqa: E402
from app.models import User  # noqa: E402


def provision_user(email: str, full_name: str, password: str, role: str) -> None:
    if role not in ("admin", "instructor", "student"):
        raise ValueError(f"Unsupported role: {role}")
    Base.metadata.create_all(bind=engine)
    db = SessionLocal()
    try:
        if db.query(User).filter(User.email == email).first():
            raise RuntimeError(f"User already exists: {email}")
        db.add(User(email=email, full_name=full_name, role=role, password_hash=hash_password(password)))
        db.commit()
    finally:
        db.close()


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--email", required=True)
    p.add_argument("--name", required=True)
    p.add_argument("--password", required=True)
    p.add_argument("--role", default="admin", choices=["admin", "instructor", "student"])
    args = p.parse_args()
    provision_user(args.email, args.name, args.password, args.role)
    print(f"Provisioned {args.role}: {args.email}")
