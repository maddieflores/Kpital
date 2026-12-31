"""
Servicio de Oportunidades Comerciales y Tendencias Estacionales.
Indica al usuario qué productos tienen mayor demanda en el país según el mes actual
y el mes estimado de llegada cuando se compra mercadería por internet o importación.
"""

from datetime import datetime, timedelta
from typing import Dict, Any
from ai_service.prompts.country_contexts import get_country_context

MONTH_NAMES = [
    "", "Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio",
    "Julio", "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre"
]


class SeasonalTrendsService:

    @staticmethod
    def _resolve_season_description(country: Dict[str, Any], month: int) -> str:
        calendar = country.get("seasonal_calendar", {})
        for key, description in calendar.items():
            parts = key.split("-")
            if len(parts) == 1 and parts[0].isdigit() and int(parts[0]) == month:
                return description
            if (
                len(parts) == 2
                and parts[0].isdigit()
                and parts[1].isdigit()
                and int(parts[0]) <= month <= int(parts[1])
            ):
                return description
        return "Temporada regular de comercio y consumo cotidiano."

    @staticmethod
    def get_season_context_by_offset(country_code: str = "BO", arrival_days: int = 0) -> Dict[str, Any]:
        """
        Obtiene el contexto estacional comparando el mes actual de compra contra
        el mes estimado en el que llegará la mercadería (hoy + arrival_days).
        """
        now = datetime.now()
        safe_days = max(0, min(int(arrival_days or 0), 180))
        arrival_date = now + timedelta(days=safe_days)

        country = get_country_context(country_code)
        current_month = now.month
        arrival_month = arrival_date.month

        current_season = SeasonalTrendsService._resolve_season_description(country, current_month)
        arrival_season = SeasonalTrendsService._resolve_season_description(country, arrival_month)

        return {
            "country": country["country_name"],
            "current_month_num": current_month,
            "current_month": MONTH_NAMES[current_month],
            "current_season_focus": current_season,
            "arrival_days": safe_days,
            "arrival_month_num": arrival_month,
            "arrival_month": MONTH_NAMES[arrival_month],
            "arrival_season_focus": arrival_season,
            "month_changed": current_month != arrival_month,
            "evergreen_products": country["evergreen_products"],
        }

    @staticmethod
    def get_current_opportunities(country_code: str = "BO") -> Dict[str, Any]:
        """
        Devuelve las mejores oportunidades de negocio y productos recomendados
        para el mes actual en el país seleccionado.
        """
        ctx = SeasonalTrendsService.get_season_context_by_offset(country_code=country_code, arrival_days=0)
        current_month_name = ctx["current_month"]
        season_description = ctx["current_season_focus"]

        return {
            "country": ctx["country"],
            "current_month": current_month_name,
            "seasonal_focus": season_description,
            "evergreen_products": ctx["evergreen_products"],
            "ai_actionable_tip": (
                f"Si planeas invertir en {current_month_name}, combina un 70% de capital "
                f"en productos de alta rotación constante y un 30% en mercadería de temporada ({season_description}) "
                f"para maximizar liquidez y no quedarte con mercadería estancada."
            ),
        }
