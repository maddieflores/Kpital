import hashlib
import hmac
import os
import re
import secrets
from contextlib import contextmanager
from threading import BoundedSemaphore

import psycopg2
from psycopg2.extras import RealDictCursor
from fastapi import APIRouter, Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field

from ..services.notification_service import NotificationService

router = APIRouter(prefix="/api/auth", tags=["Autenticación"])
bearer = HTTPBearer(auto_error=False)
USER_COLUMNS = "id, username, full_name, email, phone_number, role, plan, currency, country_code"
PASSWORD_WORKERS = BoundedSemaphore(2)
DUMMY_SALT = bytes(16)


class Registration(BaseModel):
    full_name: str = Field(min_length=1, max_length=150)
    email: str = Field(min_length=3, max_length=255)
    phone_number: str = Field(default="", max_length=30)
    password: str = Field(min_length=12, max_length=128)
    currency: str = Field(default="BOB", pattern=r"^(BOB|USD|EUR|PEN|ARS)$")


class Login(BaseModel):
    identifier: str = Field(min_length=1, max_length=255)
    password: str = Field(min_length=1, max_length=128)


class PasswordChange(BaseModel):
    current_password: str = Field(min_length=1, max_length=128)
    new_password: str = Field(min_length=12, max_length=128)


class ForgotPasswordRequest(BaseModel):
    identifier: str = Field(min_length=1, max_length=255)
    channel: str = Field(default="email", pattern=r"^(email|whatsapp)$")


class VerifyResetCodeRequest(BaseModel):
    identifier: str = Field(min_length=1, max_length=255)
    code: str = Field(min_length=6, max_length=6, pattern=r"^\d{6}$")


class ResetPasswordRequest(BaseModel):
    identifier: str = Field(min_length=1, max_length=255)
    code: str = Field(min_length=6, max_length=6, pattern=r"^\d{6}$")
    new_password: str = Field(min_length=12, max_length=128)


class ProfileUpdate(BaseModel):
    full_name: str | None = Field(default=None, min_length=1, max_length=150)
    username: str | None = Field(default=None, min_length=1, max_length=50)
    email: str | None = Field(default=None, min_length=3, max_length=255)
    phone_number: str | None = Field(default=None, max_length=30)
    currency: str | None = Field(default=None, pattern=r"^(BOB|USD|EUR|PEN|ARS)$")
    avatar_url: str | None = Field(default=None)


@contextmanager
def database_cursor():
    database_url = os.getenv("DATABASE_URL")
    if not database_url:
        raise HTTPException(503, "La autenticación está temporalmente fuera de servicio.")
    try:
        connection = psycopg2.connect(database_url, connect_timeout=15)
    except psycopg2.OperationalError:
        raise HTTPException(503, "La autenticación está temporalmente fuera de servicio.") from None
    try:
        with connection, connection.cursor(cursor_factory=RealDictCursor) as cursor:
            yield cursor
    finally:
        connection.close()


def hash_password(password: str, salt: bytes) -> str:
    if not PASSWORD_WORKERS.acquire(blocking=False):
        raise HTTPException(429, "Hay varias solicitudes de acceso. Intenta de nuevo.")
    try:
        digest = hashlib.scrypt(
            password.encode(), salt=salt, n=2**17, r=8, p=1, maxmem=192 * 1024**2,
        )
    finally:
        PASSWORD_WORKERS.release()
    return f"scrypt${salt.hex()}${digest.hex()}"


def new_password_hash(password: str) -> str:
    return hash_password(password, secrets.token_bytes(16))


def verify_password(password: str, stored: str | None) -> bool:
    if not stored:
        hash_password(password, DUMMY_SALT)
        return False
    algorithm, salt, _ = stored.split("$", 2)
    return algorithm == "scrypt" and hmac.compare_digest(hash_password(password, bytes.fromhex(salt)), stored)


