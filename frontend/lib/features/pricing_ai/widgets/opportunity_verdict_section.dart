import 'package:flutter/material.dart';
import '../../../core/theme/app_design_tokens.dart';
import '../services/pricing_ai_service.dart';
import 'hybrid_followup_chips.dart';

class OpportunityVerdictSection extends StatelessWidget {
  final OpportunityAIResult result;
  final VoidCallback onSaveToInventory;
  final VoidCallback onCreateSavingsVault;
  final VoidCallback onSwitchToEnterPrice;

  const OpportunityVerdictSection({
    super.key,
    required this.result,
    required this.onSaveToInventory,
    required this.onCreateSavingsVault,
    required this.onSwitchToEnterPrice,
  });

  Color _semaphoreColor() {
    switch (result.semaphoreStatus.toUpperCase()) {
      case 'GREEN':
        return const Color(0xFF10B981);
      case 'RED':
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFFF59E0B);
    }
  }

  IconData _semaphoreIcon() {
    switch (result.semaphoreStatus.toUpperCase()) {
      case 'GREEN':
        return Icons.verified_rounded;
      case 'RED':
        return Icons.warning_amber_rounded;
      default:
        return Icons.info_outline_rounded;
    }
  }

  Color _riskColor() {
    switch (result.riskLevel.toUpperCase()) {
      case 'BAJO':
        return const Color(0xFF10B981);
      case 'ALTO':
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFFF59E0B);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final semColor = _semaphoreColor();
    final riskColor = _riskColor();
    final curr = result.currencySymbol;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Tarjeta Principal de Semáforo Comercial
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: semColor.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: semColor.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: semColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      result.isWithPrice ? 'EVALUACIÓN DE REVENTA' : 'RADAR: ¿TIENE SALIDA?',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: semColor,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: tokens.cardBg.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      result.category,
                      style: TextStyle(fontSize: 10, color: tokens.textSecondary, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                result.detectedProductName,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(_semaphoreIcon(), color: semColor, size: 21),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      result.semaphoreLabel,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: semColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                result.semaphoreSummary,
                style: TextStyle(fontSize: 12.5, height: 1.4, color: tokens.textPrimary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Tarjeta de Temporada de Llegada + Riesgo Anti-Clavo
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: tokens.cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: tokens.isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.calendar_month_rounded, size: 18, color: Color(0xFF8B5CF6)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      result.arrivalDays > 0
                          ? 'Temporada al llegar (${result.arrivalMonth} • en ${result.arrivalDays} días)'
                          : 'Temporada actual (${result.currentMonth})',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tokens.textPrimary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                result.seasonAdvice,
                style: TextStyle(fontSize: 12, height: 1.35, color: tokens.textSecondary),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(height: 1),
              ),
              Row(
                children: [
                  Icon(Icons.inventory_2_outlined, size: 18, color: riskColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Riesgo de Inventario Estancado: ${result.riskLevel}',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: riskColor),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                result.riskReason,
                style: TextStyle(fontSize: 12, height: 1.35, color: tokens.textPrimary),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: riskColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.shield_outlined, size: 16, color: riskColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Estrategia Anti-Clavo (prueba con ~${result.suggestedTestUnits} u.): ${result.antiDeadStockTip}',
                        style: TextStyle(fontSize: 11.5, height: 1.35, color: tokens.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3A. Si NO hay precio (Modo Descubrimiento): Referencia de Precio Techo + Botón para cotizar
        if (!result.isWithPrice) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tokens.cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF3366D6).withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.travel_explore_rounded, color: Color(0xFF3366D6), size: 19),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Guía para Cotizar con Proveedores',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: tokens.textPrimary),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _MetricPill(
                        label: 'Venta estimada al público',
                        value: result.estimatedMarketUnitRange,
                        color: const Color(0xFF3366D6),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MetricPill(
                        label: 'Tope máximo compra x1',
                        value: 'Máx ${result.maxRecommendedUnitBuyCost.toStringAsFixed(2)} $curr',
                        color: const Color(0xFF10B981),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: onSwitchToEnterPrice,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF3366D6),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                    icon: const Icon(Icons.calculate_outlined, color: Colors.white, size: 18),
                    label: const Text(
                      'Ya conseguí precio → Calcular mi ganancia',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 3B. Si HAY precio (Modo Rentabilidad y Reventa): Escalas + Acciones a Inventario y Bóveda
        if (result.isWithPrice) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tokens.cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: tokens.isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.price_check_rounded, color: Color(0xFF10B981), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Precios de Reventa Sugeridos',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: tokens.textPrimary),
                      ),
                    ),
                    Text(
                      'Costo real x1: ${result.unitCost!.toStringAsFixed(2)} $curr',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: tokens.textSecondary),
                    ),
                  ],
                ),
                if ((result.shippingCost ?? 0) > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Incluye envío/extras (${result.shippingCost!.toStringAsFixed(2)} $curr) • Total puesto en mano: ${result.landedTotalCost!.toStringAsFixed(2)} $curr (${result.batchUnits ?? 1} u.)',
                    style: TextStyle(fontSize: 11, color: tokens.textSecondary),
                  ),
                ],
                if (result.maxRecommendedUnitBuyCost > 0) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _MetricPill(
                          label: 'Venta público en mercado',
                          value: result.estimatedMarketUnitRange,
                          color: const Color(0xFF3366D6),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _MetricPill(
                          label: 'Tope compra mayorista x1',
                          value: 'Ideal ≤ ${result.maxRecommendedUnitBuyCost.toStringAsFixed(2)} $curr',
                          color: (result.unitCost! > result.maxRecommendedUnitBuyCost * 1.05)
                              ? const Color(0xFFF59E0B)
                              : const Color(0xFF10B981),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                _ScalePriceTile(
                  title: 'Venta al Detalle (x1)',
                  price: '${result.suggestedUnitPrice!.toStringAsFixed(2)} $curr',
                  cost: '${result.unitCost!.toStringAsFixed(2)} $curr',
                  margin: '${(result.unitMarginPercent ?? 40).toStringAsFixed(0)}% margen',
                  subtitle: 'Consumidor final en redes, Marketplace o tienda.',
                  color: const Color(0xFF10B981),
                ),
                const SizedBox(height: 8),
                _ScalePriceTile(
                  title: 'Media Docena (x6)',
                  price: '${(result.suggestedHalfDozenPrice ?? 0).toStringAsFixed(2)} $curr',
                  cost: '${(result.halfDozenCost ?? 0).toStringAsFixed(2)} $curr',
                  margin: '${(result.halfDozenMarginPercent ?? 30).toStringAsFixed(0)}% margen',
                  subtitle: 'Pack familiar o pequeños revendedores.',
                  color: const Color(0xFF3366D6),
                ),
                const SizedBox(height: 8),
                _ScalePriceTile(
                  title: 'Por Docena (x12)',
                  price: '${(result.suggestedDozenPrice ?? 0).toStringAsFixed(2)} $curr',
                  cost: '${(result.dozenCost ?? 0).toStringAsFixed(2)} $curr',
                  margin: '${(result.dozenMarginPercent ?? 20).toStringAsFixed(0)}% margen',
                  subtitle: 'Rotación mayorista rápida para recuperar capital.',
                  color: const Color(0xFF8B5CF6),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: onSaveToInventory,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.inventory_rounded, color: Colors.white, size: 16),
                        label: const Text(
                          'Guardar en Inventario',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onCreateSavingsVault,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF3366D6),
                          side: const BorderSide(color: Color(0xFF3366D6)),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.lock_outline_rounded, size: 16),
                        label: const Text(
                          'Crear Bóveda Ahorro',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 4. Chips Híbridos de Respuesta Instantánea (0 llamadas extra)
        HybridFollowUpChips(chips: result.followUpChips),
        const SizedBox(height: 12),

        // 5. Tip Local + Nota de Transparencia
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: tokens.cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: tokens.isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.05),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.tips_and_updates_outlined, color: Colors.amber, size: 17),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      result.localTip,
                      style: TextStyle(fontSize: 11.5, height: 1.35, color: tokens.textPrimary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Nota: Estimación comercial orientativa basada en tendencias locales. Valida siempre con lotes pequeños antes de invertir todo tu capital.',
                style: TextStyle(fontSize: 10, fontStyle: FontStyle.italic, color: tokens.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MetricPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MetricPill({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 10.5, color: tokens.textSecondary)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }
}

class _ScalePriceTile extends StatelessWidget {
  final String title;
  final String price;
  final String cost;
  final String margin;
  final String subtitle;
  final Color color;

  const _ScalePriceTile({
    required this.title,
    required this.price,
    required this.cost,
    required this.margin,
    required this.subtitle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: tokens.textPrimary)),
              Text(price, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: color)),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Costo real: $cost', style: TextStyle(fontSize: 11, color: tokens.textSecondary)),
              Text(margin, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color)),
            ],
          ),
          const SizedBox(height: 3),
          Text(subtitle, style: TextStyle(fontSize: 10, color: tokens.textSecondary)),
        ],
      ),
    );
  }
}
