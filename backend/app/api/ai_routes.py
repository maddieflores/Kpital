"""
Rutas REST para el Evaluador Inteligente Híbrido de Oportunidades y Reventa (Módulo 6 Evolucionado).
Procesa capturas de pantalla en memoria (sin almacenar archivos pesados en PostgreSQL)
y aplica límites estrictos para evitar costos excesivos o uso fuera de tema.
"""

from typing import Literal, Optional
from fastapi import APIRouter, HTTPException
from pydantic import BaseModel, Field

from ai_service.opportunity_agent import OpportunityAgent

router = APIRouter(prefix="/api/ai", tags=["IA Comercial y Oportunidades"])

opportunity_agent = OpportunityAgent()


class OpportunityEvaluationRequest(BaseModel):
    country_code: Literal["BO", "AR"] = Field(default="BO")
    product_name: Optional[str] = Field(default="", max_length=120)
    image_base64: Optional[str] = Field(
        default=None,
        max_length=2_400_000,
        description="Imagen JPEG/PNG/WEBP comprimida en Base64 (máx ~1.6 MB).",
    )
    image_mime_type: Literal["image/jpeg", "image/png", "image/webp"] = Field(default="image/jpeg")
    purchase_cost: Optional[float] = Field(default=None, ge=0.0, lt=1_000_000_000.0, allow_inf_nan=False)
    batch_units: Optional[int] = Field(default=None, ge=0, le=100_000)
    shipping_or_extra_cost: float = Field(default=0.0, ge=0.0, lt=1_000_000_000.0, allow_inf_nan=False)
    arrival_days: int = Field(default=0, ge=0, le=180)
    user_note: Optional[str] = Field(
        default="",
        max_length=300,
        description="Nota corta opcional (ej. precio dicho en voz alta en TikTok).",
    )


@router.post("/evaluate-opportunity")
def evaluate_opportunity(req: OpportunityEvaluationRequest):
    """
    Evalúa en una sola consulta multimodal:
    - Modo WITH_PRICE: rentabilidad puesta en mano, escalas de reventa (x1, x6, x12) y temporada de llegada.
    - Modo DISCOVERY_NO_PRICE: si el producto visto en foto/video tiene salida, riesgo anti-clavo y precio techo.
    Devuelve además 3 chips contextuales pre-respondidos para interacción híbrida instantánea.
    """
    has_name = bool((req.product_name or "").strip())
    has_image = bool((req.image_base64 or "").strip())
    has_note = bool((req.user_note or "").strip())

    if not has_name and not has_image and not has_note:
        raise HTTPException(
            status_code=422,
            detail="Envía una captura del producto, su nombre o una nota corta para poder evaluarlo.",
        )

    return opportunity_agent.evaluate_opportunity(
        country_code=req.country_code,
        product_name=req.product_name,
        image_base64=req.image_base64,
        image_mime_type=req.image_mime_type,
        purchase_cost=req.purchase_cost,
        batch_units=req.batch_units,
        shipping_or_extra_cost=req.shipping_or_extra_cost,
        arrival_days=req.arrival_days,
        user_note=req.user_note,
    )