def token_hash(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


def reset_code_hash(user_id: str, code: str) -> str:
    return hashlib.sha256(f"{user_id}:{code.strip()}".encode("utf-8")).hexdigest()


_COUNTRY_DIAL_CODES = ("591", "593", "595", "598", "54", "51", "56", "57", "52", "34", "1")


def _normalize_phone_digits(value: str) -> str:
    digits = re.sub(r"[^0-9]", "", value or "")
    for code in _COUNTRY_DIAL_CODES:
        if digits.startswith(code) and len(digits) - len(code) >= 7:
            return digits[len(code):]
    return digits


def _identifier_phone_candidates(identifier: str) -> tuple[str, ...]:
    if "@" in identifier:
        return ()
    digits = re.sub(r"[^0-9]", "", identifier)
    if len(digits) < 6:
        return ()
    local = _normalize_phone_digits(digits)
    candidates = {digits, local}
    if len(local) == 8 and local[0] in ("6", "7"):
        candidates.add(f"591{local}")
    return tuple(sorted(candidates))


def _has_avatar_column(cursor) -> bool:
    try:
        cursor.execute(
            "SELECT 1 FROM information_schema.columns WHERE table_schema = 'public' AND table_name = 'users' AND column_name = 'avatar_url'"
        )
        return bool(cursor.fetchone())
    except Exception:
        return False


def open_session(cursor, user):
    cursor.execute("DELETE FROM public.auth_sessions WHERE user_id = %s AND expires_at <= now()", (user["id"],))
    token = secrets.token_urlsafe(32)
    cursor.execute(
        "INSERT INTO public.auth_sessions VALUES (%s, %s, now() + interval '12 hours')",
        (token_hash(token), user["id"]),
    )
    user_dict = {key: user[key] for key in USER_COLUMNS.split(", ") if key in user}
    if "avatar_url" in user and user["avatar_url"]:
        user_dict["avatar_url"] = user["avatar_url"]
    return {"token": token, "user": user_dict}


def require_token(credentials: HTTPAuthorizationCredentials | None = Depends(bearer)) -> str:
    if not credentials or len(credentials.credentials) != 43:
        raise HTTPException(401, "Inicia sesión nuevamente.")
    return token_hash(credentials.credentials)


@router.post("/register", status_code=201)
def register(request: Registration):
    email = request.email.strip().lower()
    full_name = request.full_name.strip()
    if not full_name or not re.fullmatch(r"[^\s@]+@[^\s@]+\.[^\s@]+", email):
        raise HTTPException(422, "Ingresa un nombre y un correo válidos.")
    username_prefix = re.sub(r"[^a-z0-9]", "", email.split("@", 1)[0])[:30] or "usuario"
    username = f"{username_prefix}-{secrets.token_hex(6)}"
    try:
        with database_cursor() as cursor:
            cursor.execute(
                f"""INSERT INTO public.users (username, full_name, email, phone_number, password_hash, currency)
                    VALUES (%s, %s, %s, %s, %s, %s) RETURNING {USER_COLUMNS}""",
                (username, full_name, email, request.phone_number.strip(), new_password_hash(request.password), request.currency),
            )
            return open_session(cursor, cursor.fetchone())
    except psycopg2.errors.UniqueViolation:
        raise HTTPException(409, "No se pudo registrar esa cuenta.") from None


@router.post("/login")
def login(request: Login):
    with database_cursor() as cursor:
        cols = USER_COLUMNS + (", avatar_url" if _has_avatar_column(cursor) else "")
        cursor.execute(
            f"SELECT {cols}, password_hash FROM public.users WHERE LOWER(email) = %s OR LOWER(username) = %s",
            (request.identifier.strip().lower(),) * 2,
        )
        user = cursor.fetchone()
        if not verify_password(request.password, user["password_hash"] if user else None):
            raise HTTPException(401, "El usuario o la contraseña son incorrectos.")
        return open_session(cursor, user)


@router.post("/forgot-password")
def forgot_password(request: ForgotPasswordRequest):
    channel = request.channel
    if os.getenv("RENDER"):
        if channel == "email" and not NotificationService.has_email_provider():
            raise HTTPException(
                503,
                "El envío de correos aún no está configurado en el servidor (configura BREVO_API_KEY + BREVO_FROM_EMAIL o RESEND_API_KEY en Render).",
            )
        if channel == "whatsapp" and not NotificationService.has_whatsapp_provider():
            raise HTTPException(
                503,
                "El envío por WhatsApp aún no está configurado en el servidor (configura WHATSAPP_CLOUD_API_TOKEN y WHATSAPP_PHONE_NUMBER_ID en Render).",
            )

    identifier = request.identifier.strip().lower()
    phone_candidates = _identifier_phone_candidates(identifier)
    generic_response = {
        "status": "ok",
        "channel": channel,
        "message": (
            "Si existe una cuenta asociada con celular registrado, enviamos un código de 6 dígitos por WhatsApp."
            if channel == "whatsapp"
            else "Si existe una cuenta asociada, enviamos un código de 6 dígitos a su correo registrado."
        ),
    }

    with database_cursor() as cursor:
        cursor.execute("DELETE FROM public.password_reset_tokens WHERE expires_at <= now()")
        if phone_candidates:
            cursor.execute(
                """SELECT id, username, full_name, email, phone_number
                   FROM public.users
                   WHERE LOWER(email) = %s
                      OR LOWER(username) = %s
                      OR regexp_replace(COALESCE(phone_number, ''), '[^0-9]', '', 'g') = ANY(%s)""",
                (identifier, identifier, list(phone_candidates)),
            )
        else:
            cursor.execute(
                "SELECT id, username, full_name, email, phone_number FROM public.users WHERE LOWER(email) = %s OR LOWER(username) = %s",
                (identifier, identifier),
            )
        user = cursor.fetchone()
        if not user:
            return generic_response
        if channel == "email" and not user.get("email"):
            return generic_response
        if channel == "whatsapp" and not (user.get("phone_number") or "").strip():
            return generic_response

        cursor.execute(
            """SELECT 1 FROM public.password_reset_tokens
               WHERE user_id = %s AND requested_at > now() - interval '45 seconds'""",
            (user["id"],),
        )
        if cursor.fetchone():
            return generic_response

        code = f"{secrets.randbelow(1_000_000):06d}"
        hashed = reset_code_hash(str(user["id"]), code)
        cursor.execute(
            """INSERT INTO public.password_reset_tokens (user_id, code_hash, attempts, requested_at, expires_at)
               VALUES (%s, %s, 0, now(), now() + interval '10 minutes')
               ON CONFLICT (user_id) DO UPDATE
               SET code_hash = EXCLUDED.code_hash,
                   attempts = 0,
                   requested_at = now(),
                   expires_at = now() + interval '10 minutes'""",
            (user["id"], hashed),
        )

        if channel == "whatsapp":
            delivery = NotificationService.send_whatsapp_code(
                phone_number=user["phone_number"],
                code=code,
                user_name=user.get("full_name") or user["username"],
            )
            if delivery.get("status") == "error":
                raise HTTPException(
                    502,
                    "No se pudo enviar el mensaje de WhatsApp. Verifica las credenciales de Meta en el servidor.",
                )
        else:
            delivery = NotificationService.send_email_code(
                to_email=user["email"],
                code=code,
                user_name=user.get("full_name") or user["username"],
                username=user["username"],
            )
            if delivery.get("status") == "error":
                raise HTTPException(
                    502,
                    "No se pudo enviar el correo de recuperación. Verifica las credenciales de correo en el servidor.",
                )

    return generic_response


@router.post("/verify-reset-code")
def verify_reset_code(request: VerifyResetCodeRequest):
    identifier = request.identifier.strip().lower()
    phone_candidates = _identifier_phone_candidates(identifier)
    with database_cursor() as cursor:
        if phone_candidates:
            cursor.execute(
                """SELECT u.id, t.code_hash, t.attempts, (t.expires_at > now()) AS is_valid
                   FROM public.users u
                   LEFT JOIN public.password_reset_tokens t ON t.user_id = u.id
                   WHERE LOWER(u.email) = %s
                      OR LOWER(u.username) = %s
                      OR regexp_replace(COALESCE(u.phone_number, ''), '[^0-9]', '', 'g') = ANY(%s)
                   FOR UPDATE OF u""",
                (identifier, identifier, list(phone_candidates)),
            )
        else:
            cursor.execute(
                """SELECT u.id, t.code_hash, t.attempts, (t.expires_at > now()) AS is_valid
                   FROM public.users u
                   LEFT JOIN public.password_reset_tokens t ON t.user_id = u.id
                   WHERE LOWER(u.email) = %s OR LOWER(u.username) = %s
                   FOR UPDATE OF u""",
                (identifier, identifier),
            )
        user = cursor.fetchone()
        if not user or not user["code_hash"] or not user["is_valid"]:
            if user and user["code_hash"] and not user["is_valid"]:
                cursor.execute("DELETE FROM public.password_reset_tokens WHERE user_id = %s", (user["id"],))
                cursor.connection.commit()
            raise HTTPException(400, "El código es inválido o ha expirado. Solicita uno nuevo.")

        if user["attempts"] >= 5:
            cursor.execute("DELETE FROM public.password_reset_tokens WHERE user_id = %s", (user["id"],))
            cursor.connection.commit()
            raise HTTPException(400, "Demasiados intentos fallidos. Solicita un nuevo código.")

        expected = reset_code_hash(str(user["id"]), request.code)
        if not hmac.compare_digest(expected, user["code_hash"].strip()):
            next_attempts = user["attempts"] + 1
            if next_attempts >= 5:
                cursor.execute("DELETE FROM public.password_reset_tokens WHERE user_id = %s", (user["id"],))
            else:
                cursor.execute(
                    "UPDATE public.password_reset_tokens SET attempts = %s WHERE user_id = %s",
                    (next_attempts, user["id"]),
                )
            cursor.connection.commit()
            raise HTTPException(400, "El código de verificación es incorrecto.")

        return {"status": "ok", "message": "Código verificado correctamente."}


@router.post("/reset-password")
def reset_password(request: ResetPasswordRequest):
    identifier = request.identifier.strip().lower()
    phone_candidates = _identifier_phone_candidates(identifier)
    with database_cursor() as cursor:
        avatar_col = ", u.avatar_url" if _has_avatar_column(cursor) else ""
        u_cols = ", ".join(f"u.{c}" for c in USER_COLUMNS.split(", "))
        if phone_candidates:
            cursor.execute(
                f"""SELECT {u_cols}{avatar_col},
                           t.code_hash, t.attempts, (t.expires_at > now()) AS is_valid
                    FROM public.users u
                    LEFT JOIN public.password_reset_tokens t ON t.user_id = u.id
                    WHERE LOWER(u.email) = %s
                       OR LOWER(u.username) = %s
                       OR regexp_replace(COALESCE(u.phone_number, ''), '[^0-9]', '', 'g') = ANY(%s)
                    FOR UPDATE OF u""",
                (identifier, identifier, list(phone_candidates)),
            )
        else:
            cursor.execute(
                f"""SELECT {u_cols}{avatar_col},
                           t.code_hash, t.attempts, (t.expires_at > now()) AS is_valid
                    FROM public.users u
                    LEFT JOIN public.password_reset_tokens t ON t.user_id = u.id
                    WHERE LOWER(u.email) = %s OR LOWER(u.username) = %s
                    FOR UPDATE OF u""",
                (identifier, identifier),
            )
        user = cursor.fetchone()
        if not user or not user["code_hash"] or not user["is_valid"]:
            if user and user["code_hash"] and not user["is_valid"]:
                cursor.execute("DELETE FROM public.password_reset_tokens WHERE user_id = %s", (user["id"],))
                cursor.connection.commit()
            hash_password(request.new_password, DUMMY_SALT)
            raise HTTPException(400, "El código es inválido o ha expirado. Solicita uno nuevo.")

        if user["attempts"] >= 5:
            cursor.execute("DELETE FROM public.password_reset_tokens WHERE user_id = %s", (user["id"],))
            cursor.connection.commit()
            raise HTTPException(400, "Demasiados intentos fallidos. Solicita un nuevo código.")

        expected = reset_code_hash(str(user["id"]), request.code)
        if not hmac.compare_digest(expected, user["code_hash"].strip()):
            next_attempts = user["attempts"] + 1
            if next_attempts >= 5:
                cursor.execute("DELETE FROM public.password_reset_tokens WHERE user_id = %s", (user["id"],))
            else:
                cursor.execute(
                    "UPDATE public.password_reset_tokens SET attempts = %s WHERE user_id = %s",
                    (next_attempts, user["id"]),
                )
            cursor.connection.commit()
            raise HTTPException(400, "El código de verificación es incorrecto.")

        new_hash = new_password_hash(request.new_password)
        cursor.execute(
            "UPDATE public.users SET password_hash = %s, updated_at = now() WHERE id = %s",
            (new_hash, user["id"]),
        )
        cursor.execute("DELETE FROM public.password_reset_tokens WHERE user_id = %s", (user["id"],))
        cursor.execute("DELETE FROM public.auth_sessions WHERE user_id = %s", (user["id"],))
        return open_session(cursor, user)


@router.post("/logout", status_code=204)
def logout(session: str = Depends(require_token)):
    with database_cursor() as cursor:
        cursor.execute("DELETE FROM public.auth_sessions WHERE token_hash = %s", (session,))


@router.post("/password", status_code=204)
def change_password(request: PasswordChange, session: str = Depends(require_token)):
    with database_cursor() as cursor:
        cursor.execute(
            """SELECT u.id, u.password_hash FROM public.auth_sessions s
               JOIN public.users u ON u.id = s.user_id
               WHERE s.token_hash = %s AND s.expires_at > now() FOR UPDATE OF u""",
            (session,),
        )
        user = cursor.fetchone()
        if not user or not verify_password(request.current_password, user["password_hash"]):
            raise HTTPException(401, "Sesión vencida o contraseña actual incorrecta.")
        cursor.execute(
            "UPDATE public.users SET password_hash = %s, updated_at = now() WHERE id = %s",
            (new_password_hash(request.new_password), user["id"]),
        )
        cursor.execute("DELETE FROM public.auth_sessions WHERE user_id = %s AND token_hash <> %s", (user["id"], session))


@router.post("/profile")
def update_profile(request: ProfileUpdate, session: str = Depends(require_token)):
    with database_cursor() as cursor:
        cursor.execute(
            """SELECT u.id FROM public.auth_sessions s
               JOIN public.users u ON u.id = s.user_id
               WHERE s.token_hash = %s AND s.expires_at > now() FOR UPDATE OF u""",
            (session,),
        )
        user = cursor.fetchone()
        if not user:
            raise HTTPException(401, "Sesión vencida. Inicia sesión nuevamente.")

        updates = []
        values = []
        if request.full_name is not None and request.full_name.strip():
            updates.append("full_name = %s")
            values.append(request.full_name.strip())
        if request.username is not None:
            clean_username = re.sub(r"[^a-zA-Z0-9_\-]", "", request.username.strip())
            if clean_username:
                updates.append("username = %s")
                values.append(clean_username)
        if request.email is not None and re.fullmatch(r"[^\s@]+@[^\s@]+\.[^\s@]+", request.email.strip().lower()):
            updates.append("email = %s")
            values.append(request.email.strip().lower())
        if request.phone_number is not None:
            updates.append("phone_number = %s")
            values.append(request.phone_number.strip())
        if request.currency is not None:
            updates.append("currency = %s")
            values.append(request.currency)

        # Check if avatar_url column exists before adding it
        if request.avatar_url is not None:
            try:
                cursor.execute(
                    "SELECT 1 FROM information_schema.columns WHERE table_name='users' AND column_name='avatar_url'"
                )
                if cursor.fetchone():
                    updates.append("avatar_url = %s")
                    values.append(request.avatar_url)
            except Exception:
                pass

        if updates:
            updates.append("updated_at = now()")
            values.append(user["id"])
            try:
                set_clause = ", ".join(updates)
                cursor.execute(f"UPDATE public.users SET {set_clause} WHERE id = %s", tuple(values))
            except psycopg2.errors.UniqueViolation:
                raise HTTPException(409, "Ese nombre de usuario o correo ya está en uso.")

        # Return updated user
        has_avatar = False
        try:
            cursor.execute(
                "SELECT 1 FROM information_schema.columns WHERE table_name='users' AND column_name='avatar_url'"
            )
            has_avatar = bool(cursor.fetchone())
        except Exception:
            pass

        cols = USER_COLUMNS + (", avatar_url" if has_avatar else "")
        cursor.execute(f"SELECT {cols} FROM public.users WHERE id = %s", (user["id"],))
        updated_user = cursor.fetchone()
        return {"status": "ok", "user": dict(updated_user)}

