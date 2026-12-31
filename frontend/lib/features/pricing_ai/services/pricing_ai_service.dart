import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class PricingAIResult {
  final String productName;
  final String country;
  final String currency;
  final double unitCost;
  final double halfDozenCost;
  final double dozenCost;

  // Precios sugeridos (CU-6.2)
  final double suggestedUnitPrice;
  final double suggestedHalfDozenPrice;
  final double suggestedDozenPrice;

  // Márgenes proyectados
  final double unitMarginPercent;
  final double halfDozenMarginPercent;
  final double dozenMarginPercent;

  // Veredicto de compra con IA (CU-6.1)
  final bool isPurchaseCostFavorable;
  final String advice;
  final String localTip;

  const PricingAIResult({
    required this.productName,
    required this.country,
    required this.currency,
    required this.unitCost,
    required this.halfDozenCost,
    required this.dozenCost,
    required this.suggestedUnitPrice,
    required this.suggestedHalfDozenPrice,
    required this.suggestedDozenPrice,
    required this.unitMarginPercent,
    required this.halfDozenMarginPercent,
    required this.dozenMarginPercent,
    required this.isPurchaseCostFavorable,
    required this.advice,
    required this.localTip,
  });
}

class SeasonalTrendResult {
  final String country;
  final String currentMonth;
  final String seasonalFocus;
  final List<String> topProducts;
  final List<String> evergreenProducts;
  final String capitalAllocationTip;

  const SeasonalTrendResult({
    required this.country,
    required this.currentMonth,
    required this.seasonalFocus,
    required this.topProducts,
    required this.evergreenProducts,
    required this.capitalAllocationTip,
  });
}

class FollowUpChip {
  final String id;
  final String question;
  final String answer;

  const FollowUpChip({
    required this.id,
    required this.question,
    required this.answer,
  });

  factory FollowUpChip.fromJson(Map<String, dynamic> json) {
    return FollowUpChip(
      id: (json['id'] ?? 'chip').toString(),
      question: (json['question'] ?? '').toString(),
      answer: (json['answer'] ?? '').toString(),
    );
  }
}

class OpportunityAIResult {
  final String mode; // 'WITH_PRICE' o 'DISCOVERY_NO_PRICE'
  final String detectedProductName;
  final String category;
  final String country;
  final String currency;
  final String currencySymbol;

  // Semáforo comercial
  final String semaphoreStatus; // 'GREEN', 'YELLOW', 'RED'
  final String semaphoreLabel;
  final String semaphoreSummary;

  // Estacionalidad y llegada
  final String currentMonth;
  final String arrivalMonth;
  final int arrivalDays;
  final String seasonFit; // 'ALTO', 'MEDIO', 'BAJO'
  final String seasonAdvice;

  // Riesgo anti-clavo (inventario parado)
  final String riskLevel; // 'BAJO', 'MEDIO', 'ALTO'
  final String riskReason;
  final String antiDeadStockTip;
  final int suggestedTestUnits;

  // Referencia de precio (útil sobre todo cuando no hay precio de proveedor)
  final String estimatedMarketUnitRange;
  final double maxRecommendedUnitBuyCost;

  // Costos y escalas sugeridas (presentes en modo WITH_PRICE)
  final double? landedTotalCost;
  final double? shippingCost;
  final int? batchUnits;
  final double? unitCost;
  final double? halfDozenCost;
  final double? dozenCost;
  final double? suggestedUnitPrice;
  final double? suggestedHalfDozenPrice;
  final double? suggestedDozenPrice;
  final double? unitMarginPercent;
  final double? halfDozenMarginPercent;
  final double? dozenMarginPercent;

  final String localTip;
  final List<FollowUpChip> followUpChips;

  bool get isWithPrice =>
      mode == 'WITH_PRICE' &&
      unitCost != null &&
      suggestedUnitPrice != null &&
      (landedTotalCost ?? 0) > 0;

