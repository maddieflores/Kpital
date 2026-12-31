import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/services/finance_api_service.dart';
import '../../core/theme/app_design_tokens.dart';
import '../accounts/models/account.dart';
import '../accounts/providers/accounts_provider.dart';
import '../ads/providers/ads_provider.dart';
import '../ads/widgets/ad_banner_widget.dart';
import '../inventory/providers/inventory_provider.dart';
import 'services/pricing_ai_service.dart';
import 'widgets/opportunity_image_picker_card.dart';
import 'widgets/opportunity_verdict_section.dart';

class PricingCalculatorScreen extends StatefulWidget {
  const PricingCalculatorScreen({super.key});

  @override
  State<PricingCalculatorScreen> createState() => _PricingCalculatorScreenState();
}

class _PricingCalculatorScreenState extends State<PricingCalculatorScreen> {
  // Modo de vista: 0 = Evaluador IA (Foto / Internet / ¿Tiene salida?), 1 = Calculadora Clásica de Feria
  int _activeTab = 0;
  String _selectedCountry = 'BO';

  // --- Estado Tab 0: Evaluador Inteligente Híbrido ---
  Uint8List? _selectedImageBytes;
  final _oppNameController = TextEditingController();
  final _oppNoteController = TextEditingController();
  final _oppPriceController = TextEditingController();
  final _oppUnitsController = TextEditingController(text: '12');
  final _oppShippingController = TextEditingController();
  final _oppPriceFocusNode = FocusNode();
  final GlobalKey _oppVerdictKey = GlobalKey();
  bool _showOnlineShippingOptions = false;
  int _arrivalDays = 0;
  bool _isEvaluatingOpp = false;
  OpportunityAIResult? _opportunityResult;
  bool _savingOppInventory = false;
  bool _creatingOppVault = false;
  String? _oppProductDraftId;
  DateTime? _oppProductDraftDate;

  // --- Estado Tab 1: Calculadora Mayorista Clásica ---
  final _productNameController = TextEditingController(text: 'Fardo Parkas Térmicas');
  final _totalCostController = TextEditingController(text: '3500');
  final _unitsController = TextEditingController(text: '100');
  final _notesController = TextEditingController();
  bool _isLoadingClassic = false;
  PricingAIResult? _analysisResult;
  bool _savingInventory = false;
  String? _productDraftId;
  DateTime? _productDraftDate;

  final List<String> _productSuggestions = [
    'Fardo Parkas Térmicas',
    'Caja Medias de Alpaca',
    'Lote Poleras de Algodón',
    'Docenas de Zapatillas',
    'Paquetes Ropa Infantil',
  ];

  final List<int> _arrivalOptions = [0, 7, 15, 30, 45];

  @override
  void dispose() {
    _oppNameController.dispose();
    _oppNoteController.dispose();
    _oppPriceController.dispose();
    _oppUnitsController.dispose();
    _oppShippingController.dispose();
    _oppPriceFocusNode.dispose();
    _productNameController.dispose();
    _totalCostController.dispose();
    _unitsController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _evaluateOpportunityWithAI() async {
    final name = _oppNameController.text.trim();
    final note = _oppNoteController.text.trim();
    final hasImage = _selectedImageBytes != null;

    if (!hasImage && name.isEmpty && note.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sube una captura del producto o escribe qué producto viste para evaluarlo.'),
        ),
      );
      return;
    }

    final rawPrice = double.tryParse(_oppPriceController.text.replaceAll(',', '.'));
    final rawUnits = int.tryParse(_oppUnitsController.text.trim());
    final rawShipping = double.tryParse(_oppShippingController.text.replaceAll(',', '.')) ?? 0.0;

    final adsProv = Provider.of<AdsProvider>(context, listen: false);
    final granted = await adsProv.requestRewardedAd(
      context,
      onRewardGranted: () {},
    );
    if (!granted) return;

    setState(() => _isEvaluatingOpp = true);

