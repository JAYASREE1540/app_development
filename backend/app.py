"""MARG Flask API Server — backs the Flutter app and stores data in Firebase Firestore."""

from __future__ import annotations

import math
import os
import re
import secrets
import time
from collections import defaultdict, deque
from datetime import datetime, timedelta, timezone
from functools import wraps
from pathlib import Path
from typing import Any

import bcrypt
import jwt
from flask import Flask, g, jsonify, request
from flask_cors import CORS

from storage import DEFAULT_PROJECT_ID, _normalize_phone, create_storage, utc_now_iso

app = Flask(__name__)
app.config["MAX_CONTENT_LENGTH"] = 1 * 1024 * 1024  # 1 MB max payload

_CORS_RAW = os.environ.get("MARG_CORS_ORIGINS", "").strip()
_ALLOWED_ORIGINS: Any = (
    [o.strip() for o in _CORS_RAW.split(",") if o.strip()]
    if _CORS_RAW
    else [re.compile(r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$")]
)
CORS(app, resources={r"/api/*": {"origins": _ALLOWED_ORIGINS}})


def _load_jwt_secret() -> str:
    env_secret = os.environ.get("MARG_JWT_SECRET")
    if env_secret and len(env_secret) >= 32:
        return env_secret
    secret_file = Path(__file__).resolve().parent / ".jwt_secret"
    if secret_file.is_file():
        val = secret_file.read_text(encoding="utf-8").strip()
        if len(val) >= 32:
            return val
    generated = secrets.token_urlsafe(48)
    secret_file.write_text(generated, encoding="utf-8")
    return generated


JWT_SECRET = _load_jwt_secret()
JWT_ALG = "HS256"
VALID_HAZARDS = {
    "pothole",
    "construction",
    "traffic",
    "accident",
    "fallen_tree",
    "breakdown",
}
VALID_SEVERITIES = {"Minor", "Moderate", "Severe"}
VALID_SETTINGS_KEYS = {
    "alert_overspeed",
    "alert_hazards",
    "auto_sos",
    "share_location",
}
VALID_BLOOD_GROUPS = {"A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-", "Not sure"}
VALID_VEHICLE_TYPES = {"Car", "Two-wheeler", "Truck", "Bus", "Pedestrian"}
VALID_PREFERENCES = {"Fastest", "Balanced", "Safest"}

_AUTH_WINDOW_SEC = 60
_AUTH_MAX_ATTEMPTS = int(os.environ.get("MARG_AUTH_RATE_LIMIT", "120"))
_auth_hits: dict[str, deque[float]] = defaultdict(deque)

store = create_storage()


@app.after_request
def _add_security_headers(response):
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["X-Frame-Options"] = "DENY"
    response.headers["Referrer-Policy"] = "no-referrer"
    response.headers["Permissions-Policy"] = "geolocation=(), microphone=(), camera=()"
    response.headers["Content-Security-Policy"] = "default-src 'none'; frame-ancestors 'none'"
    if request.path.startswith("/api/"):
        response.headers["Cache-Control"] = "no-store"
    return response


@app.errorhandler(404)
def _not_found(_err):
    return jsonify({"error": "Endpoint not found"}), 404


@app.errorhandler(405)
def _method_not_allowed(_err):
    return jsonify({"error": "Method not allowed"}), 405


@app.errorhandler(413)
def _payload_too_large(_err):
    return jsonify({"error": "Request payload too large"}), 413


@app.errorhandler(Exception)
def _internal_error(_err):
    return jsonify({"error": "Internal server error"}), 500


def _check_auth_rate_limit() -> bool:
    if os.environ.get("MARG_DISABLE_RATE_LIMIT") == "1":
        return True
    ip = request.remote_addr or "unknown"
    now = time.monotonic()
    bucket = _auth_hits[ip]
    while bucket and (now - bucket[0]) > _AUTH_WINDOW_SEC:
        bucket.popleft()
    if len(bucket) >= _AUTH_MAX_ATTEMPTS:
        return False
    bucket.append(now)
    return True


def _validate_coords(lat_raw: Any, lng_raw: Any) -> tuple[float, float]:
    lat = float(lat_raw)
    lng = float(lng_raw)
    if not (math.isfinite(lat) and math.isfinite(lng)):
        raise ValueError("Non-finite coordinates")
    if not (-90.0 <= lat <= 90.0 and -180.0 <= lng <= 180.0):
        raise ValueError("Coordinates out of range")
    return lat, lng


def _parse_iso(ts: str | None) -> datetime:
    if not ts:
        return datetime.now(timezone.utc)
    try:
        dt = datetime.fromisoformat(ts.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt
    except Exception:
        return datetime.now(timezone.utc)


def _haversine_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    r = 6371.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lng2 - lng1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))


def _make_token(user: dict[str, Any]) -> str:
    payload = {
        "sub": str(user["id"]),
        "is_admin": bool(user.get("is_admin")),
        "exp": datetime.now(timezone.utc) + timedelta(days=30),
    }
    return jwt.encode(payload, JWT_SECRET, algorithm=JWT_ALG)


def _user_stats(user_id: int) -> dict[str, Any]:
    journeys = store.list_journeys(user_id=user_id)
    week_ago = datetime.now(timezone.utc) - timedelta(days=7)
    dist = 0.0
    count = 0
    overspeeds = 0
    for j in journeys:
        if j.get("status") != "completed":
            continue
        if _parse_iso(j.get("started_at")) >= week_ago:
            dist += float(j.get("distance_km") or 0)
            count += 1
            overspeeds += int(j.get("overspeed_events") or 0)
    return {
        "distance_km": round(dist, 1),
        "journeys": count,
        "overspeeds": overspeeds,
    }


def _public_user(user: dict[str, Any], include_stats: bool = True) -> dict[str, Any]:
    out = {
        "id": user["id"],
        "name": user.get("name", ""),
        "email": user.get("email", ""),
        "phone": user.get("phone", ""),
        "blood_group": user.get("blood_group") or "Not sure",
        "vehicle_type": user.get("vehicle_type") or "Car",
        "vehicle_number": user.get("vehicle_number") or "—",
        "driving_preference": user.get("driving_preference") or "Balanced",
        "is_admin": bool(user.get("is_admin")),
        "is_blocked": bool(user.get("is_blocked")),
        "blocked_reason": user.get("blocked_reason"),
        "settings": user.get("settings")
        or {
            "alert_overspeed": True,
            "alert_hazards": True,
            "auto_sos": False,
            "share_location": True,
        },
    }
    if include_stats:
        out["stats"] = _user_stats(user["id"])
    return out


def _auth_required(admin_only: bool = False):
    def decorator(fn):
        @wraps(fn)
        def wrapper(*args, **kwargs):
            header = request.headers.get("Authorization", "")
            if not header.startswith("Bearer "):
                return jsonify({"error": "Authentication required"}), 401
            token = header.split(" ", 1)[1].strip()
            try:
                claims = jwt.decode(token, JWT_SECRET, algorithms=[JWT_ALG])
                uid = int(claims["sub"])
            except Exception:
                return jsonify({"error": "Session expired. Please sign in again."}), 401

            user = store.get_user_by_id(uid)
            if not user:
                return jsonify({"error": "Account not found"}), 401
            if user.get("is_blocked"):
                return (
                    jsonify(
                        {
                            "error": user.get("blocked_reason")
                            or "Your account has been suspended.",
                            "blocked": True,
                        }
                    ),
                    403,
                )
            if admin_only and not user.get("is_admin"):
                return jsonify({"error": "Administrator access required"}), 403

            g.user = user
            return fn(*args, **kwargs)

        return wrapper

    return decorator


# --------------------------------------------------------------------- health
@app.get("/")
@app.get("/api/health")
def health():
    return jsonify(
        {
            "status": "ok",
            "service": "MARG API",
            "storage": store.mode,
            "firebase_project": DEFAULT_PROJECT_ID,
        }
    )


# ----------------------------------------------------------------------- auth
@app.post("/api/signup")
def signup():
    if not _check_auth_rate_limit():
        return jsonify({"error": "Too many requests. Please try again shortly."}), 429
    data = request.get_json(silent=True) or {}
    if not isinstance(data, dict):
        return jsonify({"error": "Invalid JSON body"}), 400
    name = str(data.get("name") or "").strip()[:80]
    email = str(data.get("email") or "").strip().lower()[:120]
    phone = str(data.get("phone") or "").strip()[:20]
    password = str(data.get("password") or "")

    if len(name) < 2:
        return jsonify({"error": "Enter your full name"}), 400
    if "@" not in email or "." not in email:
        return jsonify({"error": "Enter a valid email address"}), 400
    if len(password) < 6 or len(password) > 128:
        return jsonify({"error": "Password must be between 6 and 128 characters"}), 400
    if store.get_user_by_email(email):
        return jsonify({"error": "An account with that email already exists"}), 409

    blood_group = str(data.get("blood_group") or "Not sure")
    if blood_group not in VALID_BLOOD_GROUPS:
        blood_group = "Not sure"
    vehicle_type = str(data.get("vehicle_type") or "Car")
    if vehicle_type not in VALID_VEHICLE_TYPES:
        vehicle_type = "Car"
    driving_preference = str(data.get("driving_preference") or "Balanced")
    if driving_preference not in VALID_PREFERENCES:
        driving_preference = "Balanced"

    pw_hash = bcrypt.hashpw(password.encode("utf-8"), bcrypt.gensalt()).decode("utf-8")
    is_admin = bool(
        os.environ.get("MARG_ADMIN_EMAIL")
        and email == os.environ["MARG_ADMIN_EMAIL"].strip().lower()
    )

    user = store.create_user(
        {
            "name": name,
            "email": email,
            "phone": phone,
            "password_hash": pw_hash,
            "blood_group": blood_group,
            "vehicle_type": vehicle_type,
            "vehicle_number": str(data.get("vehicle_number") or "—").strip().upper()[:24] or "—",
            "driving_preference": driving_preference,
            "fcm_token": data.get("fcm_token"),
            "is_admin": is_admin,
            "is_blocked": False,
            "blocked_reason": None,
            "settings": {
                "alert_overspeed": True,
                "alert_hazards": True,
                "auto_sos": False,
                "share_location": True,
            },
        }
    )
    return jsonify({"token": _make_token(user), "user": _public_user(user)}), 201


@app.post("/api/login")
def login():
    if not _check_auth_rate_limit():
        return jsonify({"error": "Too many login attempts. Please wait a minute."}), 429
    data = request.get_json(silent=True) or {}
    if not isinstance(data, dict):
        return jsonify({"error": "Invalid JSON body"}), 400
    email = str(data.get("email") or "").strip().lower()
    password = str(data.get("password") or "")
    fcm_token = data.get("fcm_token")

    user = store.get_user_by_email(email)
    if not user:
        return jsonify({"error": "Invalid email or password"}), 401

    stored_hash = user.get("password_hash", "").encode("utf-8")
    if not stored_hash or not bcrypt.checkpw(password.encode("utf-8"), stored_hash):
        return jsonify({"error": "Invalid email or password"}), 401

    if user.get("is_blocked"):
        return (
            jsonify(
                {
                    "error": user.get("blocked_reason")
                    or "Your account has been suspended.",
                    "blocked": True,
                }
            ),
            403,
        )

    if fcm_token:
        user = store.update_user(user["id"], {"fcm_token": fcm_token}) or user

    return jsonify({"token": _make_token(user), "user": _public_user(user)})


# -------------------------------------------------------------------- profile
@app.get("/api/profile")
@_auth_required()
def get_profile():
    return jsonify(_public_user(g.user))


@app.put("/api/profile")
@_auth_required()
def update_profile():
    data = request.get_json(silent=True) or {}
    if not isinstance(data, dict):
        return jsonify({"error": "Invalid JSON body"}), 400
    changes: dict[str, Any] = {}
    if "name" in data and data["name"] is not None:
        clean_name = str(data["name"]).strip()[:80]
        if len(clean_name) < 2:
            return jsonify({"error": "Name must be at least 2 characters"}), 400
        changes["name"] = clean_name
    if "blood_group" in data and data["blood_group"] is not None:
        if str(data["blood_group"]) not in VALID_BLOOD_GROUPS:
            return jsonify({"error": "Invalid blood group"}), 400
        changes["blood_group"] = str(data["blood_group"])
    if "vehicle_type" in data and data["vehicle_type"] is not None:
        if str(data["vehicle_type"]) not in VALID_VEHICLE_TYPES:
            return jsonify({"error": "Invalid vehicle type"}), 400
        changes["vehicle_type"] = str(data["vehicle_type"])
    if "vehicle_number" in data and data["vehicle_number"] is not None:
        changes["vehicle_number"] = str(data["vehicle_number"]).strip().upper()[:24]
    if "driving_preference" in data and data["driving_preference"] is not None:
        if str(data["driving_preference"]) not in VALID_PREFERENCES:
            return jsonify({"error": "Invalid driving preference"}), 400
        changes["driving_preference"] = str(data["driving_preference"])

    if "settings" in data and isinstance(data["settings"], dict):
        merged = dict(
            g.user.get("settings")
            or {
                "alert_overspeed": True,
                "alert_hazards": True,
                "auto_sos": False,
                "share_location": True,
            }
        )
        for k, v in data["settings"].items():
            if k in VALID_SETTINGS_KEYS and isinstance(v, bool):
                merged[k] = v
        changes["settings"] = merged

    updated = store.update_user(g.user["id"], changes) if changes else g.user
    return jsonify({"user": _public_user(updated or g.user)})


@app.post("/api/fcm-token")
@_auth_required()
def upload_fcm_token():
    data = request.get_json(silent=True) or {}
    token = data.get("fcm_token")
    if token:
        store.update_user(g.user["id"], {"fcm_token": token})
    return jsonify({"ok": True})


# ------------------------------------------------------------------ guardians
def _guardian_has_app(phone: str, users: list[dict[str, Any]]) -> bool:
    norm = _normalize_phone(phone)
    if not norm:
        return False
    return any(
        u.get("phone_norm") == norm and bool(u.get("fcm_token"))
        for u in users
    )


@app.get("/api/guardians")
@_auth_required()
def get_guardians():
    users = store.list_users()
    items = store.list_guardians(g.user["id"])
    return jsonify(
        [
            {
                "id": item["id"],
                "name": item["name"],
                "phone": item["phone"],
                "relation": item.get("relation", "Contact"),
                "has_app": _guardian_has_app(item["phone"], users),
            }
            for item in items
        ]
    )


@app.post("/api/guardians")
@_auth_required()
def add_guardian():
    data = request.get_json(silent=True) or {}
    name = (data.get("name") or "").strip()
    phone = (data.get("phone") or "").strip()
    relation = (data.get("relation") or "Contact").strip() or "Contact"
    if not name or not phone:
        return jsonify({"error": "Name and mobile number are required"}), 400

    record = store.add_guardian(
        g.user["id"], {"name": name, "phone": phone, "relation": relation}
    )
    users = store.list_users()
    return (
        jsonify(
            {
                "guardian": {
                    "id": record["id"],
                    "name": record["name"],
                    "phone": record["phone"],
                    "relation": record["relation"],
                    "has_app": _guardian_has_app(record["phone"], users),
                }
            }
        ),
        201,
    )


@app.delete("/api/guardians/<int:gid>")
@_auth_required()
def delete_guardian(gid: int):
    if not store.delete_guardian(g.user["id"], gid):
        return jsonify({"error": "Guardian not found"}), 404
    return jsonify({"ok": True})


# -------------------------------------------------------------------- hazards
@app.post("/api/hazards")
@_auth_required()
def report_hazard():
    data = request.get_json(silent=True) or {}
    if not isinstance(data, dict):
        return jsonify({"error": "Invalid JSON body"}), 400
    htype = str(data.get("type") or "").strip()
    if htype not in VALID_HAZARDS:
        return jsonify({"error": "Invalid hazard type"}), 400
    severity = str(data.get("severity") or "Moderate")
    if severity not in VALID_SEVERITIES:
        return jsonify({"error": "Invalid severity"}), 400
    try:
        lat, lng = _validate_coords(data["latitude"], data["longitude"])
    except Exception:
        return jsonify({"error": "Valid latitude and longitude are required"}), 400

    # Merge duplicate reports of the same type within 100 m.
    for existing in store.list_hazards(status="active"):
        if existing.get("type") == htype:
            d = _haversine_km(lat, lng, float(existing["latitude"]), float(existing["longitude"]))
            if d <= 0.1:
                updated = store.update_hazard(
                    existing["id"],
                    {"confirmations": int(existing.get("confirmations") or 1) + 1},
                )
                return jsonify(
                    {
                        "message": "Existing report confirmed",
                        "hazard": updated or existing,
                    }
                )

    record = store.create_hazard(
        {
            "type": htype,
            "latitude": lat,
            "longitude": lng,
            "severity": severity,
            "note": str(data["note"])[:300] if data.get("note") else None,
            "place_name": str(data["place_name"])[:160] if data.get("place_name") else None,
            "reported_by": g.user.get("name", "Driver"),
            "user_id": g.user["id"],
            "confirmations": 1,
            "status": "active",
        }
    )
    return jsonify({"message": "Hazard reported", "hazard": record}), 201


@app.get("/api/hazards/nearby")
@_auth_required()
def nearby_hazards():
    try:
        lat, lng = _validate_coords(request.args["lat"], request.args["lng"])
        radius_km = float(request.args.get("radius_km", 10))
        if not (0.0 < radius_km <= 200.0):
            raise ValueError("radius_km out of range")
    except Exception:
        return jsonify({"error": "Valid lat, lng, and radius_km (0-200) are required"}), 400
    now = datetime.now(timezone.utc)

    results = []
    for h in store.list_hazards(status="active"):
        dist = _haversine_km(lat, lng, float(h["latitude"]), float(h["longitude"]))
        if dist <= radius_km:
            age_min = max(0, int((now - _parse_iso(h.get("created_at"))).total_seconds() // 60))
            results.append(
                {
                    **h,
                    "distance_km": round(dist, 1),
                    "age_minutes": age_min,
                }
            )
    results.sort(key=lambda x: x["distance_km"])
    return jsonify(results)


@app.post("/api/hazards/<int:hid>/confirm")
@_auth_required()
def confirm_hazard(hid: int):
    h = store.get_hazard(hid)
    if not h:
        return jsonify({"error": "Hazard not found"}), 404
    updated = store.update_hazard(hid, {"confirmations": int(h.get("confirmations") or 1) + 1})
    return jsonify({"hazard": updated})


# ------------------------------------------------------------------- journeys
@app.post("/api/journeys/start")
@_auth_required()
def start_journey():
    data = request.get_json(silent=True) or {}
    journey = store.create_journey(
        {
            "user_id": g.user["id"],
            "origin_lat": data.get("origin_lat"),
            "origin_lng": data.get("origin_lng"),
            "destination_lat": data.get("destination_lat"),
            "destination_lng": data.get("destination_lng"),
            "destination_name": data.get("destination_name") or "Destination",
            "distance_km": float(data.get("distance_km") or 0),
            "duration_min": int(data.get("duration_min") or 0),
            "top_speed_kph": 0.0,
            "overspeed_events": 0,
            "status": "active",
        }
    )
    return jsonify({"journey": journey}), 201


@app.post("/api/journeys/<int:jid>/end")
@_auth_required()
def end_journey(jid: int):
    data = request.get_json(silent=True) or {}
    changes: dict[str, Any] = {
        "status": "completed",
        "ended_at": utc_now_iso(),
        "top_speed_kph": float(data.get("top_speed_kph") or 0),
        "overspeed_events": int(data.get("overspeed_events") or 0),
    }
    if data.get("distance_km") is not None:
        changes["distance_km"] = float(data["distance_km"])

    updated = store.update_journey(jid, g.user["id"], changes)
    if not updated:
        return jsonify({"error": "Journey not found"}), 404
    return jsonify({"journey": updated})


@app.get("/api/journeys")
@_auth_required()
def journey_history():
    try:
        limit = max(1, min(100, int(request.args.get("limit", 20))))
    except Exception:
        return jsonify({"error": "limit must be an integer between 1 and 100"}), 400
    items = store.list_journeys(user_id=g.user["id"])[:limit]
    return jsonify(items)


# ------------------------------------------------------------------------ sos
def _serialize_sos(a: dict[str, Any]) -> dict[str, Any]:
    stale = max(0, int((datetime.now(timezone.utc) - _parse_iso(a.get("updated_at"))).total_seconds()))
    return {**a, "seconds_since_update": stale}


@app.post("/api/sos")
@_auth_required()
def trigger_sos():
    data = request.get_json(silent=True) or {}
    if not isinstance(data, dict):
        return jsonify({"error": "Invalid JSON body"}), 400
    try:
        lat, lng = _validate_coords(data["latitude"], data["longitude"])
    except Exception:
        return jsonify({"error": "Valid latitude and longitude are required"}), 400

    guardians = store.list_guardians(g.user["id"])
    users = store.list_users()
    guardian_norms = {_normalize_phone(item.get("phone")) for item in guardians}
    tokens = [
        u["fcm_token"]
        for u in users
        if u.get("phone_norm") in guardian_norms and u.get("fcm_token")
    ]

    alert = store.create_sos(
        {
            "user_id": g.user["id"],
            "user_name": g.user.get("name", "MARG User"),
            "user_phone": g.user.get("phone"),
            "blood_group": g.user.get("blood_group"),
            "vehicle_number": g.user.get("vehicle_number"),
            "latitude": lat,
            "longitude": lng,
            "place_name": data.get("place_name"),
            "trigger": data.get("trigger") or "manual",
            "status": "active",
            "guardians_notified": len(tokens),
        }
    )

    if tokens:
        store.send_push(
            tokens,
            title=f"SOS: {alert['user_name']} needs help",
            body=alert.get("place_name") or "Tap to view their live location",
            data={"type": "sos", "alert_id": str(alert["id"])},
        )

    return (
        jsonify(
            {
                "alert": _serialize_sos(alert),
                "guardians_notified": len(tokens),
            }
        ),
        201,
    )


@app.post("/api/sos/<int:aid>/resolve")
@_auth_required()
def resolve_sos(aid: int):
    alert = store.get_sos(aid)
    if not alert:
        return jsonify({"error": "Alert not found"}), 404
    if alert.get("user_id") != g.user["id"] and not g.user.get("is_admin"):
        return jsonify({"error": "Not permitted"}), 403
    updated = store.update_sos(aid, {"status": "resolved", "resolved_at": utc_now_iso()})
    return jsonify({"alert": _serialize_sos(updated or alert)})


def _can_view_sos(alert: dict[str, Any], user: dict[str, Any]) -> bool:
    if user.get("is_admin") or alert.get("user_id") == user["id"]:
        return True
    my_phone = _normalize_phone(user.get("phone"))
    if not my_phone:
        return False
    guardians = store.list_guardians(alert["user_id"])
    return any(_normalize_phone(item.get("phone")) == my_phone for item in guardians)


@app.get("/api/sos/<int:aid>")
@_auth_required()
def get_sos(aid: int):
    alert = store.get_sos(aid)
    if not alert:
        return jsonify({"error": "Alert not found"}), 404
    if not _can_view_sos(alert, g.user):
        return jsonify({"error": "Not permitted"}), 403
    return jsonify(_serialize_sos(alert))


@app.post("/api/sos/<int:aid>/location")
@_auth_required()
def update_sos_location(aid: int):
    alert = store.get_sos(aid)
    if not alert or alert.get("user_id") != g.user["id"]:
        return jsonify({"error": "Alert not found"}), 404
    data = request.get_json(silent=True) or {}
    try:
        lat, lng = _validate_coords(
            data.get("latitude", alert["latitude"]),
            data.get("longitude", alert["longitude"]),
        )
    except Exception:
        return jsonify({"error": "Valid latitude and longitude are required"}), 400
    changes: dict[str, Any] = {
        "latitude": lat,
        "longitude": lng,
    }
    if data.get("place_name"):
        changes["place_name"] = data["place_name"]
    updated = store.update_sos(aid, changes)
    return jsonify({"alert": _serialize_sos(updated or alert)})


@app.get("/api/sos/incoming")
@_auth_required()
def incoming_alerts():
    my_phone = _normalize_phone(g.user.get("phone"))
    if not my_phone:
        return jsonify([])

    guarded_user_ids = {
        item["user_id"]
        for item in store.list_all_guardians()
        if _normalize_phone(item.get("phone")) == my_phone
    }
    active = store.list_sos(status="active")
    return jsonify(
        [_serialize_sos(a) for a in active if a.get("user_id") in guarded_user_ids]
    )


# ---------------------------------------------------------------------- admin
@app.get("/api/admin/stats")
@_auth_required(admin_only=True)
def admin_stats():
    now = datetime.now(timezone.utc)
    week_ago = now - timedelta(days=7)
    day_ago = now - timedelta(days=1)

    users = store.list_users()
    alerts = store.list_sos()
    hazards = store.list_hazards()
    journeys = store.list_journeys()

    return jsonify(
        {
            "users": {
                "total": len(users),
                "new_this_week": sum(
                    1 for u in users if _parse_iso(u.get("created_at")) >= week_ago
                ),
                "blocked": sum(1 for u in users if u.get("is_blocked")),
            },
            "sos": {
                "active": sum(1 for a in alerts if a.get("status") == "active"),
                "today": sum(
                    1 for a in alerts if _parse_iso(a.get("created_at")) >= day_ago
                ),
                "total": len(alerts),
            },
            "hazards": {
                "active": sum(1 for h in hazards if h.get("status") == "active"),
                "today": sum(
                    1 for h in hazards if _parse_iso(h.get("created_at")) >= day_ago
                ),
                "total": len(hazards),
            },
            "journeys": {
                "in_progress": sum(1 for j in journeys if j.get("status") == "active"),
                "this_week": sum(
                    1 for j in journeys if _parse_iso(j.get("started_at")) >= week_ago
                ),
                "total": len(journeys),
            },
        }
    )


@app.get("/api/admin/users")
@_auth_required(admin_only=True)
def admin_users():
    q = (request.args.get("q") or "").strip().lower()
    status = request.args.get("status", "all")

    users = store.list_users()
    guardians = store.list_all_guardians()
    hazards = store.list_hazards()
    journeys = store.list_journeys()
    alerts = store.list_sos()

    out = []
    for u in users:
        blocked = bool(u.get("is_blocked"))
        if status == "active" and blocked:
            continue
        if status == "blocked" and not blocked:
            continue
        if q and not any(
            q in str(u.get(field) or "").lower() for field in ("name", "email", "phone")
        ):
            continue
        uid = u["id"]
        pub = _public_user(u, include_stats=False)
        pub.update(
            {
                "guardian_count": sum(1 for x in guardians if x.get("user_id") == uid),
                "hazard_count": sum(1 for x in hazards if x.get("user_id") == uid),
                "journey_count": sum(1 for x in journeys if x.get("user_id") == uid),
                "sos_count": sum(1 for x in alerts if x.get("user_id") == uid),
            }
        )
        out.append(pub)
    return jsonify(out)


@app.get("/api/admin/users/<int:uid>")
@_auth_required(admin_only=True)
def admin_user_detail(uid: int):
    u = store.get_user_by_id(uid)
    if not u:
        return jsonify({"error": "User not found"}), 404
    return jsonify(_public_user(u))


@app.post("/api/admin/users/<int:uid>/block")
@_auth_required(admin_only=True)
def admin_block_user(uid: int):
    data = request.get_json(silent=True) or {}
    reason = data.get("reason") or "Account suspended by an administrator."
    updated = store.update_user(uid, {"is_blocked": True, "blocked_reason": reason})
    if not updated:
        return jsonify({"error": "User not found"}), 404
    return jsonify({"ok": True})


@app.post("/api/admin/users/<int:uid>/unblock")
@_auth_required(admin_only=True)
def admin_unblock_user(uid: int):
    updated = store.update_user(uid, {"is_blocked": False, "blocked_reason": None})
    if not updated:
        return jsonify({"error": "User not found"}), 404
    return jsonify({"ok": True})


@app.get("/api/admin/sos")
@_auth_required(admin_only=True)
def admin_sos():
    status = request.args.get("status", "all")
    return jsonify([_serialize_sos(a) for a in store.list_sos(status=status)])


@app.post("/api/admin/sos/<int:aid>/resolve")
@_auth_required(admin_only=True)
def admin_resolve_sos(aid: int):
    updated = store.update_sos(aid, {"status": "resolved", "resolved_at": utc_now_iso()})
    if not updated:
        return jsonify({"error": "Alert not found"}), 404
    return jsonify({"alert": _serialize_sos(updated)})


@app.get("/api/admin/hazards")
@_auth_required(admin_only=True)
def admin_hazards():
    status = request.args.get("status", "active")
    return jsonify(store.list_hazards(status=status))


@app.delete("/api/admin/hazards/<int:hid>")
@_auth_required(admin_only=True)
def admin_delete_hazard(hid: int):
    if not store.delete_hazard(hid):
        return jsonify({"error": "Hazard not found"}), 404
    return jsonify({"ok": True})


@app.post("/api/admin/broadcast")
@_auth_required(admin_only=True)
def admin_broadcast():
    data = request.get_json(silent=True) or {}
    title = (data.get("title") or "").strip()
    body = (data.get("body") or "").strip()
    if not title or not body:
        return jsonify({"error": "Title and message are required"}), 400

    tokens = [
        u["fcm_token"]
        for u in store.list_users()
        if not u.get("is_blocked") and u.get("fcm_token")
    ]
    delivered = store.send_push(tokens, title=title, body=body, data={"type": "broadcast"})
    return jsonify({"delivered": delivered, "recipients": len(tokens)})


if __name__ == "__main__":
    port = int(os.environ.get("PORT", 5000))
    app.run(host="0.0.0.0", port=port, debug=False)
