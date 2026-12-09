"""Storage backends for MARG: Firebase Firestore (primary) and SQLite fallback."""

from __future__ import annotations

import json
import os
import sqlite3
import threading
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

BASE_DIR = Path(__file__).resolve().parent
DEFAULT_PROJECT_ID = "marg-1f663"


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _normalize_phone(phone: str | None) -> str:
    if not phone:
        return ""
    digits = "".join(ch for ch in phone if ch.isdigit())
    return digits[-10:] if len(digits) >= 10 else digits


class FirestoreStorage:
    """Stores all MARG entities in Cloud Firestore and sends FCM notifications."""

    mode = "firestore"

    def __init__(self, cred_path: str | None = None, cred_json: str | None = None):
        import firebase_admin
        from firebase_admin import credentials, firestore, messaging

        self._firestore = firestore
        self._messaging = messaging

        if not firebase_admin._apps:
            if cred_json:
                cred = credentials.Certificate(json.loads(cred_json))
            elif cred_path:
                cred = credentials.Certificate(cred_path)
            else:
                cred = credentials.ApplicationDefault()

            firebase_admin.initialize_app(cred, {"projectId": DEFAULT_PROJECT_ID})

        self.db = firestore.client()

    def _next_id(self, collection: str) -> int:
        counter_ref = self.db.collection("_counters").document(collection)
        transaction = self.db.transaction()

        @self._firestore.transactional
        def _increment(txn):
            snap = counter_ref.get(transaction=txn)
            current = int(snap.get("seq")) if snap.exists else 0
            nxt = current + 1
            txn.set(counter_ref, {"seq": nxt})
            return nxt

        return _increment(transaction)

    def _all_docs(self, collection: str) -> list[dict[str, Any]]:
        docs = []
        for snap in self.db.collection(collection).stream():
            data = snap.to_dict() or {}
            docs.append(data)
        return docs

    # ------------------------------------------------------------------ users
    def get_user_by_email(self, email: str) -> dict[str, Any] | None:
        snaps = (
            self.db.collection("users")
            .where("email", "==", email.lower())
            .limit(1)
            .stream()
        )
        for s in snaps:
            return s.to_dict()
        return None

    def get_user_by_id(self, user_id: int) -> dict[str, Any] | None:
        snap = self.db.collection("users").document(str(user_id)).get()
        return snap.to_dict() if snap.exists else None

    def list_users(self) -> list[dict[str, Any]]:
        return self._all_docs("users")

    def create_user(self, data: dict[str, Any]) -> dict[str, Any]:
        uid = self._next_id("users")
        record = {
            **data,
            "id": uid,
            "email": data["email"].lower(),
            "phone_norm": _normalize_phone(data.get("phone")),
            "created_at": utc_now_iso(),
        }
        self.db.collection("users").document(str(uid)).set(record)
        return record

    def update_user(self, user_id: int, changes: dict[str, Any]) -> dict[str, Any] | None:
        ref = self.db.collection("users").document(str(user_id))
        snap = ref.get()
        if not snap.exists:
            return None
        if "phone" in changes:
            changes["phone_norm"] = _normalize_phone(changes.get("phone"))
        ref.update(changes)
        return ref.get().to_dict()

    # -------------------------------------------------------------- guardians
    def list_guardians(self, user_id: int) -> list[dict[str, Any]]:
        snaps = self.db.collection("guardians").where("user_id", "==", user_id).stream()
        return [s.to_dict() for s in snaps]

    def list_all_guardians(self) -> list[dict[str, Any]]:
        return self._all_docs("guardians")

    def add_guardian(self, user_id: int, data: dict[str, Any]) -> dict[str, Any]:
        gid = self._next_id("guardians")
        record = {
            **data,
            "id": gid,
            "user_id": user_id,
            "phone_norm": _normalize_phone(data.get("phone")),
            "created_at": utc_now_iso(),
        }
        self.db.collection("guardians").document(str(gid)).set(record)
        return record

    def delete_guardian(self, user_id: int, guardian_id: int) -> bool:
        ref = self.db.collection("guardians").document(str(guardian_id))
        snap = ref.get()
        if not snap.exists:
            return False
        if (snap.to_dict() or {}).get("user_id") != user_id:
            return False
        ref.delete()
        return True

    # ---------------------------------------------------------------- hazards
    def list_hazards(self, status: str | None = None) -> list[dict[str, Any]]:
        col = self.db.collection("hazards")
        if status and status != "all":
            snaps = col.where("status", "==", status).stream()
        else:
            snaps = col.stream()
        return [s.to_dict() for s in snaps]

    def get_hazard(self, hazard_id: int) -> dict[str, Any] | None:
        snap = self.db.collection("hazards").document(str(hazard_id)).get()
        return snap.to_dict() if snap.exists else None

    def create_hazard(self, data: dict[str, Any]) -> dict[str, Any]:
        hid = self._next_id("hazards")
        record = {**data, "id": hid, "created_at": utc_now_iso()}
        self.db.collection("hazards").document(str(hid)).set(record)
        return record

    def update_hazard(self, hazard_id: int, changes: dict[str, Any]) -> dict[str, Any] | None:
        ref = self.db.collection("hazards").document(str(hazard_id))
        if not ref.get().exists:
            return None
        ref.update(changes)
        return ref.get().to_dict()

    def delete_hazard(self, hazard_id: int) -> bool:
        ref = self.db.collection("hazards").document(str(hazard_id))
        if not ref.get().exists:
            return False
        ref.delete()
        return True

    # --------------------------------------------------------------- journeys
    def list_journeys(self, user_id: int | None = None) -> list[dict[str, Any]]:
        col = self.db.collection("journeys")
        if user_id is not None:
            snaps = col.where("user_id", "==", user_id).stream()
        else:
            snaps = col.stream()
        items = [s.to_dict() for s in snaps]
        items.sort(key=lambda x: x.get("started_at", ""), reverse=True)
        return items

    def create_journey(self, data: dict[str, Any]) -> dict[str, Any]:
        jid = self._next_id("journeys")
        record = {**data, "id": jid, "started_at": utc_now_iso()}
        self.db.collection("journeys").document(str(jid)).set(record)
        return record

    def update_journey(
        self, journey_id: int, user_id: int, changes: dict[str, Any]
    ) -> dict[str, Any] | None:
        ref = self.db.collection("journeys").document(str(journey_id))
        snap = ref.get()
        if not snap.exists or (snap.to_dict() or {}).get("user_id") != user_id:
            return None
        ref.update(changes)
        return ref.get().to_dict()

    # -------------------------------------------------------------------- sos
    def list_sos(self, status: str | None = None) -> list[dict[str, Any]]:
        col = self.db.collection("sos_alerts")
        if status and status != "all":
            snaps = col.where("status", "==", status).stream()
        else:
            snaps = col.stream()
        items = [s.to_dict() for s in snaps]
        items.sort(key=lambda x: x.get("created_at", ""), reverse=True)
        return items

    def get_sos(self, alert_id: int) -> dict[str, Any] | None:
        snap = self.db.collection("sos_alerts").document(str(alert_id)).get()
        return snap.to_dict() if snap.exists else None

    def create_sos(self, data: dict[str, Any]) -> dict[str, Any]:
        aid = self._next_id("sos_alerts")
        now = utc_now_iso()
        record = {**data, "id": aid, "created_at": now, "updated_at": now}
        self.db.collection("sos_alerts").document(str(aid)).set(record)
        return record

    def update_sos(self, alert_id: int, changes: dict[str, Any]) -> dict[str, Any] | None:
        ref = self.db.collection("sos_alerts").document(str(alert_id))
        if not ref.get().exists:
            return None
        changes["updated_at"] = utc_now_iso()
        ref.update(changes)
        return ref.get().to_dict()

    def send_push(
        self, tokens: list[str], title: str, body: str, data: dict[str, str]
    ) -> int:
        if not tokens:
            return 0
        delivered = 0
        for token in tokens:
            try:
                msg = self._messaging.Message(
                    notification=self._messaging.Notification(title=title, body=body),
                    data=data,
                    token=token,
                )
                self._messaging.send(msg)
                delivered += 1
            except Exception:
                pass
        return delivered


