"""
Servicio de Notificaciones y Mensajería para Kpital
Soporta:
1. Email vía Brevo HTTP API (300/día gratis, funciona en Render Free sobre HTTPS sin dominio propio),
   Resend API (HTTPS) y fallback SMTP (solo local o planes pagos)
2. WhatsApp vía Meta WhatsApp Cloud API
"""

import html
import json
import os
import secrets
import smtplib
import time
import urllib.error
import urllib.parse
import urllib.request
from email.mime.multipart import MIMEMultipart
from email.mime.text import MIMEText
from typing import Any, Dict, Optional

_OTP_CACHE: Dict[str, Dict[str, Any]] = {}


class NotificationService:
    @staticmethod
    def has_email_provider() -> bool:
        brevo_key = os.getenv("BREVO_API_KEY", "").strip()
        brevo_from = os.getenv("BREVO_FROM_EMAIL", "").strip()
        resend_key = os.getenv("RESEND_API_KEY", "").strip()
        smtp_user = os.getenv("SMTP_USER", "").strip()
        smtp_pass = os.getenv("SMTP_PASSWORD", "").strip()
        return bool((brevo_key and brevo_from) or resend_key or (smtp_user and smtp_pass))

    @staticmethod
    def has_whatsapp_provider() -> bool:
        token = os.getenv("WHATSAPP_CLOUD_API_TOKEN", "").strip()
        phone_id = os.getenv("WHATSAPP_PHONE_NUMBER_ID", "").strip()
        return bool(token and phone_id)

    @classmethod
    def generate_code(cls, target: str, user_name: str = "Usuario") -> str:
        """Genera un código criptográficamente seguro de 6 dígitos con expiración de 10 minutos"""
        code = f"{secrets.randbelow(1_000_000):06d}"
        _OTP_CACHE[target.lower()] = {
            "code": code,
            "expires": time.time() + 600,
            "user_name": user_name,
        }
        return code

    @classmethod
    def verify_code(cls, target: str, input_code: str) -> bool:
        """Verifica si el código en memoria es válido y no ha expirado"""
        key = target.lower()
        if key not in _OTP_CACHE:
            return False

        data = _OTP_CACHE[key]
        if time.time() > data["expires"]:
            del _OTP_CACHE[key]
            return False

        if data["code"] == input_code.strip():
            del _OTP_CACHE[key]
            return True

        return False

    @classmethod
    def send_email_code(
        cls,
        to_email: str,
        code: str,
        user_name: str = "Usuario",
        username: Optional[str] = None,
    ) -> Dict[str, Any]:
        """Envía el código de recuperación vía Resend o SMTP de Gmail usando la librería estándar"""
        safe_name = html.escape(user_name or "Usuario")
        safe_code = html.escape(code)
        username_block = ""
        if username:
            safe_username = html.escape(username)
            username_block = f"""
            <div style="background-color: #f8f6fc; border: 1px solid #e9e2f5; border-radius: 10px; padding: 10px 14px; margin: 16px 0; text-align: center;">
                <span style="color: #64748b; font-size: 13px;">Tu usuario asociado: </span>
                <strong style="color: #8261B8; font-size: 14px;">{safe_username}</strong>
            </div>
            """

        subject = f"Tu código de recuperación Kpital: {code}"
        html_content = f"""
        <div style="font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; max-width: 500px; margin: auto; padding: 24px; border: 1px solid #e2e8f0; border-radius: 16px; background-color: #ffffff;">
            <div style="text-align: center; margin-bottom: 20px;">
                <h1 style="color: #8261B8; margin: 0; font-size: 28px; letter-spacing: -1px;">Kpital.</h1>
                <p style="color: #64748b; font-size: 14px; margin-top: 4px;">Tu capital, en calma</p>
            </div>

            <p style="color: #334155; font-size: 16px;">Hola <strong>{safe_name}</strong>,</p>
            <p style="color: #475569; font-size: 14px; line-height: 1.5;">
                Recibimos una solicitud para restablecer tu contraseña en Kpital. Ingresa este código de 6 dígitos en la aplicación:
            </p>

            {username_block}

            <div style="text-align: center; margin: 28px 0;">
                <div style="display: inline-block; padding: 14px 32px; background: #8261B8; color: #ffffff; font-size: 32px; font-weight: bold; letter-spacing: 8px; border-radius: 12px;">
                    {safe_code}
                </div>
                <p style="color: #94a3b8; font-size: 12px; margin-top: 8px;">Válido durante los próximos 10 minutos.</p>
            </div>

            <p style="color: #64748b; font-size: 13px;">Si no solicitaste este cambio, puedes ignorar este correo de forma segura. Tu contraseña actual seguirá intacta.</p>

            <hr style="border: none; border-top: 1px solid #e2e8f0; margin: 24px 0;" />
            <p style="color: #94a3b8; font-size: 11px; text-align: center;">Kpital App · Finanzas Inteligentes y Micro-negocios</p>
        </div>
        """

        brevo_api_key = os.getenv("BREVO_API_KEY", "").strip()
        brevo_from_email = os.getenv("BREVO_FROM_EMAIL", "").strip()
        brevo_from_name = os.getenv("BREVO_FROM_NAME", "Kpital").strip() or "Kpital"

        # 1. Intentar con Brevo HTTP API (funciona en Render Free sobre HTTPS 443, sin dominio propio)
        if brevo_api_key and brevo_from_email:
            try:
                payload = json.dumps({
                    "sender": {"name": brevo_from_name, "email": brevo_from_email},
                    "to": [{"email": to_email, "name": user_name or "Usuario"}],
                    "subject": subject,
                    "htmlContent": html_content,
                }).encode("utf-8")
                req = urllib.request.Request(
                    "https://api.brevo.com/v3/smtp/email",
                    data=payload,
                    headers={
                        "api-key": brevo_api_key,
                        "accept": "application/json",
                        "content-type": "application/json",
                        "User-Agent": "KpitalBackend/1.0",
                    },
                    method="POST",
                )
                with urllib.request.urlopen(req, timeout=10) as res:
                    body = res.read().decode("utf-8", errors="replace")
                    if res.status in (200, 201, 202):
                        return {"status": "success", "provider": "brevo", "data": json.loads(body)}
            except Exception as exc:
                print(f"[Brevo Error] {type(exc).__name__}: {exc}")

        resend_api_key = os.getenv("RESEND_API_KEY", "").strip()
        resend_from = os.getenv("RESEND_FROM_EMAIL", "Kpital <onboarding@resend.dev>").strip()

        # 2. Intentar con Resend API (HTTPS 443)
        if resend_api_key:
            try:
                payload = json.dumps({
                    "from": resend_from,
                    "to": [to_email],
                    "subject": subject,
                    "html": html_content,
                }).encode("utf-8")
                req = urllib.request.Request(
                    "https://api.resend.com/emails",
                    data=payload,
                    headers={
                        "Authorization": f"Bearer {resend_api_key}",
                        "Content-Type": "application/json",
                        "User-Agent": "KpitalBackend/1.0",
                    },
                    method="POST",
                )
                with urllib.request.urlopen(req, timeout=10) as res:
                    body = res.read().decode("utf-8", errors="replace")
                    if res.status in (200, 201):
                        return {"status": "success", "provider": "resend", "data": json.loads(body)}
            except Exception as exc:
                print(f"[Resend Error] {type(exc).__name__}: {exc}")

        # 2. Fallback con SMTP (ej. Gmail con Contraseña de Aplicación)
        smtp_host = os.getenv("SMTP_HOST", "smtp.gmail.com").strip()
        smtp_port = int(os.getenv("SMTP_PORT", "465"))
        smtp_user = os.getenv("SMTP_USER", "").strip()
        smtp_password = os.getenv("SMTP_PASSWORD", "").strip()

        if smtp_user and smtp_password:
            try:
                msg = MIMEMultipart("alternative")
                msg["Subject"] = subject
                msg["From"] = f"Kpital <{smtp_user}>"
                msg["To"] = to_email
                msg.attach(MIMEText(html_content, "html", "utf-8"))

                if smtp_port == 465:
                    with smtplib.SMTP_SSL(smtp_host, smtp_port, timeout=10) as server:
                        server.login(smtp_user, smtp_password)
                        server.send_message(msg)
                else:
                    with smtplib.SMTP(smtp_host, smtp_port, timeout=10) as server:
                        server.starttls()
                        server.login(smtp_user, smtp_password)
                        server.send_message(msg)

                return {"status": "success", "provider": "smtp"}
            except Exception as exc:
                print(f"[SMTP Error] {type(exc).__name__}: {exc}")

        # 3. Modo desarrollo local (solo cuando no corre en Render producción)
        if not os.getenv("RENDER"):
            print(f"\n[KPITAL RECUPERACIÓN LOCAL] Para: {to_email} | Usuario: {username or '-'} | Código: {code}\n")
            return {"status": "simulated", "provider": "console"}

        return {"status": "error", "provider": "none"}

    @classmethod
    def send_whatsapp_code(cls, phone_number: str, code: str, user_name: str = "Usuario") -> Dict[str, Any]:
        """Envía el código vía WhatsApp Cloud API de Meta"""
        clean_phone = phone_number.replace("+", "").replace(" ", "").replace("-", "")
        if len(clean_phone) == 8 and (clean_phone.startswith("7") or clean_phone.startswith("6")):
            clean_phone = f"591{clean_phone}"

        message_text = (
            f"Hola {user_name}\n\n"
            f"Tu código de verificación para Kpital es:\n\n"
            f"*{code}*\n\n"
            f"Válido por 10 minutos. No compartas este código con nadie."
        )

        whatsapp_token = os.getenv("WHATSAPP_CLOUD_API_TOKEN", "").strip()
        whatsapp_phone_id = os.getenv("WHATSAPP_PHONE_NUMBER_ID", "").strip()

        if whatsapp_token and whatsapp_phone_id:
            try:
                url = f"https://graph.facebook.com/v18.0/{whatsapp_phone_id}/messages"
                payload = json.dumps({
                    "messaging_product": "whatsapp",
                    "recipient_type": "individual",
                    "to": clean_phone,
                    "type": "text",
                    "text": {"preview_url": False, "body": message_text},
                }).encode("utf-8")
                req = urllib.request.Request(
                    url,
                    data=payload,
                    headers={
                        "Authorization": f"Bearer {whatsapp_token}",
                        "Content-Type": "application/json",
                    },
                    method="POST",
                )
                with urllib.request.urlopen(req, timeout=10) as res:
                    body = res.read().decode("utf-8", errors="replace")
                    if res.status in (200, 201):
                        return {"status": "success", "provider": "whatsapp_cloud_api", "data": json.loads(body)}
            except Exception as exc:
                print(f"[WhatsApp Error] {type(exc).__name__}: {exc}")

        if not os.getenv("RENDER"):
            print(f"\n[KPITAL WHATSAPP LOCAL] Para: {clean_phone} | Código: {code}\n")
            return {
                "status": "simulated",
                "provider": "console",
                "wa_link": f"https://wa.me/{clean_phone}?text={urllib.parse.quote(message_text)}",
            }

        return {"status": "error", "provider": "none"}
