"""
Agente Inteligente Híbrido de Evaluación de Oportunidades, Reventa y Factibilidad ("¿Tiene salida?").
Soporta entrada multimodal (capturas de pantalla de TikTok, Facebook Marketplace, AliExpress, WhatsApp)
y opera automáticamente en dos modos en una sola consulta:
- WITH_PRICE: Evalúa rentabilidad real puesta en mano (compra + envío), escalas de reventa (x1, x6, x12) y temporada de llegada.
- DISCOVERY_NO_PRICE: Evalúa si un producto visto en foto/video tiene salida, riesgo de inventario clavado y precio techo de compra.
Pre-genera 3 chips contextuales de seguimiento para respuesta instantánea (0 llamadas extra).
"""

import base64
import binascii
import json
import logging
import os
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from dotenv import load_dotenv
from ai_service.calculators.cost_breakdown import CostBreakdownCalculator
from ai_service.prompts.country_contexts import get_country_context
from ai_service.seasonal_trends import SeasonalTrendsService

load_dotenv(Path(__file__).resolve().parents[1] / "backend" / ".env")
load_dotenv()

logger = logging.getLogger("OpportunityAgent")

ALLOWED_MIME_TYPES = {"image/jpeg", "image/png", "image/webp"}
VALID_SEMAPHORES = {"GREEN", "YELLOW", "RED"}
VALID_RISK_LEVELS = {"BAJO", "MEDIO", "ALTO"}
VALID_SEASON_FITS = {"ALTO", "MEDIO", "BAJO"}