class SqliteStorage:
    """Zero-config local SQLite fallback mirroring the Firestore schema."""

    mode = "sqlite"

    def __init__(self, db_path: Path | None = None):
        self.db_path = db_path or (BASE_DIR / "marg_local.db")
        self._lock = threading.Lock()
        self._conn = sqlite3.connect(str(self.db_path), check_same_thread=False)
        self._init_tables()

    def _init_tables(self) -> None:
        with self._lock, self._conn:
            self._conn.execute(
                """
                CREATE TABLE IF NOT EXISTS entities (
                    collection TEXT NOT NULL,
                    id INTEGER NOT NULL,
                    payload TEXT NOT NULL,
                    PRIMARY KEY (collection, id)
                )
                """
            )
            self._conn.execute(
                """
                CREATE TABLE IF NOT EXISTS counters (
                    collection TEXT PRIMARY KEY,
                    seq INTEGER NOT NULL
                )
                """
            )

    def _next_id(self, collection: str) -> int:
        with self._lock, self._conn:
            row = self._conn.execute(
                "SELECT seq FROM counters WHERE collection = ?", (collection,)
            ).fetchone()
            nxt = (row[0] if row else 0) + 1
            self._conn.execute(
                "INSERT INTO counters (collection, seq) VALUES (?, ?) "
                "ON CONFLICT(collection) DO UPDATE SET seq = excluded.seq",
                (collection, nxt),
            )
            return nxt

    def _insert(self, collection: str, item_id: int, data: dict[str, Any]) -> None:
        with self._lock, self._conn:
            self._conn.execute(
                "INSERT INTO entities (collection, id, payload) VALUES (?, ?, ?)",
                (collection, item_id, json.dumps(data)),
            )

    def _update(self, collection: str, item_id: int, changes: dict[str, Any]) -> dict[str, Any] | None:
        with self._lock, self._conn:
            row = self._conn.execute(
                "SELECT payload FROM entities WHERE collection = ? AND id = ?",
                (collection, item_id),
            ).fetchone()
            if not row:
                return None
            record = json.loads(row[0])
            record.update(changes)
            self._conn.execute(
                "UPDATE entities SET payload = ? WHERE collection = ? AND id = ?",
                (json.dumps(record), collection, item_id),
            )
            return record

    def _get(self, collection: str, item_id: int) -> dict[str, Any] | None:
        with self._lock:
            row = self._conn.execute(
                "SELECT payload FROM entities WHERE collection = ? AND id = ?",
                (collection, item_id),
            ).fetchone()
            return json.loads(row[0]) if row else None

    def _list(self, collection: str) -> list[dict[str, Any]]:
        with self._lock:
            rows = self._conn.execute(
                "SELECT payload FROM entities WHERE collection = ? ORDER BY id DESC",
                (collection,),
            ).fetchall()
            return [json.loads(r[0]) for r in rows]

    def _delete(self, collection: str, item_id: int) -> bool:
        with self._lock, self._conn:
            cur = self._conn.execute(
                "DELETE FROM entities WHERE collection = ? AND id = ?",
                (collection, item_id),
            )
            return cur.rowcount > 0

    # ------------------------------------------------------------------ users
    def get_user_by_email(self, email: str) -> dict[str, Any] | None:
        target = email.lower()
        for u in self._list("users"):
            if u.get("email") == target:
                return u
        return None

    def get_user_by_id(self, user_id: int) -> dict[str, Any] | None:
        return self._get("users", user_id)

    def list_users(self) -> list[dict[str, Any]]:
        return self._list("users")

    def create_user(self, data: dict[str, Any]) -> dict[str, Any]:
        uid = self._next_id("users")
        record = {
            **data,
            "id": uid,
            "email": data["email"].lower(),
            "phone_norm": _normalize_phone(data.get("phone")),
            "created_at": utc_now_iso(),
        }
        self._insert("users", uid, record)
        return record

    def update_user(self, user_id: int, changes: dict[str, Any]) -> dict[str, Any] | None:
        if "phone" in changes:
            changes["phone_norm"] = _normalize_phone(changes.get("phone"))
        return self._update("users", user_id, changes)

    # -------------------------------------------------------------- guardians
    def list_guardians(self, user_id: int) -> list[dict[str, Any]]:
        return [g for g in self._list("guardians") if g.get("user_id") == user_id]

    def list_all_guardians(self) -> list[dict[str, Any]]:
        return self._list("guardians")

    def add_guardian(self, user_id: int, data: dict[str, Any]) -> dict[str, Any]:
        gid = self._next_id("guardians")
        record = {
            **data,
            "id": gid,
            "user_id": user_id,
            "phone_norm": _normalize_phone(data.get("phone")),
            "created_at": utc_now_iso(),
        }
        self._insert("guardians", gid, record)
        return record

    def delete_guardian(self, user_id: int, guardian_id: int) -> bool:
        g = self._get("guardians", guardian_id)
        if not g or g.get("user_id") != user_id:
            return False
        return self._delete("guardians", guardian_id)

    # ---------------------------------------------------------------- hazards
    def list_hazards(self, status: str | None = None) -> list[dict[str, Any]]:
        items = self._list("hazards")
        if status and status != "all":
            return [h for h in items if h.get("status") == status]
        return items

    def get_hazard(self, hazard_id: int) -> dict[str, Any] | None:
        return self._get("hazards", hazard_id)

    def create_hazard(self, data: dict[str, Any]) -> dict[str, Any]:
        hid = self._next_id("hazards")
        record = {**data, "id": hid, "created_at": utc_now_iso()}
        self._insert("hazards", hid, record)
        return record

    def update_hazard(self, hazard_id: int, changes: dict[str, Any]) -> dict[str, Any] | None:
        return self._update("hazards", hazard_id, changes)

    def delete_hazard(self, hazard_id: int) -> bool:
        return self._delete("hazards", hazard_id)

    # --------------------------------------------------------------- journeys
    def list_journeys(self, user_id: int | None = None) -> list[dict[str, Any]]:
        items = self._list("journeys")
        if user_id is not None:
            items = [j for j in items if j.get("user_id") == user_id]
        items.sort(key=lambda x: x.get("started_at", ""), reverse=True)
        return items

    def create_journey(self, data: dict[str, Any]) -> dict[str, Any]:
        jid = self._next_id("journeys")
        record = {**data, "id": jid, "started_at": utc_now_iso()}
        self._insert("journeys", jid, record)
        return record

    def update_journey(
        self, journey_id: int, user_id: int, changes: dict[str, Any]
    ) -> dict[str, Any] | None:
        j = self._get("journeys", journey_id)
        if not j or j.get("user_id") != user_id:
            return None
        return self._update("journeys", journey_id, changes)

    # -------------------------------------------------------------------- sos
    def list_sos(self, status: str | None = None) -> list[dict[str, Any]]:
        items = self._list("sos_alerts")
        if status and status != "all":
            items = [a for a in items if a.get("status") == status]
        items.sort(key=lambda x: x.get("created_at", ""), reverse=True)
        return items

    def get_sos(self, alert_id: int) -> dict[str, Any] | None:
        return self._get("sos_alerts", alert_id)

    def create_sos(self, data: dict[str, Any]) -> dict[str, Any]:
        aid = self._next_id("sos_alerts")
        now = utc_now_iso()
        record = {**data, "id": aid, "created_at": now, "updated_at": now}
        self._insert("sos_alerts", aid, record)
        return record

    def update_sos(self, alert_id: int, changes: dict[str, Any]) -> dict[str, Any] | None:
        changes["updated_at"] = utc_now_iso()
        return self._update("sos_alerts", alert_id, changes)

    def send_push(
        self, tokens: list[str], title: str, body: str, data: dict[str, str]
    ) -> int:
        return 0


def create_storage():
    cred_json = os.environ.get("FIREBASE_CREDENTIALS_JSON")
    env_path = os.environ.get("GOOGLE_APPLICATION_CREDENTIALS")
    local_key = BASE_DIR / "serviceAccountKey.json"

    if cred_json:
        return FirestoreStorage(cred_json=cred_json)
    if env_path and Path(env_path).is_file():
        return FirestoreStorage(cred_path=env_path)
    if local_key.is_file():
        return FirestoreStorage(cred_path=str(local_key))

    print(
        "[MARG] Firebase service account key not found at "
        f"{local_key}. Using local SQLite fallback (marg_local.db) until "
        "serviceAccountKey.json is added."
    )
    return SqliteStorage()