  const OpportunityAIResult({
    required this.mode,
    required this.detectedProductName,
    required this.category,
    required this.country,
    required this.currency,
    required this.currencySymbol,
    required this.semaphoreStatus,
    required this.semaphoreLabel,
    required this.semaphoreSummary,
    required this.currentMonth,
    required this.arrivalMonth,
    required this.arrivalDays,
    required this.seasonFit,
    required this.seasonAdvice,
    required this.riskLevel,
    required this.riskReason,
    required this.antiDeadStockTip,
    required this.suggestedTestUnits,
    required this.estimatedMarketUnitRange,
    required this.maxRecommendedUnitBuyCost,
    this.landedTotalCost,
    this.shippingCost,
    this.batchUnits,
    this.unitCost,
    this.halfDozenCost,
    this.dozenCost,
    this.suggestedUnitPrice,
    this.suggestedHalfDozenPrice,
    this.suggestedDozenPrice,
    this.unitMarginPercent,
    this.halfDozenMarginPercent,
    this.dozenMarginPercent,
    required this.localTip,
    required this.followUpChips,
  });
}

class PricingAIService {
  static const String _defaultBackendUrl = String.fromEnvironment(
    'BACKEND_URL',
    defaultValue: 'https://kpital-api.onrender.com',
  );
  static const String _backendBaseUrl = String.fromEnvironment(
    'AI_BACKEND_URL',
    defaultValue: _defaultBackendUrl,
  );

  static const List<String> _monthNames = [
    '',
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];

  /// Evaluador Inteligente Híbrido (Con o Sin Precio + Captura opcional + 3 Chips instantáneos)
  static Future<OpportunityAIResult> evaluateOpportunity({
    String countryCode = 'BO',
    String productName = '',
    String? imageBase64,
    String imageMimeType = 'image/jpeg',
    double? purchaseCost,
    int? batchUnits,
    double shippingOrExtraCost = 0.0,
    int arrivalDays = 0,
    String userNote = '',
  }) async {
    try {
      final url = Uri.parse('$_backendBaseUrl/api/ai/evaluate-opportunity');
      final response = await http
          .post(
            url,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'country_code': countryCode,
              'product_name': productName.trim(),
              'image_base64': imageBase64,
              'image_mime_type': imageMimeType,
              'purchase_cost': (purchaseCost != null && purchaseCost > 0) ? purchaseCost : null,
              'batch_units': (batchUnits != null && batchUnits > 0) ? batchUnits : null,
              'shipping_or_extra_cost': shippingOrExtraCost,
              'arrival_days': arrivalDays,
              'user_note': userNote.trim(),
            }),
          )
          .timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final sem = (data['semaphore'] as Map<String, dynamic>?) ?? {};
        final season = (data['seasonality'] as Map<String, dynamic>?) ?? {};
        final risk = (data['inventory_risk'] as Map<String, dynamic>?) ?? {};
        final priceRef = (data['price_reference'] as Map<String, dynamic>?) ?? {};
        final breakdown = data['cost_breakdown'] as Map<String, dynamic>?;
        final pricing = data['suggested_pricing'] as Map<String, dynamic>?;
        final rawChips = (data['follow_up_chips'] as List<dynamic>?) ?? [];