class OpportunityAgent:
    def __init__(self, api_key: Optional[str] = None):
        self.api_key = api_key or os.getenv("GEMINI_API_KEY") or os.getenv("GOOGLE_API_KEY")
        self._gemini_client = None

        if self.api_key:
            try:
                from google import genai
                self._gemini_client = genai.Client(
                    api_key=self.api_key,
                    http_options={"timeout": 12000},
                )
                logger.info("Cliente multimodal Gemini inicializado en OpportunityAgent.")
            except Exception as exc:
                logger.warning("No se pudo inicializar Gemini en OpportunityAgent (%s).", type(exc).__name__)

    @staticmethod
    def _decode_image(image_base64: Optional[str], image_mime_type: str) -> Tuple[Optional[bytes], str]:
        if not image_base64 or not image_base64.strip():
            return None, "image/jpeg"

        raw = image_base64.strip()
        detected_mime = image_mime_type if image_mime_type in ALLOWED_MIME_TYPES else "image/jpeg"

        if raw.startswith("data:") and "," in raw:
            header, raw = raw.split(",", 1)
            for mime in ALLOWED_MIME_TYPES:
                if mime in header:
                    detected_mime = mime
                    break

        try:
            decoded = base64.b64decode(raw, validate=False)
            if not decoded or len(decoded) > 2_000_000:
                raise ValueError("Imagen vacía o excede el límite de 2 MB.")
            return decoded, detected_mime
        except (binascii.Error, ValueError) as exc:
            logger.warning("Imagen Base64 descartada (%s).", exc)
            return None, detected_mime

    @staticmethod
    def _build_pricing_scales(
        total_purchase_cost: float,
        shipping_or_extra_cost: float,
        batch_units: int,
        country_code: str,
        curr: str,
    ) -> Tuple[Dict[str, Any], Dict[str, Any]]:
        safe_units = max(1, int(batch_units))
        landed_total = round(max(0.0, float(total_purchase_cost)) + max(0.0, float(shipping_or_extra_cost)), 2)

        breakdown = CostBreakdownCalculator.calculate_cost_scales(
            batch_total_cost=landed_total,
            batch_units=safe_units,
        )
        unit_cost = breakdown["unit_cost"]

        is_bo = country_code.upper() == "BO"
        unit_factor = 0.60 if is_bo else 0.50       # 40% BO, 50% AR (reposición)
        half_factor = 0.70 if is_bo else 0.65       # 30% BO, 35% AR
        dozen_factor = 0.80 if is_bo else 0.75      # 20% BO, 25% AR

        suggested_unit = round(unit_cost / unit_factor, 2)
        suggested_half = round((unit_cost * 6) / half_factor, 2)
        suggested_dozen = round((unit_cost * 12) / dozen_factor, 2)

        unit_metrics = CostBreakdownCalculator.calculate_margins_and_profit(unit_cost, suggested_unit, 1)
        half_metrics = CostBreakdownCalculator.calculate_margins_and_profit(breakdown["half_dozen_cost"], suggested_half, 1)
        dozen_metrics = CostBreakdownCalculator.calculate_margins_and_profit(breakdown["dozen_cost"], suggested_dozen, 1)

        cost_payload = {
            "purchase_cost": round(float(total_purchase_cost), 2),
            "shipping_or_extra_cost": round(float(shipping_or_extra_cost), 2),
            "landed_total_cost": landed_total,
            "batch_units": safe_units,
            "unit_cost": unit_cost,
            "half_dozen_cost": breakdown["half_dozen_cost"],
            "dozen_cost": breakdown["dozen_cost"],
            "formatted_landed_total": f"{landed_total:.2f} {curr}",
            "formatted_unit_cost": f"{unit_cost:.2f} {curr}",
        }

        pricing_payload = {
            "unit": {
                "price": suggested_unit,
                "formatted_price": f"{suggested_unit:.2f} {curr}",
                "profit": unit_metrics.get("profit_per_unit", 0.0),
                "margin_percent": unit_metrics.get("margin_percent", 40.0 if is_bo else 50.0),
                "strategy": "Venta al detalle (TikTok, Marketplace o mostrador) para maximizar ganancia unitaria.",
            },
            "half_dozen": {
                "price": suggested_half,
                "formatted_price": f"{suggested_half:.2f} {curr}",
                "profit": half_metrics.get("profit_per_unit", 0.0),
                "margin_percent": half_metrics.get("margin_percent", 30.0 if is_bo else 35.0),
                "strategy": "Pack de 6 unidades ideal para familias o pequeños revendedores de barrio.",
            },
            "dozen": {
                "price": suggested_dozen,
                "formatted_price": f"{suggested_dozen:.2f} {curr}",
                "profit": dozen_metrics.get("profit_per_unit", 0.0),
                "margin_percent": dozen_metrics.get("margin_percent", 20.0 if is_bo else 25.0),
                "strategy": "Precio mayorista de rotación rápida para recuperar tu capital en pocos días.",
            },
        }
        return cost_payload, pricing_payload

    def evaluate_opportunity(
        self,
        country_code: str = "BO",
        product_name: Optional[str] = None,
        image_base64: Optional[str] = None,
        image_mime_type: str = "image/jpeg",
        purchase_cost: Optional[float] = None,
        batch_units: Optional[int] = None,
        shipping_or_extra_cost: float = 0.0,
        arrival_days: int = 0,
        user_note: Optional[str] = None,
    ) -> Dict[str, Any]:
        """
        Evalúa una oportunidad comercial con o sin precio y con o sin imagen.
        """
        country = get_country_context(country_code)
        curr = country["currency_symbol"]
        season_ctx = SeasonalTrendsService.get_season_context_by_offset(
            country_code=country_code,
            arrival_days=arrival_days,
        )

        clean_name = (product_name or "").strip()
        clean_note = (user_note or "").strip()[:300]
        safe_shipping = max(0.0, float(shipping_or_extra_cost or 0.0))
        user_has_price = purchase_cost is not None and float(purchase_cost) > 0
        safe_units = int(batch_units) if (batch_units is not None and int(batch_units) > 0) else 1

        image_bytes, resolved_mime = self._decode_image(image_base64, image_mime_type)

        gemini_payload = None
        verdict_source = "fallback"
        if self._gemini_client:
            try:
                gemini_payload = self._consult_gemini_multimodal(
                    country=country,
                    season_ctx=season_ctx,
                    product_name=clean_name,
                    user_note=clean_note,
                    image_bytes=image_bytes,
                    image_mime_type=resolved_mime,
                    purchase_cost=float(purchase_cost) if user_has_price else None,
                    batch_units=safe_units if (batch_units and batch_units > 0) else None,
                    shipping_or_extra_cost=safe_shipping,
                )
                if gemini_payload:
                    verdict_source = "gemini"
            except Exception as exc:
                logger.warning("Fallo consulta multimodal Gemini (%s). Activando motor heurístico.", type(exc).__name__)

        # Determinar precio y unidades finales (priorizando datos explícitos del usuario, luego detección en imagen)
        final_price: Optional[float] = float(purchase_cost) if user_has_price else None
        final_units: int = safe_units

        if not user_has_price and gemini_payload:
            detected_price = gemini_payload.get("detected_total_price")
            if isinstance(detected_price, (int, float)) and float(detected_price) > 0:
                final_price = round(float(detected_price), 2)
                detected_u = gemini_payload.get("detected_units")
                if isinstance(detected_u, (int, float)) and int(detected_u) > 0:
                    final_units = int(detected_u)

        if user_has_price and (batch_units is None or int(batch_units) <= 0) and gemini_payload:
            detected_u = gemini_payload.get("detected_units")
            if isinstance(detected_u, (int, float)) and int(detected_u) > 0:
                final_units = int(detected_u)

        mode = "WITH_PRICE" if (final_price is not None and final_price > 0) else "DISCOVERY_NO_PRICE"

        cost_breakdown = None
        suggested_pricing = None
        if mode == "WITH_PRICE" and final_price is not None:
            cost_breakdown, suggested_pricing = self._build_pricing_scales(
                total_purchase_cost=final_price,
                shipping_or_extra_cost=safe_shipping,
                batch_units=final_units,
                country_code=country_code,
                curr=curr,
            )

        if gemini_payload:
            return self._merge_gemini_result(
                mode=mode,
                verdict_source=verdict_source,
                gemini_payload=gemini_payload,
                fallback_name=clean_name or "Producto Analizado",
                country=country,
                season_ctx=season_ctx,
                cost_breakdown=cost_breakdown,
                suggested_pricing=suggested_pricing,
            )

        return self._build_heuristic_fallback(
            mode=mode,
            product_name=clean_name,
            user_note=clean_note,
            has_image=image_bytes is not None,
            country_code=country_code,
            country=country,
            season_ctx=season_ctx,
            cost_breakdown=cost_breakdown,
            suggested_pricing=suggested_pricing,
        )

    def _consult_gemini_multimodal(
        self,
        country: Dict[str, Any],
        season_ctx: Dict[str, Any],
        product_name: str,
        user_note: str,
        image_bytes: Optional[bytes],
        image_mime_type: str,
        purchase_cost: Optional[float],
        batch_units: Optional[int],
        shipping_or_extra_cost: float,
    ) -> Optional[Dict[str, Any]]:
        from google.genai import types

        curr = country["currency_symbol"]
        country_name = country["country_name"]

        price_context_lines = []
        if purchase_cost is not None and purchase_cost > 0:
            units_for_prompt = batch_units or 1
            landed = purchase_cost + shipping_or_extra_cost
            unit_c = landed / max(1, units_for_prompt)
            price_context_lines.append(
                f"- El usuario ingresó precio de compra: {purchase_cost:.2f} {curr} por {units_for_prompt} unidad(es)."
            )
            if shipping_or_extra_cost > 0:
                price_context_lines.append(
                    f"- Costo adicional de envío/importación: {shipping_or_extra_cost:.2f} {curr} "
                    f"(Costo total puesto en mano: {landed:.2f} {curr}, costo unitario real: {unit_c:.2f} {curr})."
                )
            else:
                price_context_lines.append(f"- Costo unitario resultante: {unit_c:.2f} {curr}.")
        else:
            price_context_lines.append(
                "- El usuario NO ingresó un precio numérico. Si en la imagen o en la nota del usuario aparece "
                f"un precio claro en {curr} (o menciona cuánto cuesta por unidad/docena/lote), extráelo en "
                "`detected_total_price` y `detected_units`. Si NO hay ningún precio visible (por ejemplo, es captura "
                "de un video donde solo muestran el producto), deja `detected_total_price` en null y evalúa si el "
                "producto TIENE SALIDA comercial para revender sin quedarse con inventario clavado."
            )

        arrival_info = (
            f"Compra inmediata ({season_ctx['current_month']} - {season_ctx['current_season_focus']})."
            if season_ctx["arrival_days"] == 0
            else (
                f"Pedido por internet que tarda {season_ctx['arrival_days']} días: se pide en "
                f"{season_ctx['current_month']} y llega en {season_ctx['arrival_month']} "
                f"(Temporada al llegar: {season_ctx['arrival_season_focus']})."
            )
        )

        prompt = f"""
Eres el asesor experto en compras, importación ligera y reventa comercial de la app Kpital en {country_name}.
Tu misión principal es proteger el capital del emprendedor para que NO compre caro ni se quede con stock parado ("mercadería clavada").

Datos enviados por el usuario:
- Nombre del producto (si lo escribió): {product_name or "No especificado (identifícalo desde la imagen o la nota)"}
- Nota del usuario: {user_note or "Ninguna"}
- Imagen adjunta: {"Sí, analiza visualmente el producto y cualquier texto/precio en la captura" if image_bytes else "No"}
{chr(10).join(price_context_lines)}
- Calendario y logística: {arrival_info}

Contexto económico de {country_name}:
{country['market_characteristics']}

Reglas obligatorias:
1. Sé realista y honesto: nunca prometas ganancias garantizadas. Si un producto tiene riesgo por tallas, fragilidad, saturación viral o llegar fuera de temporada, adviértelo claramente.
2. En `max_recommended_unit_buy_cost` estima cuánto es lo MÁXIMO razonable en {curr} que debería pagar un revendedor por 1 unidad AL POR MAYOR (por docena o caja) en {country_name} para poder revenderlo con margen saludable frente a los precios actuales de mercado.
3. CRÍTICO (Promo minorista vs. Mayorista): Muchas capturas de TikTok o redes muestran ofertas al consumidor final (ej. "2x75 Bs", "oferta", "remate unitario"). Si el costo unitario detectado o ingresado supera `max_recommended_unit_buy_cost`, NUNCA pongas `semaphore_status` en "GREEN": usa "YELLOW" (si el producto SÍ tiene buena salida, recomendando contactar al vendedor para pedir precio real por docena/mayorista menor o igual a `max_recommended_unit_buy_cost`) o "RED" (si está demasiado caro para revender).
4. Genera exactamente 3 `follow_up_chips` breves y accionables adaptados específicamente a este producto (ej. dónde venderlo más rápido, cómo negociar precio por docena con el proveedor, cómo diferenciarlo).

Responde ÚNICAMENTE con un objeto JSON válido con esta estructura exacta:
{{
  "detected_product_name": "Nombre claro y comercial del producto en español",
  "category": "Categoría comercial corta (ej. Hogar y Cocina, Moda Invierno, Gadget Viral, Accesorios)",
  "detected_total_price": null o número positivo (solo si el usuario no envió precio pero aparece claro en la captura o nota),
  "detected_units": null o entero positivo (unidades correspondientes al precio detectado, ej. 12 si dice docena, 1 si es unitario),
  "semaphore_status": "GREEN" o "YELLOW" o "RED",
  "semaphore_label": "Título corto del veredicto (máx 8 palabras)",
  "semaphore_summary": "Explicación directa de 2 oraciones sobre si conviene comprarlo/revenderlo y si tiene salida real.",
  "season_fit": "ALTO" o "MEDIO" o "BAJO",
  "season_advice": "Evaluación de 1 a 2 oraciones sobre si se venderá bien en el mes de llegada ({season_ctx['arrival_month']}).",
  "inventory_risk_level": "BAJO" o "MEDIO" o "ALTO",
  "inventory_risk_reason": "Por qué podría o no quedarse estancado en inventario (1 a 2 oraciones).",
  "anti_dead_stock_tip": "Estrategia concreta anti-clavo para validar demanda antes de comprar volumen (1 a 2 oraciones).",
  "suggested_test_units": entero positivo recomendado para primera compra de prueba (ej. 6 o 12),
  "estimated_market_unit_range": "Rango estimado de precio de venta al público por unidad en {curr} (ej. '35 {curr} - 50 {curr}')",
  "max_recommended_unit_buy_cost": número positivo con el tope máximo sugerido de compra mayorista por unidad en {curr},
  "local_tip": "Consejo práctico adaptado a ferias, redes sociales o cobros QR en {country_name} (máx 2 oraciones).",
  "follow_up_chips": [
    {{
      "id": "channel",
      "question": "¿Dónde lo vendo más rápido?",
      "answer": "Respuesta práctica y directa en máximo 2 oraciones."
    }},
    {{
      "id": "test_qty",
      "question": "¿Cómo pruebo sin arriesgar capital?",
      "answer": "Respuesta práctica aplicando compra pequeña o preventa (Regla 70/30) en máximo 2 oraciones."
    }},
    {{
      "id": "margin_boost",
      "question": "¿Cómo evito competir solo por precio?",
      "answer": "Idea concreta de combo, presentación o cierre de venta en máximo 2 oraciones."
    }}
  ]
}}
No agregues markdown ni texto fuera del JSON.
"""

        contents: List[Any] = []
        if image_bytes:
            contents.append(types.Part.from_bytes(data=image_bytes, mime_type=image_mime_type))
        contents.append(prompt)

        env_model = os.getenv("GEMINI_MODEL", "").strip()
        base_models = ("gemini-3.5-flash-lite", "gemini-3.8-flash", "gemini-3.6-flash")
        candidate_models = tuple(dict.fromkeys(([env_model] if env_model else []) + list(base_models)))

        last_error = None
        for model_name in candidate_models:
            try:
                response = self._gemini_client.models.generate_content(
                    model=model_name,
                    contents=contents,
                    config={"response_mime_type": "application/json"},
                )
                raw_text = (response.text or "").strip()
                if raw_text.startswith("```json"):
                    raw_text = raw_text[7:]
                if raw_text.startswith("```"):
                    raw_text = raw_text[3:]
                if raw_text.endswith("```"):
                    raw_text = raw_text[:-3]
                parsed = json.loads(raw_text.strip())
                if not isinstance(parsed, dict) or not parsed.get("detected_product_name"):
                    raise ValueError("Respuesta JSON de Gemini incompleta.")
                return parsed
            except Exception as exc:
                last_error = exc
                logger.warning("OpportunityAgent falló con modelo %s (%s).", model_name, type(exc).__name__)

        if last_error:
            raise last_error
        return None

    def _merge_gemini_result(
        self,
        mode: str,
        verdict_source: str,
        gemini_payload: Dict[str, Any],
        fallback_name: str,
        country: Dict[str, Any],
        season_ctx: Dict[str, Any],
        cost_breakdown: Optional[Dict[str, Any]],
        suggested_pricing: Optional[Dict[str, Any]],
    ) -> Dict[str, Any]:
        curr = country["currency_symbol"]
        status = str(gemini_payload.get("semaphore_status", "YELLOW")).upper()
        if status not in VALID_SEMAPHORES:
            status = "YELLOW"

        risk_level = str(gemini_payload.get("inventory_risk_level", "MEDIO")).upper()
        if risk_level not in VALID_RISK_LEVELS:
            risk_level = "MEDIO"

        season_fit = str(gemini_payload.get("season_fit", "MEDIO")).upper()
        if season_fit not in VALID_SEASON_FITS:
            season_fit = "MEDIO"

        raw_max_buy = gemini_payload.get("max_recommended_unit_buy_cost")
        max_buy = round(float(raw_max_buy), 2) if isinstance(raw_max_buy, (int, float)) and raw_max_buy > 0 else (
            round(cost_breakdown["unit_cost"] * 1.05, 2) if cost_breakdown else 25.0
        )

        sem_label = str(gemini_payload.get("semaphore_label") or "Evaluación Comercial Lista").strip()
        sem_summary = str(gemini_payload.get("semaphore_summary") or "").strip()

        # Guardarraíl matemático: si el costo unitario supera el tope mayorista recomendado, no puede ser GREEN directo
        if mode == "WITH_PRICE" and cost_breakdown and cost_breakdown["unit_cost"] > max_buy * 1.05 and status == "GREEN":
            status = "YELLOW"
            sem_label = "Buena salida, pero negocia precio mayorista"
            sem_summary = (
                f"{sem_summary} Ojo: el costo actual ({cost_breakdown['unit_cost']:.2f} {curr}/u) parece precio de oferta "
                f"al detalle; para revender con buen margen busca negociar por docena a máximo {max_buy:.2f} {curr}/u."
            ).strip()

        raw_test_units = gemini_payload.get("suggested_test_units")
        test_units = int(raw_test_units) if isinstance(raw_test_units, (int, float)) and 1 <= int(raw_test_units) <= 500 else 12

        raw_chips = gemini_payload.get("follow_up_chips")
        chips: List[Dict[str, str]] = []
        if isinstance(raw_chips, list):
            for idx, item in enumerate(raw_chips[:3]):
                if isinstance(item, dict) and item.get("question") and item.get("answer"):
                    chips.append({
                        "id": str(item.get("id") or f"chip_{idx + 1}"),
                        "question": str(item["question"]).strip(),
                        "answer": str(item["answer"]).strip(),
                    })
        if len(chips) < 3:
            chips = self._default_chips(
                product_name=str(gemini_payload.get("detected_product_name") or fallback_name),
                country_name=country["country_name"],
                curr=curr,
                mode=mode,
            )

        return {
            "mode": mode,
            "source": verdict_source,
            "detected_product_name": str(gemini_payload.get("detected_product_name") or fallback_name).strip(),
            "category": str(gemini_payload.get("category") or "Comercio General").strip(),
            "country": country["country_name"],
            "currency": country["currency_code"],
            "currency_symbol": curr,
            "semaphore": {
                "status": status,
                "label": sem_label,
                "summary": sem_summary,
            },
            "seasonality": {
                "current_month": season_ctx["current_month"],
                "arrival_month": season_ctx["arrival_month"],
                "arrival_days": season_ctx["arrival_days"],
                "season_fit": season_fit,
                "season_advice": str(
                    gemini_payload.get("season_advice")
                    or f"Considera la demanda de {season_ctx['arrival_month']}: {season_ctx['arrival_season_focus']}"
                ).strip(),
            },
            "inventory_risk": {
                "level": risk_level,
                "reason": str(gemini_payload.get("inventory_risk_reason") or "").strip(),
                "anti_dead_stock_tip": str(gemini_payload.get("anti_dead_stock_tip") or "").strip(),
                "suggested_test_units": test_units,
            },
            "price_reference": {
                "estimated_market_unit_range": str(
                    gemini_payload.get("estimated_market_unit_range") or f"{max_buy * 1.6:.0f} {curr} - {max_buy * 2.2:.0f} {curr}"
                ).strip(),
                "max_recommended_unit_buy_cost": max_buy,
            },
            "cost_breakdown": cost_breakdown,
            "suggested_pricing": suggested_pricing,
            "local_tip": str(gemini_payload.get("local_tip") or "").strip(),
            "follow_up_chips": chips,
        }

    def _build_heuristic_fallback(
        self,
        mode: str,
        product_name: str,
        user_note: str,
        has_image: bool,
        country_code: str,
        country: Dict[str, Any],
        season_ctx: Dict[str, Any],
        cost_breakdown: Optional[Dict[str, Any]],
        suggested_pricing: Optional[Dict[str, Any]],
    ) -> Dict[str, Any]:
        curr = country["currency_symbol"]
        is_bo = country_code.upper() == "BO"
        display_name = product_name or ("Producto de captura" if has_image else "Producto en evaluación")
        combined_text = f"{display_name} {user_note}".lower()

        has_sizes = any(k in combined_text for k in ("polera", "parka", "chamarra", "zapatilla", "zapato", "ropa", "jean", "pantalon", "vestido"))
        is_viral_gadget = any(k in combined_text for k in ("tiktok", "led", "mini", "usb", "portatil", "portátil", "viral", "auricular", "smart"))

        if has_sizes:
            category = "Moda y Calzado"
            risk_level = "MEDIO"
            risk_reason = "Los productos con tallas o colores variados tienen riesgo de dejar tallas extremas sin vender al final del lote."
            anti_tip = "Pide curva surtida en tallas centrales (M y L) y evita comprar fardo grande sin antes probar 6 a 12 unidades."
            test_units = 12
        elif is_viral_gadget:
            category = "Gadget / Tendencia Online"
            risk_level = "MEDIO"
            risk_reason = "Los artículos virales de redes sociales rotan rápido al inicio, pero bajan de precio cuando muchos vendedores los traen."
            anti_tip = "Publica fotos o videos cortos en estados de WhatsApp y Marketplace por 48 horas para medir cuántos clientes reales preguntan."
            test_units = 6
        else:
            category = "Comercio y Uso Cotidiano"
            risk_level = "BAJO"
            risk_reason = "No depende de tallas específicas, lo que facilita liquidar todas las unidades sin quedarte con saldos clavados."
            anti_tip = "Aplica la Regla 70/30 de Kpital: inicia con un lote pequeño de validación antes de comprometer tu capital principal."
            test_units = 12

        if mode == "WITH_PRICE" and cost_breakdown and suggested_pricing:
            unit_cost = cost_breakdown["unit_cost"]
            ship_ratio = (
                cost_breakdown["shipping_or_extra_cost"] / cost_breakdown["landed_total_cost"]
                if cost_breakdown["landed_total_cost"] > 0
                else 0.0
            )
            if ship_ratio > 0.35:
                sem_status = "YELLOW"
                sem_label = "Rentable con Cuidado: Envío Elevado"
                sem_summary = (
                    f"El envío representa {ship_ratio * 100:.0f}% de tu costo total ({unit_cost:.2f} {curr}/u puesto en mano). "
                    f"Conviene negociar envío más barato o subir ligeramente las unidades para diluir el flete."
                )
            else:
                sem_status = "GREEN"
                sem_label = "Compra Viable para Reventa"
                sem_summary = (
                    f"Tu costo real puesto en mano es {unit_cost:.2f} {curr} por unidad (incluyendo envío). "
                    f"Te permite revender a {suggested_pricing['unit']['formatted_price']} al detalle con margen competitivo."
                )
            max_buy = round(unit_cost * 1.10, 2)
            est_range = f"{suggested_pricing['dozen']['price'] / 12:.0f} {curr} - {suggested_pricing['unit']['price'] * 1.15:.0f} {curr}"
        else:
            sem_status = "YELLOW" if (has_sizes or is_viral_gadget) else "GREEN"
            sem_label = (
                "Salida Media: Conviene Validar Primero"
                if sem_status == "YELLOW"
                else "Buena Salida Comercial Estimada"
            )
            sem_summary = (
                f"Para '{display_name}', se proyecta rotación favorable si entras con lote corto de prueba "
                f"({test_units} unidades) y consigues precio mayorista competitivo antes de invertir en volumen."
            )
            max_buy = 35.0 if is_bo else 4500.0
            est_range = f"{max_buy * 1.6:.0f} {curr} - {max_buy * 2.2:.0f} {curr}"

        season_fit = "MEDIO" if season_ctx["month_changed"] else "ALTO"
        if season_ctx["arrival_days"] > 0:
            season_advice = (
                f"Con {season_ctx['arrival_days']} días de espera, tu mercadería llegará en {season_ctx['arrival_month']} "
                f"({season_ctx['arrival_season_focus']}). Verifica que la tendencia siga vigente en ese mes."
            )
        else:
            season_advice = (
                f"Disponibilidad inmediata en {season_ctx['current_month']}: aprovecha el movimiento actual de "
                f"{season_ctx['current_season_focus']}"
            )

        local_tip = (
            "En Bolivia, publica el producto en Facebook Marketplace y grupos locales con precio por unidad y descuento por media docena, cerrando pagos con QR Simple."
            if is_bo
            else "En Argentina, calcula tu precio de venta sobre el costo de reposición actualizado y ofrece pequeño descuento por transferencia o efectivo."
        )

        return {
            "mode": mode,
            "source": "fallback",
            "detected_product_name": display_name,
            "category": category,
            "country": country["country_name"],
            "currency": country["currency_code"],
            "currency_symbol": curr,
            "semaphore": {
                "status": sem_status,
                "label": sem_label,
                "summary": sem_summary,
            },
            "seasonality": {
                "current_month": season_ctx["current_month"],
                "arrival_month": season_ctx["arrival_month"],
                "arrival_days": season_ctx["arrival_days"],
                "season_fit": season_fit,
                "season_advice": season_advice,
            },
            "inventory_risk": {
                "level": risk_level,
                "reason": risk_reason,
                "anti_dead_stock_tip": anti_tip,
                "suggested_test_units": test_units,
            },
            "price_reference": {
                "estimated_market_unit_range": est_range,
                "max_recommended_unit_buy_cost": max_buy,
            },
            "cost_breakdown": cost_breakdown,
            "suggested_pricing": suggested_pricing,
            "local_tip": local_tip,
            "follow_up_chips": self._default_chips(display_name, country["country_name"], curr, mode),
        }

    @staticmethod
    def _default_chips(product_name: str, country_name: str, curr: str, mode: str) -> List[Dict[str, str]]:
        return [
            {
                "id": "channel",
                "question": "¿Dónde lo vendo más rápido?",
                "answer": (
                    f"Para mover '{product_name}' rápido en {country_name}, combina un video corto mostrando su uso real "
                    "en TikTok/Reels con publicación directa en Facebook Marketplace y cierre rápido por WhatsApp."
                ),
            },
            {
                "id": "test_qty",
                "question": "¿Cuántas unidades compro para no clavarme?",
                "answer": (
                    "Empieza con 6 a 12 unidades usando solo el 30% de tu capital destinado a pruebas (Regla 70/30). "
                    "Solo repite compra por caja o fardo si vendes más de la mitad en los primeros 10 días."
                ),
            },
            {
                "id": "strategy",
                "question": (
                    "¿Conviene venderlo por unidad o docena?"
                    if mode == "WITH_PRICE"
                    else "¿Cómo sé si el precio del proveedor es bueno?"
                ),
                "answer": (
                    "Vende las primeras unidades al detalle para capturar el 40% de margen y ofrece precio de media docena "
                    "a revendedores pequeños para recuperar tu capital base rápido."
                    if mode == "WITH_PRICE"
                    else f"Cotiza al menos en 2 mayoristas y asegúrate de que tu costo puesto en mano (sumando envío en {curr}) "
                    "sea como máximo el 55% al 60% del precio al que ya lo ves publicado en Marketplace."
                ),
            },
        ]