    final imgB64 = hasImage ? base64Encode(_selectedImageBytes!) : null;
    final result = await PricingAIService.evaluateOpportunity(
      countryCode: _selectedCountry,
      productName: name,
      imageBase64: imgB64,
      imageMimeType: 'image/jpeg',
      purchaseCost: (rawPrice != null && rawPrice > 0) ? rawPrice : null,
      batchUnits: (rawUnits != null && rawUnits > 0) ? rawUnits : null,
      shippingOrExtraCost: _showOnlineShippingOptions ? rawShipping : 0.0,
      arrivalDays: _showOnlineShippingOptions ? _arrivalDays : 0,
      userNote: note,
    );

    if (!mounted) return;
    setState(() {
      _opportunityResult = result;
      _isEvaluatingOpp = false;
      _oppProductDraftId = null;
      _oppProductDraftDate = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _oppVerdictKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _switchToEnterPriceFromDiscovery() {
    final res = _opportunityResult;
    if (res == null) return;
    setState(() {
      if (_oppNameController.text.trim().isEmpty) {
        _oppNameController.text = res.detectedProductName;
      }
      _oppUnitsController.text = res.suggestedTestUnits.toString();
    });
    _oppPriceFocusNode.requestFocus();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Ingresa el precio que conseguiste para "${res.detectedProductName}" y presiona Evaluar.',
        ),
      ),
    );
  }

  Future<void> _saveOpportunityToInventory() async {
    final res = _opportunityResult;
    if (res == null || !res.isWithPrice || _savingOppInventory) return;

    final inventoryProv = Provider.of<InventoryProvider>(context, listen: false);
    _savingOppInventory = true;
    try {
      await inventoryProv.addProductBatch(
        productId: _oppProductDraftId ??= FinanceApiService.newId('prod'),
        createdAt: _oppProductDraftDate ??= DateTime.now(),
        name: res.detectedProductName,
        batchPackageType: 'lote',
        batchQuantity: res.batchUnits ?? (int.tryParse(_oppUnitsController.text) ?? 12),
        totalPurchaseCost: res.landedTotalCost ?? 100.0,
        salePriceUnit: res.suggestedUnitPrice!,
        salePriceHalfDozen: res.suggestedHalfDozenPrice ?? (res.suggestedUnitPrice! * 5.5),
        salePriceDozen: res.suggestedDozenPrice ?? (res.suggestedUnitPrice! * 10.5),
      );
      _oppProductDraftId = null;
      _oppProductDraftDate = null;
    } on FinanceSyncException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
      }
      return;
    } finally {
      _savingOppInventory = false;
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF10B981),
        content: Text('¡Lote "${res.detectedProductName}" guardado en tu Inventario!'),
      ),
    );
  }

  Future<void> _createVaultForOpportunity() async {
    final res = _opportunityResult;
    if (res == null || !res.isWithPrice || _creatingOppVault) return;

    final accountsProv = Provider.of<AccountsProvider>(context, listen: false);
    final target = res.landedTotalCost ?? 0.0;
    if (target <= 0) return;

    _creatingOppVault = true;
    try {
      await accountsProv.addAccount(
        name: 'Lote ${res.detectedProductName}',
        type: AccountType.savingsVault,
        initialBalance: 0.0,
        currency: _selectedCountry == 'BO' ? 'BOB' : 'ARS',
        isSavingsVault: true,
        targetAmount: target,
        colorHex: '#10B981',
      );
    } on FinanceSyncException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
      }
      return;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Inicia sesión para crear una Bóveda sincronizada.')),
        );
      }
      return;
    } finally {
      _creatingOppVault = false;
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF3366D6),
        content: Text(
          '¡Bóveda creada con meta de ${target.toStringAsFixed(2)} ${res.currencySymbol} para "${res.detectedProductName}"!',
        ),
      ),
    );
  }

  // --- Métodos Tab 1: Calculadora Clásica ---
  Future<void> _analyzeClassicWithAI() async {
    final cost = double.tryParse(_totalCostController.text.replaceAll(',', '.')) ?? 0.0;
    final units = int.tryParse(_unitsController.text) ?? 0;
    final name = _productNameController.text.trim();

    if (cost <= 0 || units <= 0 || name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor completa el nombre, costo y piezas del lote.')),
      );
      return;
    }

    final adsProv = Provider.of<AdsProvider>(context, listen: false);
    final granted = await adsProv.requestRewardedAd(
      context,
      onRewardGranted: () {},
    );
    if (!granted) return;

    setState(() => _isLoadingClassic = true);

    final result = await PricingAIService.evaluateAndRecommendPricing(
      productName: name,
      totalPurchaseCost: cost,
      batchUnits: units,
      countryCode: _selectedCountry,
      extraNotes: _notesController.text,
    );

    if (!mounted) return;
    setState(() {
      _analysisResult = result;
      _isLoadingClassic = false;
      _productDraftId = null;
      _productDraftDate = null;
    });
  }

  Future<void> _saveClassicToInventory() async {
    if (_analysisResult == null || _savingInventory) return;

    final inventoryProv = Provider.of<InventoryProvider>(context, listen: false);
    final res = _analysisResult!;

    _savingInventory = true;
    try {
      await inventoryProv.addProductBatch(
        productId: _productDraftId ??= FinanceApiService.newId('prod'),
        createdAt: _productDraftDate ??= DateTime.now(),
        name: res.productName,
        batchPackageType: 'fardo',
        batchQuantity: int.tryParse(_unitsController.text) ?? 50,
        totalPurchaseCost: double.tryParse(_totalCostController.text.replaceAll(',', '.')) ?? 1000.0,
        salePriceUnit: res.suggestedUnitPrice,
        salePriceHalfDozen: res.suggestedHalfDozenPrice,
        salePriceDozen: res.suggestedDozenPrice,
      );
      _productDraftId = null;
      _productDraftDate = null;
    } on FinanceSyncException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
      }
      return;
    } finally {
      _savingInventory = false;
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF10B981),
        content: Text('¡Precios recomendados de "${res.productName}" guardados en tu Inventario!'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final primaryColor = Theme.of(context).primaryColor;
    final curr = _selectedCountry == 'BO' ? 'Bs' : '\$';

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          color: tokens.scaffoldBg,
          gradient: tokens.backgroundGradient,
        ),
        child: SafeArea(
          child: CustomScrollView(
            slivers: [
              // Encabezado
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Asistente IA de Precios',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: tokens.textPrimary,
                              ),
                            ),
                            Text(
                              'Evalúa si un producto tiene salida, su temporada y reventa',
                              style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.auto_awesome, size: 14, color: Colors.amber),
                            SizedBox(width: 4),
                            Text(
                              'IA Visión',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.amber),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Selector de Mercado / País
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    decoration: BoxDecoration(
                      color: tokens.cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: tokens.isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.public, color: Color(0xFF3366D6), size: 20),
                        const SizedBox(width: 10),
                        Text(
                          'Mercado económico:',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tokens.textPrimary),
                        ),
                        const Spacer(),
                        DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _selectedCountry,
                            dropdownColor: tokens.cardBg,
                            items: const [
                              DropdownMenuItem(value: 'BO', child: Text('Bolivia (Bs BOB)')),
                              DropdownMenuItem(value: 'AR', child: Text('Argentina (\$ ARS)')),
                            ],
                            onChanged: (val) {
                              if (val != null) setState(() => _selectedCountry = val);
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Selector de Pestaña (Evaluador Híbrido Foto/Web vs Calculadora Rápida de Feria)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: tokens.cardBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: tokens.isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _ModeTabButton(
                            label: 'Evaluador Foto / Web',
                            icon: Icons.document_scanner_outlined,
                            selected: _activeTab == 0,
                            onTap: () => setState(() => _activeTab = 0),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: _ModeTabButton(
                            label: 'Lote Rápido Feria',
                            icon: Icons.calculate_outlined,
                            selected: _activeTab == 1,
                            onTap: () => setState(() => _activeTab = 1),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              if (_activeTab == 0) ...[
                // --- FORMULARIO DEL EVALUADOR INTELIGENTE HÍBRIDO ---
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                    child: Container(
                      padding: const EdgeInsets.all(18),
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
                          OpportunityImagePickerCard(
                            imageBytes: _selectedImageBytes,
                            onImageSelected: (bytes) => setState(() => _selectedImageBytes = bytes),
                          ),
                          const SizedBox(height: 16),

                          LayoutBuilder(
                            builder: (context, constraints) {
                              final fill = tokens.isDark
                                  ? Colors.white.withValues(alpha: 0.05)
                                  : Colors.black.withValues(alpha: 0.03);
                              final nameField = TextFormField(
                                controller: _oppNameController,
                                decoration: InputDecoration(
                                  labelText: 'Producto (opcional con foto)',
                                  hintText: 'Ej: Audífono, Termo...',
                                  prefixIcon: const Icon(Icons.shopping_bag_outlined, size: 18),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                                  filled: true,
                                  fillColor: fill,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              );
                              final noteField = TextFormField(
                                controller: _oppNoteController,
                                maxLength: 300,
                                decoration: InputDecoration(
                                  counterText: '',
                                  labelText: 'Nota o dato (opcional)',
                                  hintText: 'Ej: Vi en TikTok / 180 Bs doc.',
                                  prefixIcon: const Icon(Icons.mic_none_rounded, size: 18),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                                  filled: true,
                                  fillColor: fill,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              );

                              if (constraints.maxWidth >= 520) {
                                return Row(
                                  children: [
                                    Expanded(child: nameField),
                                    const SizedBox(width: 12),
                                    Expanded(child: noteField),
                                  ],
                                );
                              }
                              return Column(
                                children: [
                                  nameField,
                                  const SizedBox(height: 12),
                                  noteField,
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 12),

                          // Precio Opcional + Unidades
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: tokens.isDark ? Colors.white.withValues(alpha: 0.03) : Colors.black.withValues(alpha: 0.02),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.sell_outlined, size: 15, color: Color(0xFF10B981)),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        '¿Tienes el precio? (Déjalo vacío si solo quieres saber si sale)',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: tokens.textPrimary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: _oppPriceController,
                                        focusNode: _oppPriceFocusNode,
                                        keyboardType: TextInputType.number,
                                        decoration: InputDecoration(
                                          labelText: 'Costo total ($curr)',
                                          hintText: 'Vacío = Sin precio',
                                          filled: true,
                                          fillColor: tokens.cardBg,
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(11),
                                            borderSide: BorderSide.none,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    SizedBox(
                                      width: 115,
                                      child: TextFormField(
                                        controller: _oppUnitsController,
                                        keyboardType: TextInputType.number,
                                        decoration: InputDecoration(
                                          labelText: 'Unidades',
                                          suffixText: 'u.',
                                          filled: true,
                                          fillColor: tokens.cardBg,
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(11),
                                            borderSide: BorderSide.none,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Acordeón Envío / Compra por Internet
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => setState(() => _showOnlineShippingOptions = !_showOnlineShippingOptions),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                              child: Row(
                                children: [
                                  const Icon(Icons.local_shipping_outlined, size: 17, color: Color(0xFF3366D6)),
                                  const SizedBox(width: 8),
                                    const Expanded(
                                      child: Text(
                                        '¿Es pedido por internet / importación? (Envío y llegada)',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF3366D6),
                                        ),
                                      ),
                                    ),
                                  Icon(
                                    _showOnlineShippingOptions
                                        ? Icons.keyboard_arrow_up_rounded
                                        : Icons.keyboard_arrow_down_rounded,
                                    color: const Color(0xFF3366D6),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (_showOnlineShippingOptions) ...[
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _oppShippingController,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: 'Costo estimado de envío / courier ($curr)',
                                hintText: '0',
                                prefixIcon: const Icon(Icons.flight_land_rounded, size: 18),
                                filled: true,
                                fillColor: tokens.isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.03),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              '¿En cuántos días te llegaría la mercadería?',
                              style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              children: _arrivalOptions.map((days) {
                                final selected = _arrivalDays == days;
                                return ChoiceChip(
                                  label: Text(
                                    days == 0 ? 'Ya disponible' : '$days días',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: selected ? Colors.white : tokens.textPrimary,
                                    ),
                                  ),
                                  selected: selected,
                                  selectedColor: const Color(0xFF3366D6),
                                  onSelected: (_) => setState(() => _arrivalDays = days),
                                );
                              }).toList(),
                            ),
                          ],
                          const SizedBox(height: 16),

                          ElevatedButton.icon(
                            onPressed: _isEvaluatingOpp ? null : _evaluateOpportunityWithAI,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF10B981),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              minimumSize: const Size.fromHeight(48),
                            ),
                            icon: _isEvaluatingOpp
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                  )
                                : const Icon(Icons.auto_awesome, color: Colors.white, size: 18),
                            label: Text(
                              _isEvaluatingOpp
                                  ? 'Analizando salida y temporada...'
                                  : 'Analizar Producto y Salida con IA',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                if (_opportunityResult != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                      child: OpportunityVerdictSection(
                        key: _oppVerdictKey,
                        result: _opportunityResult!,
                        onSaveToInventory: _saveOpportunityToInventory,
                        onCreateSavingsVault: _createVaultForOpportunity,
                        onSwitchToEnterPrice: _switchToEnterPriceFromDiscovery,
                      ),
                    ),
                  ),
              ],

              if (_activeTab == 1) ...[
                // --- CALCULADORA MAYORISTA CLÁSICA DE FERIA (CU-6.1 & CU-6.2) ---
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                    child: Container(
                      padding: const EdgeInsets.all(18),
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
                              const Icon(Icons.fact_check_outlined, size: 18, color: Color(0xFF3366D6)),
                              const SizedBox(width: 8),
                              Text(
                                'Evaluador Rápido de Lote Mayorista',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: tokens.textPrimary),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Producto que piensas comprar en la feria o mercado',
                            style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _productNameController,
                            decoration: InputDecoration(
                              hintText: 'Ej: Fardo de Parkas Térmicas',
                              prefixIcon: const Icon(Icons.shopping_bag_outlined, size: 18),
                              filled: true,
                              fillColor: tokens.isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.03),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 28,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _productSuggestions.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 6),
                              itemBuilder: (_, idx) => ActionChip(
                                label: Text(_productSuggestions[idx], style: const TextStyle(fontSize: 10)),
                                padding: EdgeInsets.zero,
                                onPressed: () => setState(() => _productNameController.text = _productSuggestions[idx]),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Costo del Lote ($curr)', style: TextStyle(fontSize: 12, color: tokens.textSecondary)),
                                    const SizedBox(height: 6),
                                    TextFormField(
                                      controller: _totalCostController,
                                      keyboardType: TextInputType.number,
                                      decoration: InputDecoration(
                                        prefixText: '$curr  ',
                                        filled: true,
                                        fillColor: tokens.isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.03),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(12),
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Piezas en el lote', style: TextStyle(fontSize: 12, color: tokens.textSecondary)),
                                    const SizedBox(height: 6),
                                    TextFormField(
                                      controller: _unitsController,
                                      keyboardType: TextInputType.number,
                                      decoration: InputDecoration(
                                        suffixText: 'u.',
                                        filled: true,
                                        fillColor: tokens.isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.03),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(12),
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          ElevatedButton.icon(
                            onPressed: _isLoadingClassic ? null : _analyzeClassicWithAI,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF10B981),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              minimumSize: const Size.fromHeight(48),
                            ),
                            icon: _isLoadingClassic
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                  )
                                : const Icon(Icons.auto_awesome, color: Colors.white, size: 18),
                            label: Text(
                              _isLoadingClassic ? 'Analizando con IA...' : '¿Me Conviene Comprar? Evaluar con IA',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                if (_analysisResult != null) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.verified_rounded, color: Color(0xFF10B981), size: 20),
                                    SizedBox(width: 8),
                                    Text(
                                      'Veredicto IA: Compra Favorable',
                                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF10B981)),
                                    ),
                                  ],
                                ),
                                Text(
                                  'Costo Unitario: ${_analysisResult!.unitCost.toStringAsFixed(2)} $curr',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: tokens.textPrimary),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _analysisResult!.advice,
                              style: TextStyle(fontSize: 12, height: 1.4, color: tokens.textPrimary),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: tokens.cardBg,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.tips_and_updates_outlined, color: Colors.amber, size: 16),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _analysisResult!.localTip,
                                      style: TextStyle(fontSize: 11, color: tokens.textSecondary),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                      child: Container(
                        padding: const EdgeInsets.all(18),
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
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.price_check_rounded, color: primaryColor, size: 20),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Precios Sugeridos por Escala',
                                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: tokens.textPrimary),
                                    ),
                                  ],
                                ),
                                TextButton.icon(
                                  onPressed: _saveClassicToInventory,
                                  icon: const Icon(Icons.save_outlined, size: 14),
                                  label: const Text('Guardar', style: TextStyle(fontSize: 11)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _PricingCardRow(
                              title: 'Venta al Detalle (x1)',
                              price: '${_analysisResult!.suggestedUnitPrice.toStringAsFixed(2)} $curr',
                              cost: '${_analysisResult!.unitCost.toStringAsFixed(2)} $curr',
                              margin: '${_analysisResult!.unitMarginPercent.toStringAsFixed(0)}% ganancia',
                              strategy: 'Consumidor final. Maximiza el rendimiento por cada prenda vendida.',
                              color: const Color(0xFF10B981),
                            ),
                            const SizedBox(height: 10),
                            _PricingCardRow(
                              title: 'Media Docena (x6)',
                              price: '${_analysisResult!.suggestedHalfDozenPrice.toStringAsFixed(2)} $curr',
                              cost: '${_analysisResult!.halfDozenCost.toStringAsFixed(2)} $curr',
                              margin: '${_analysisResult!.halfDozenMarginPercent.toStringAsFixed(0)}% ganancia',
                              strategy: 'Compras familiares o revendedores pequeños de barrio.',
                              color: const Color(0xFF3366D6),
                            ),
                            const SizedBox(height: 10),
                            _PricingCardRow(
                              title: 'Por Docena (x12)',
                              price: '${_analysisResult!.suggestedDozenPrice.toStringAsFixed(2)} $curr',
                              cost: '${_analysisResult!.dozenCost.toStringAsFixed(2)} $curr',
                              margin: '${_analysisResult!.dozenMarginPercent.toStringAsFixed(0)}% ganancia',
                              strategy: 'Liquidación mayorista rápida para recuperar el capital en pocos días.',
                              color: const Color(0xFF8B5CF6),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],

              const SliverToBoxAdapter(child: SizedBox(height: 80)),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const AdBannerWidget(),
    );
  }
}

class _ModeTabButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    const accent = Color(0xFF3366D6);
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: selected ? Colors.white : tokens.textSecondary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: selected ? Colors.white : tokens.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PricingCardRow extends StatelessWidget {
  final String title;
  final String price;
  final String cost;
  final String margin;
  final String strategy;
  final Color color;

  const _PricingCardRow({
    required this.title,
    required this.price,
    required this.cost,
    required this.margin,
    required this.strategy,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tokens.textPrimary)),
              Text(price, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Costo base: $cost', style: TextStyle(fontSize: 11, color: tokens.textSecondary)),
              Text(margin, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color)),
            ],
          ),
          const SizedBox(height: 4),
          Text(strategy, style: TextStyle(fontSize: 10, color: tokens.textSecondary.withValues(alpha: 0.85))),
        ],
      ),
    );
  }
}