        return OpportunityAIResult(
          mode: (data['mode'] ?? 'DISCOVERY_NO_PRICE').toString(),
          detectedProductName: (data['detected_product_name'] ??
                  (productName.trim().isNotEmpty ? productName.trim() : 'Producto Analizado'))
              .toString(),
          category: (data['category'] ?? 'Comercio General').toString(),
          country: (data['country'] ?? (countryCode == 'BO' ? 'Bolivia' : 'Argentina')).toString(),
          currency: (data['currency'] ?? (countryCode == 'BO' ? 'BOB' : 'ARS')).toString(),
          currencySymbol: (data['currency_symbol'] ?? (countryCode == 'BO' ? 'Bs' : '\$')).toString(),
          semaphoreStatus: (sem['status'] ?? 'YELLOW').toString(),
          semaphoreLabel: (sem['label'] ?? 'Evaluación Lista').toString(),
          semaphoreSummary: (sem['summary'] ?? '').toString(),
          currentMonth: (season['current_month'] ?? _monthNames[DateTime.now().month]).toString(),
          arrivalMonth: (season['arrival_month'] ?? _monthNames[DateTime.now().month]).toString(),
          arrivalDays: (season['arrival_days'] as num?)?.toInt() ?? arrivalDays,
          seasonFit: (season['season_fit'] ?? 'MEDIO').toString(),
          seasonAdvice: (season['season_advice'] ?? '').toString(),
          riskLevel: (risk['level'] ?? 'MEDIO').toString(),
          riskReason: (risk['reason'] ?? '').toString(),
          antiDeadStockTip: (risk['anti_dead_stock_tip'] ?? '').toString(),
          suggestedTestUnits: (risk['suggested_test_units'] as num?)?.toInt() ?? 12,
          estimatedMarketUnitRange: (priceRef['estimated_market_unit_range'] ?? '').toString(),
          maxRecommendedUnitBuyCost: _parseAmount(priceRef['max_recommended_unit_buy_cost']),
          landedTotalCost: breakdown != null ? _parseAmount(breakdown['landed_total_cost']) : null,
          shippingCost: breakdown != null ? _parseAmount(breakdown['shipping_or_extra_cost']) : null,
          batchUnits: breakdown != null ? (breakdown['batch_units'] as num?)?.toInt() : null,
          unitCost: breakdown != null ? _parseAmount(breakdown['unit_cost']) : null,
          halfDozenCost: breakdown != null ? _parseAmount(breakdown['half_dozen_cost']) : null,
          dozenCost: breakdown != null ? _parseAmount(breakdown['dozen_cost']) : null,
          suggestedUnitPrice: pricing != null ? _parseAmount(pricing['unit']?['price']) : null,
          suggestedHalfDozenPrice: pricing != null ? _parseAmount(pricing['half_dozen']?['price']) : null,
          suggestedDozenPrice: pricing != null ? _parseAmount(pricing['dozen']?['price']) : null,
          unitMarginPercent: pricing != null ? _parseAmount(pricing['unit']?['margin_percent']) : null,
          halfDozenMarginPercent: pricing != null ? _parseAmount(pricing['half_dozen']?['margin_percent']) : null,
          dozenMarginPercent: pricing != null ? _parseAmount(pricing['dozen']?['margin_percent']) : null,
          localTip: (data['local_tip'] ?? '').toString(),
          followUpChips: rawChips
              .whereType<Map<String, dynamic>>()
              .map(FollowUpChip.fromJson)
              .toList(),
        );
      }
    } catch (_) {
      debugPrint('Usando motor híbrido embebido de respaldo en Flutter.');
    }

    return _buildLocalOpportunityFallback(
      countryCode: countryCode,
      productName: productName,
      hasImage: imageBase64 != null && imageBase64.isNotEmpty,
      purchaseCost: purchaseCost,
      batchUnits: batchUnits,
      shippingOrExtraCost: shippingOrExtraCost,
      arrivalDays: arrivalDays,
      userNote: userNote,
    );
  }

  static OpportunityAIResult _buildLocalOpportunityFallback({
    required String countryCode,
    required String productName,
    required bool hasImage,
    required double? purchaseCost,
    required int? batchUnits,
    required double shippingOrExtraCost,
    required int arrivalDays,
    required String userNote,
  }) {
    final isBo = countryCode == 'BO';
    final curr = isBo ? 'Bs' : '\$';
    final countryName = isBo ? 'Bolivia' : 'Argentina';
    final now = DateTime.now();
    final arrivalDate = now.add(Duration(days: arrivalDays < 0 ? 0 : arrivalDays));
    final currentMonthName = _monthNames[now.month];
    final arrivalMonthName = _monthNames[arrivalDate.month];

    final displayName = productName.trim().isNotEmpty
        ? productName.trim()
        : (hasImage ? 'Producto detectado en captura' : 'Producto en evaluación');
    final combined = '$displayName $userNote'.toLowerCase();

    final hasSizes = [
      'polera',
      'parka',
      'chamarra',
      'zapatilla',
      'zapato',
      'ropa',
      'jean',
      'pantalon',
      'vestido',
    ].any(combined.contains);
    final isViral = [
      'tiktok',
      'led',
      'mini',
      'usb',
      'portatil',
      'portátil',
      'viral',
      'auricular',
      'smart',
    ].any(combined.contains);

    final category = hasSizes
        ? 'Moda y Calzado'
        : (isViral ? 'Gadget / Tendencia Online' : 'Comercio y Uso Cotidiano');
    final riskLevel = (hasSizes || isViral) ? 'MEDIO' : 'BAJO';
    final riskReason = hasSizes
        ? 'Al manejar tallas o variantes existe riesgo de quedarte con tallas extremas sin rotar.'
        : (isViral
            ? 'Los productos virales de redes sociales salen rápido al inicio, pero se saturan si tardas mucho en traerlos.'
            : 'Producto sin restricción de tallas, fácil de rotar por unidad o en pequeños paquetes.');
    final antiTip = hasSizes
        ? 'Pide curva concentrada en tallas centrales (M y L) y valida primero con 6 a 12 unidades.'
        : 'Publica la foto 48 horas en estados de WhatsApp y Marketplace antes de comprar caja cerrada (Regla 70/30).';
    final testUnits = isViral ? 6 : 12;

    final hasValidPrice = purchaseCost != null && purchaseCost > 0;
    final units = (batchUnits != null && batchUnits > 0) ? batchUnits : 1;

    double? landedTotal;
    double? uCost;
    double? hCost;
    double? dCost;
    double? uSale;
    double? hSale;
    double? dSale;
    String semStatus;
    String semLabel;
    String semSummary;
    double maxBuy;
    String estRange;

    if (hasValidPrice) {
      landedTotal = double.parse((purchaseCost + shippingOrExtraCost).toStringAsFixed(2));
      uCost = double.parse((landedTotal / units).toStringAsFixed(2));
      hCost = double.parse((uCost * 6).toStringAsFixed(2));
      dCost = double.parse((uCost * 12).toStringAsFixed(2));

      final uFactor = isBo ? 0.60 : 0.50;
      final hFactor = isBo ? 0.70 : 0.65;
      final dFactor = isBo ? 0.80 : 0.75;

      uSale = double.parse((uCost / uFactor).toStringAsFixed(2));
      hSale = double.parse((hCost / hFactor).toStringAsFixed(2));
      dSale = double.parse((dCost / dFactor).toStringAsFixed(2));

      final shipRatio = landedTotal > 0 ? (shippingOrExtraCost / landedTotal) : 0.0;
      if (shipRatio > 0.35) {
        semStatus = 'YELLOW';
        semLabel = 'Rentable con Cuidado: Envío Alto';
        semSummary =
            'El envío representa ${(shipRatio * 100).toStringAsFixed(0)}% del costo total ($uCost $curr/u puesto en mano). Negocia flete o agrupa unidades.';
      } else {
        semStatus = 'GREEN';
        semLabel = 'Compra Viable para Reventa';
        semSummary =
            'Tu costo real puesto en mano es $uCost $curr por unidad. Te permite revender a $uSale $curr al detalle con margen saludable.';
      }
      maxBuy = double.parse((uCost * 1.10).toStringAsFixed(2));
      estRange = '${(dSale / 12).toStringAsFixed(0)} $curr - ${(uSale * 1.15).toStringAsFixed(0)} $curr';
    } else {
      semStatus = (hasSizes || isViral) ? 'YELLOW' : 'GREEN';
      semLabel = semStatus == 'YELLOW'
          ? 'Salida Media: Conviene Validar Primero'
          : 'Buena Salida Comercial Estimada';
      semSummary =
          'Para "$displayName", conviene iniciar con un lote corto de prueba ($testUnits uds) para comprobar rotación real sin inmovilizar tu capital.';
      maxBuy = isBo ? 35.0 : 4500.0;
      estRange = '${(maxBuy * 1.6).toStringAsFixed(0)} $curr - ${(maxBuy * 2.2).toStringAsFixed(0)} $curr';
    }

    final seasonFocus = _seasonLabelForMonth(arrivalDate.month);
    final seasonAdvice = arrivalDays > 0
        ? 'Tu pedido tardará $arrivalDays días y llegará en $arrivalMonthName ($seasonFocus). Asegúrate de que llegue antes del pico de la temporada.'
        : 'Disponibilidad inmediata en $currentMonthName ($seasonFocus), ideal para testear rotación esta misma semana.';

    final localTip = isBo
        ? 'En Bolivia, publica con precio al detalle y combo de media docena en Facebook Marketplace y cierra cobros al instante con QR Simple.'
        : 'En Argentina, calcula tu precio sobre el costo de reposición del próximo lote y ofrece descuento por pago inmediato.';

    final mode = hasValidPrice ? 'WITH_PRICE' : 'DISCOVERY_NO_PRICE';

    return OpportunityAIResult(
      mode: mode,
      detectedProductName: displayName,
      category: category,
      country: countryName,
      currency: isBo ? 'BOB' : 'ARS',
      currencySymbol: curr,
      semaphoreStatus: semStatus,
      semaphoreLabel: semLabel,
      semaphoreSummary: semSummary,
      currentMonth: currentMonthName,
      arrivalMonth: arrivalMonthName,
      arrivalDays: arrivalDays,
      seasonFit: arrivalDate.month != now.month ? 'MEDIO' : 'ALTO',
      seasonAdvice: seasonAdvice,
      riskLevel: riskLevel,
      riskReason: riskReason,
      antiDeadStockTip: antiTip,
      suggestedTestUnits: testUnits,
      estimatedMarketUnitRange: estRange,
      maxRecommendedUnitBuyCost: maxBuy,
      landedTotalCost: landedTotal,
      shippingCost: shippingOrExtraCost,
      batchUnits: hasValidPrice ? units : null,
      unitCost: uCost,
      halfDozenCost: hCost,
      dozenCost: dCost,
      suggestedUnitPrice: uSale,
      suggestedHalfDozenPrice: hSale,
      suggestedDozenPrice: dSale,
      unitMarginPercent: hasValidPrice ? (isBo ? 40.0 : 50.0) : null,
      halfDozenMarginPercent: hasValidPrice ? (isBo ? 30.0 : 35.0) : null,
      dozenMarginPercent: hasValidPrice ? (isBo ? 20.0 : 25.0) : null,
      localTip: localTip,
      followUpChips: [
        FollowUpChip(
          id: 'channel',
          question: '¿Dónde lo vendo más rápido?',
          answer:
              'Para mover "$displayName" rápido en $countryName, sube un video corto mostrando su uso real en TikTok/Estados y publícalo en Marketplace con entrega rápida.',
        ),
        FollowUpChip(
          id: 'test_qty',
          question: '¿Cuántas unidades traigo para probar?',
          answer:
              'Empieza con $testUnits unidades usando solo el 30% de tu capital destinado a pruebas (Regla 70/30). Escala a docena o caja solo si vendes la mitad en 10 días.',
        ),
        FollowUpChip(
          id: 'strategy',
          question: hasValidPrice
              ? '¿Vendo por unidad o por docena?'
              : '¿Cómo sé si el proveedor me da buen precio?',
          answer: hasValidPrice
              ? 'Vende al detalle para capturar el máximo margen y ofrece pack de media docena a revendedores de barrio para recuperar tu capital rápido.'
              : 'Cotiza en al menos 2 mayoristas y busca que tu costo unitario puesto en mano (con envío) no supere el 55%–60% del precio al que ya se vende en redes.',
        ),
      ],
    );
  }

  static String _seasonLabelForMonth(int month) {
    if (month == 1 || month == 2) return 'Temporada Escolar y Carnaval';
    if (month == 3 || month == 4) return 'Media Estación y Otoño';
    if (month == 5) return 'Día de la Madre y Pre-Invierno';
    if (month == 6 || month == 7) return 'Pleno Invierno y Vacaciones';
    if (month == 8 || month == 9) return 'Fiestas Patrias y Primavera';
    if (month == 10 || month == 11) return 'Todos Santos y Pre-Campaña Navideña';
    return 'Navidad, Año Nuevo y Regalos';
  }

  /// CU-6.1 & CU-6.2: Evaluador de Compra y Recomendador de Precios con IA
  static Future<PricingAIResult> evaluateAndRecommendPricing({
    required String productName,
    required double totalPurchaseCost,
    required int batchUnits,
    String countryCode = 'BO',
    String extraNotes = '',
  }) async {
    // 1. Intento de consulta al Backend FastAPI si está levantado
    try {
      final url = Uri.parse('$_backendBaseUrl/api/ai/analyze-pricing');
      final response = await http
          .post(
            url,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'product_name': productName,
              'total_purchase_cost': totalPurchaseCost,
              'batch_units': batchUnits,
              'country_code': countryCode,
              'extra_notes': extraNotes,
            }),
          )
          .timeout(const Duration(seconds: 90));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final breakdown = data['cost_breakdown'];
        final pricing = data['suggested_pricing'];
        final verdict = data['ai_verdict'];

        return PricingAIResult(
          productName: data['product_name'] ?? productName,
          country: data['country'] ?? 'Bolivia',
          currency: data['currency'] ?? 'BOB',
          unitCost: _parseAmount(breakdown['unit_cost']),
          halfDozenCost: _parseAmount(breakdown['half_dozen_cost']),
          dozenCost: _parseAmount(breakdown['dozen_cost']),
          suggestedUnitPrice: _parseAmount(pricing['unit']['price']),
          suggestedHalfDozenPrice: _parseAmount(pricing['half_dozen']['price']),
          suggestedDozenPrice: _parseAmount(pricing['dozen']['price']),
          unitMarginPercent: 40.0,
          halfDozenMarginPercent: 30.0,
          dozenMarginPercent: 20.0,
          isPurchaseCostFavorable: verdict['is_purchase_cost_favorable'] ?? true,
          advice: verdict['advice'] ?? '',
          localTip: verdict['local_tip'] ?? '',
        );
      }
    } catch (_) {
      debugPrint('Usando motor económico embebido para la IA.');
    }

    // 2. Motor Económico Embebido (Contextualizado a Bolivia / Argentina)
    final curr = countryCode == 'BO' ? 'Bs' : '\$';
    final countryName = countryCode == 'BO' ? 'Bolivia' : 'Argentina';

    final unitCost = double.parse((totalPurchaseCost / batchUnits).toStringAsFixed(2));
    final halfCost = double.parse((unitCost * 6).toStringAsFixed(2));
    final dozCost = double.parse((unitCost * 12).toStringAsFixed(2));

    final unitFactor = countryCode == 'BO' ? 0.60 : 0.50;
    final halfFactor = countryCode == 'BO' ? 0.70 : 0.65;
    final dozFactor = countryCode == 'BO' ? 0.80 : 0.75;

    final unitSale = double.parse((unitCost / unitFactor).toStringAsFixed(2));
    final halfSale = double.parse((halfCost / halfFactor).toStringAsFixed(2));
    final dozSale = double.parse((dozCost / dozFactor).toStringAsFixed(2));

    final isFavorable = unitCost > 0;
    final advice = countryCode == 'BO'
        ? 'Para $productName en $countryName, tu costo de $unitCost $curr por unidad te deja un margen muy competitivo. '
            'Vendiendo a $unitSale $curr al detalle ganas el 40% neto, y a $dozSale $curr por docena liquidas el lote con alta rotación.'
        : 'Para el mercado argentino, considerando el costo de reposición e inflación, fija $unitSale $curr al detalle para blindar tu capital.';

    final localTip = countryCode == 'BO'
        ? 'Tip de mercado en Bolivia: Si el cliente compra por docena ($dozSale $curr), ofrece cobro inmediato con QR Simple de Banco Unión o BCP para evitar pérdidas por billetes falsos o cambio.'
        : 'Tip en Argentina: Ajusta tus precios de venta cada 15 a 30 días para no vender por debajo del costo del nuevo lote.';

    return PricingAIResult(
      productName: productName,
      country: countryName,
      currency: countryCode == 'BO' ? 'BOB' : 'ARS',
      unitCost: unitCost,
      halfDozenCost: halfCost,
      dozenCost: dozCost,
      suggestedUnitPrice: unitSale,
      suggestedHalfDozenPrice: halfSale,
      suggestedDozenPrice: dozSale,
      unitMarginPercent: countryCode == 'BO' ? 40.0 : 50.0,
      halfDozenMarginPercent: countryCode == 'BO' ? 30.0 : 35.0,
      dozenMarginPercent: countryCode == 'BO' ? 20.0 : 25.0,
      isPurchaseCostFavorable: isFavorable,
      advice: advice,
      localTip: localTip,
    );
  }

  /// CU-6.3: Radar de Oportunidades y Temporadas Comerciales
  static Future<SeasonalTrendResult> getSeasonalOpportunities({String countryCode = 'BO'}) async {
    final now = DateTime.now();
    final month = now.month;
    final currentMonthName = _monthNames[month];

    String seasonalFocus;
    List<String> topProducts;

    if (month == 1 || month == 2) {
      seasonalFocus = 'Temporada Escolar & Carnaval';
      topProducts = [
        'Mochilas y cartucheras escolares',
        'Cuadernos, colores y útiles por mayor',
        'Uniformes y guardapolvos',
        'Espumas y chisguetes de agua',
      ];
    } else if (month == 3 || month == 4) {
      seasonalFocus = 'Media Estación & Otoño';
      topProducts = [
        'Polerones ligeros y chompas delgadas',
        'Paraguas y chamarras rompevientos',
        'Ropa deportiva y calzados urbanos',
      ];
    } else if (month == 5) {
      seasonalFocus = 'Día de la Madre & Vísperas de Invierno';
      topProducts = [
        'Electrodomésticos pequeños y regalos',
        'Chompas gruesas y bufandas',
        'Cosméticos y sets de perfumería',
      ];
    } else if (month == 6 || month == 7) {
      seasonalFocus = 'Pleno Invierno & Vacaciones';
      topProducts = [
        'Fardos de parkas y chamarras térmicas',
        'Medias de lana y guantes polares',
        'Calefactores y mantas térmicas',
      ];
    } else if (month == 8 || month == 9) {
      seasonalFocus = 'Fiestas Patrias & Primavera';
      topProducts = [
        'Ropa ligera de cambio de temporada',
        'Banderas y distintivos cívicos',
        'Accesorios y bisutería',
      ];
    } else if (month == 10 || month == 11) {
      seasonalFocus = 'Todos Santos & Preparación Navideña';
      topProducts = [
        'Fardos de juguetes para fin de año',
        'Luces navideñas y guirnaldas',
        'Panetones y canastones mayoristas',
        'Ropa formal de fiesta y graduaciones',
      ];
    } else {
      seasonalFocus = 'Navidad, Año Nuevo y Regalos';
      topProducts = [
        'Juguetería infantil importada',
        'Luces decorativas LED',
        'Ropa de fiesta y vestidos de gala',
        'Canastones de fin de año',
      ];
    }

    final evergreenProducts = [
      'Abarrotes y alimentos no perecederos',
      'Accesorios de celular (cables, cargadores rápidos, protectores)',
      'Artículos de limpieza y aseo personal',
      'Medias básicas y ropa interior de alta rotación',
    ];

    final tip = (
      'En $currentMonthName te recomendamos la regla de capital 70/30: '
      'Coloca el 70% de tu dinero en productos evergreen de rotación diaria continua, '
      'y el 30% restante en mercadería de temporada ($seasonalFocus) para captar picos de alta ganancia sin arriesgar liquidez.'
    );

    try {
      final url = Uri.parse('$_backendBaseUrl/api/ai/seasonal-trends/$countryCode');
      final response = await http.get(url).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List<String> cloudEvergreens = (data['evergreen_products'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            [];
        return SeasonalTrendResult(
          country: data['country'] ?? (countryCode == 'BO' ? 'Bolivia' : 'Argentina'),
          currentMonth: data['current_month'] ?? currentMonthName,
          seasonalFocus: data['seasonal_focus'] ?? seasonalFocus,
          topProducts: topProducts,
          evergreenProducts: cloudEvergreens.isNotEmpty ? cloudEvergreens : evergreenProducts,
          capitalAllocationTip: data['ai_actionable_tip'] ?? tip,
        );
      }
    } catch (_) {
      debugPrint('Usando radar de temporadas embebido local.');
    }

    return SeasonalTrendResult(
      country: countryCode == 'BO' ? 'Bolivia' : 'Argentina',
      currentMonth: currentMonthName,
      seasonalFocus: seasonalFocus,
      topProducts: topProducts,
      evergreenProducts: evergreenProducts,
      capitalAllocationTip: tip,
    );
  }

  static double _parseAmount(dynamic val) {
    if (val == null) return 0.0;
    if (val is num) return val.toDouble();
    final clean = val.toString().replaceAll(RegExp(r'[^0-9.]'), '');
    return double.tryParse(clean) ?? 0.0;
  }
}
