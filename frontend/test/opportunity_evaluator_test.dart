import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:finanzas_app/core/theme/app_theme.dart';
import 'package:finanzas_app/features/accounts/providers/accounts_provider.dart';
import 'package:finanzas_app/features/ads/providers/ads_provider.dart';
import 'package:finanzas_app/features/inventory/providers/inventory_provider.dart';
import 'package:finanzas_app/features/pricing_ai/pricing_calculator_screen.dart';
import 'package:finanzas_app/features/pricing_ai/services/pricing_ai_service.dart';
import 'package:finanzas_app/features/pricing_ai/widgets/opportunity_verdict_section.dart';

Widget _wrapWithProviders(Widget child) {
  final themeProv = ThemeProvider();
  final ads = AdsProvider()..assignOwner(true);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeProvider>.value(value: themeProv),
      ChangeNotifierProvider<AdsProvider>.value(value: ads),
      ChangeNotifierProvider(create: (_) => InventoryProvider()),
      ChangeNotifierProvider(create: (_) => AccountsProvider()),
    ],
    child: MaterialApp(
      theme: themeProv.themeData,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

void main() {
  testWidgets('PricingCalculatorScreen muestra pestañas y opciones de envío online', (tester) async {
    final themeProv = ThemeProvider();
    final ads = AdsProvider()..assignOwner(true);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ThemeProvider>.value(value: themeProv),
          ChangeNotifierProvider<AdsProvider>.value(value: ads),
          ChangeNotifierProvider(create: (_) => InventoryProvider()),
          ChangeNotifierProvider(create: (_) => AccountsProvider()),
        ],
        child: MaterialApp(
          theme: themeProv.themeData,
          home: const PricingCalculatorScreen(),
        ),
      ),
    );

    expect(find.text('Evaluador Foto / Web'), findsOneWidget);
    expect(find.text('Lote Rápido Feria'), findsOneWidget);
    expect(find.text('Elegir Captura'), findsOneWidget);

    // Hacer scroll y desplegar opciones de pedido por internet / importación
    final onlineToggle = find.textContaining('¿Es pedido por internet / importación?');
    await tester.ensureVisible(onlineToggle);
    await tester.pumpAndSettle();
    await tester.tap(onlineToggle);
    await tester.pumpAndSettle();

    expect(find.text('30 días'), findsOneWidget);
    expect(find.text('45 días'), findsOneWidget);
  });

  testWidgets('OpportunityVerdictSection en modo SIN PRECIO muestra tope de compra y chips instantáneos', (tester) async {
    var switchedToPrice = false;
    const discoveryResult = OpportunityAIResult(
      mode: 'DISCOVERY_NO_PRICE',
      detectedProductName: 'Cepillo Secador 5 en 1',
      category: 'Belleza / Viral',
      country: 'Bolivia',
      currency: 'BOB',
      currencySymbol: 'Bs',
      semaphoreStatus: 'GREEN',
      semaphoreLabel: 'Alta Salida en Redes Sociales',
      semaphoreSummary: 'Producto muy buscado para regalos y uso personal.',
      currentMonth: 'Diciembre',
      arrivalMonth: 'Enero',
      arrivalDays: 15,
      seasonFit: 'ALTO',
      seasonAdvice: 'Buena demanda constante todo el año.',
      riskLevel: 'BAJO',
      riskReason: 'Sin tallas y fácil de demostrar en video.',
      antiDeadStockTip: 'Valida con 6 unidades antes de traer caja.',
      suggestedTestUnits: 6,
      estimatedMarketUnitRange: '120 Bs - 160 Bs',
      maxRecommendedUnitBuyCost: 75.0,
      localTip: 'Cobra con QR Simple.',
      followUpChips: [
        FollowUpChip(
          id: 'c1',
          question: '¿Dónde lo vendo más rápido?',
          answer: 'En TikTok Bolivia y Facebook Marketplace con entrega inmediata.',
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapWithProviders(
        OpportunityVerdictSection(
          result: discoveryResult,
          onSaveToInventory: () {},
          onCreateSavingsVault: () {},
          onSwitchToEnterPrice: () => switchedToPrice = true,
        ),
      ),
    );

    expect(find.text('RADAR: ¿TIENE SALIDA?'), findsOneWidget);
    expect(find.text('Máx 75.00 Bs'), findsOneWidget);
    expect(find.text('120 Bs - 160 Bs'), findsOneWidget);

    // Hacer scroll al chip híbrido, tocarlo y verificar respuesta instantánea
    final chipFinder = find.text('¿Dónde lo vendo más rápido?');
    await tester.ensureVisible(chipFinder);
    await tester.pumpAndSettle();
    await tester.tap(chipFinder);
    await tester.pumpAndSettle();
    expect(find.textContaining('En TikTok Bolivia y Facebook Marketplace'), findsOneWidget);

    // Hacer scroll al botón para pasar a calcular ganancia con precio
    final enterPriceBtn = find.textContaining('Ya conseguí precio');
    await tester.ensureVisible(enterPriceBtn);
    await tester.pumpAndSettle();
    await tester.tap(enterPriceBtn);
    await tester.pump();
    expect(switchedToPrice, isTrue);
  });

  testWidgets('OpportunityVerdictSection en modo CON PRECIO muestra escalas x1/x6/x12, Inventario y Bóveda', (tester) async {
    var savedInventory = false;
    var createdVault = false;
    const pricedResult = OpportunityAIResult(
      mode: 'WITH_PRICE',
      detectedProductName: 'Termo Digital LED',
      category: 'Hogar',
      country: 'Bolivia',
      currency: 'BOB',
      currencySymbol: 'Bs',
      semaphoreStatus: 'GREEN',
      semaphoreLabel: 'Compra Rentable para Reventa',
      semaphoreSummary: 'Excelente margen comercial para vender por unidad y docena.',
      currentMonth: 'Diciembre',
      arrivalMonth: 'Diciembre',
      arrivalDays: 0,
      seasonFit: 'ALTO',
      seasonAdvice: 'Alta rotación inmediata.',
      riskLevel: 'BAJO',
      riskReason: 'Sin tallas.',
      antiDeadStockTip: 'Prueba con 12 unidades.',
      suggestedTestUnits: 12,
      estimatedMarketUnitRange: '35 Bs - 45 Bs',
      maxRecommendedUnitBuyCost: 22.0,
      landedTotalCost: 240.0,
      shippingCost: 24.0,
      batchUnits: 12,
      unitCost: 20.0,
      halfDozenCost: 120.0,
      dozenCost: 240.0,
      suggestedUnitPrice: 33.33,
      suggestedHalfDozenPrice: 171.43,
      suggestedDozenPrice: 300.00,
      unitMarginPercent: 40.0,
      halfDozenMarginPercent: 30.0,
      dozenMarginPercent: 20.0,
      localTip: 'Ofrece descuento por media docena.',
      followUpChips: [],
    );

    await tester.pumpWidget(
      _wrapWithProviders(
        OpportunityVerdictSection(
          result: pricedResult,
          onSaveToInventory: () => savedInventory = true,
          onCreateSavingsVault: () => createdVault = true,
          onSwitchToEnterPrice: () {},
        ),
      ),
    );

    expect(find.text('EVALUACIÓN DE REVENTA'), findsOneWidget);
    expect(find.text('33.33 Bs'), findsOneWidget);
    expect(find.text('171.43 Bs'), findsOneWidget);
    expect(find.text('300.00 Bs'), findsOneWidget);

    final invBtn = find.text('Guardar en Inventario');
    await tester.ensureVisible(invBtn);
    await tester.pumpAndSettle();
    await tester.tap(invBtn);

    final vaultBtn = find.text('Crear Bóveda Ahorro');
    await tester.ensureVisible(vaultBtn);
    await tester.pumpAndSettle();
    await tester.tap(vaultBtn);
    await tester.pump();

    expect(savedInventory, isTrue);
    expect(createdVault, isTrue);
  });
}
