"""Central configuration, read from environment / .env (project root)."""
import os
from pathlib import Path

from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parents[2]
load_dotenv(ROOT / ".env")


def _path(name: str, default: str) -> Path:
    p = Path(os.getenv(name, default))
    return p if p.is_absolute() else ROOT / p


ES_URL = os.getenv("ES_URL", "http://localhost:9200")
ALERTS_INDEX = "nids-alerts"
BUCKETS_INDEX = "nids-flow-buckets"

# Firebase (authentication + user profiles in Firestore)
FIREBASE_CREDENTIALS = _path("FIREBASE_CREDENTIALS", "secrets/firebase-service-account.json")
FIREBASE_PROJECT_ID = os.getenv("FIREBASE_PROJECT_ID", "")
USERS_COLLECTION = "users"

# Secret admin console (user management UI). CHANGE THESE in .env - the defaults are for local dev only.
ADMIN_USERNAME = os.getenv("ADMIN_USERNAME", "admin")
ADMIN_PASSWORD = os.getenv("ADMIN_PASSWORD", "admin")
ADMIN_TOKEN_SECRET = os.getenv("ADMIN_TOKEN_SECRET", "")  # optional; random per start if empty
ADMIN_TOKEN_TTL_SECONDS = int(os.getenv("ADMIN_TOKEN_TTL_SECONDS", str(8 * 3600)))
ALLOWED_ROLES = {r.strip() for r in os.getenv("ALLOWED_ROLES", "analyst,admin").split(",") if r.strip()}

TRAIN_CSV = _path("TRAIN_CSV", "data/unsw_train.csv")
TEST_CSV = _path("TEST_CSV", "data/unsw_test.csv")
REPLAY_CSV = _path("REPLAY_CSV", "data/unsw_test.csv")
MODEL_PATH = _path("MODEL_PATH", "models/nids_model.joblib")
METRICS_PATH = _path("METRICS_PATH", "models/metrics.json")
GEOIP_DB = _path("GEOIP_DB", "data/GeoLite2-City.mmdb")

CORS_ORIGINS = [o.strip() for o in os.getenv("CORS_ORIGINS", "*").split(",") if o.strip()]
BUCKET_SECONDS = 5
