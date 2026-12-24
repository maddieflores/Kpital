import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/services/finance_api_service.dart';
import '../models/product.dart';
import '../providers/inventory_provider.dart';

class EditProductScalesSheet extends StatefulWidget {
  final ProductModel product;
  const EditProductScalesSheet({super.key, required this.product});

  static Future<void> show(BuildContext context, ProductModel product) => showModalBottomSheet(
        context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
        builder: (_) => EditProductScalesSheet(product: product),
      );

  @override
  State<EditProductScalesSheet> createState() => _EditProductScalesSheetState();
}

class _EditProductScalesSheetState extends State<EditProductScalesSheet> {
  late final TextEditingController _unit;
  late final TextEditingController _quarter;
  late final TextEditingController _half;
  late final TextEditingController _dozen;
  late final List<_CustomScaleDraft> _custom;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _unit = TextEditingController(text: widget.product.salePriceUnit.toStringAsFixed(2));
    _quarter = TextEditingController(text: widget.product.salePriceQuarter.toStringAsFixed(2));
    _half = TextEditingController(text: widget.product.salePriceHalfDozen.toStringAsFixed(2));
    _dozen = TextEditingController(text: widget.product.salePriceDozen.toStringAsFixed(2));
    _custom = widget.product.customScales.map(_CustomScaleDraft.fromConfig).toList();
  }

  @override
  void dispose() {
    _unit.dispose(); _quarter.dispose(); _half.dispose(); _dozen.dispose();
    for (final item in _custom) item.dispose();
    super.dispose();
  }

  double _money(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '.')) ?? 0;

  Future<void> _save() async {
    final custom = <SaleScaleConfig>[];
    for (final draft in _custom) {
      final units = int.tryParse(draft.units.text) ?? 0;
      final price = _money(draft.price);
      if (draft.name.text.trim().isEmpty || units <= 0 || price < 0) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Completa correctamente las escalas personalizadas.')));
        return;
      }
      custom.add(SaleScaleConfig(id: draft.id, name: draft.name.text.trim(), units: units, price: price, enabled: draft.enabled));
    }
    if (_money(_unit) <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('El precio por unidad debe ser mayor a cero.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<InventoryProvider>().updateProductScales(productId: widget.product.id, salePriceUnit: _money(_unit), salePriceQuarter: _money(_quarter), salePriceHalfDozen: _money(_half), salePriceDozen: _money(_dozen), customScales: custom);
      if (mounted) Navigator.pop(context);
    } on FinanceSyncException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _priceField(String label, TextEditingController controller) => Expanded(child: TextField(controller: controller, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: label, prefixText: 'Bs ')));

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(20, 20, 20, bottom + 20),
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Editar escalas y precios', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)), IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close))]),
        const Text('Los cambios afectan precios futuros; no modifican stock, costos ni ventas históricas.'),
        const SizedBox(height: 16),
        Row(children: [_priceField('Unidad (x1)', _unit), const SizedBox(width: 8), _priceField('Cuarta (x3)', _quarter)]),
        const SizedBox(height: 12), Row(children: [_priceField('Media docena (x6)', _half), const SizedBox(width: 8), _priceField('Docena (x12)', _dozen)]),
        const SizedBox(height: 20),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Escalas personalizadas', style: TextStyle(fontWeight: FontWeight.bold)), TextButton.icon(onPressed: () => setState(() => _custom.add(_CustomScaleDraft.newDraft())), icon: const Icon(Icons.add), label: const Text('Agregar'))]),
        ..._custom.map((draft) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(children: [Expanded(child: TextField(controller: draft.name, decoration: const InputDecoration(labelText: 'Nombre'))), const SizedBox(width: 6), SizedBox(width: 70, child: TextField(controller: draft.units, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'U.'))), const SizedBox(width: 6), SizedBox(width: 100, child: TextField(controller: draft.price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Bs'))), Switch(value: draft.enabled, onChanged: (value) => setState(() => draft.enabled = value)), IconButton(onPressed: () => setState(() { draft.dispose(); _custom.remove(draft); }), icon: const Icon(Icons.delete_outline, color: Colors.redAccent))]))),
        const SizedBox(height: 12), FilledButton(onPressed: _saving ? null : _save, child: _saving ? const CircularProgressIndicator() : const Text('Guardar cambios')),
      ])),
    );
  }
}

class _CustomScaleDraft {
  final String id; final TextEditingController name, units, price; bool enabled;
  _CustomScaleDraft({required this.id, required this.name, required this.units, required this.price, this.enabled = true});
  factory _CustomScaleDraft.fromConfig(SaleScaleConfig c) => _CustomScaleDraft(id: c.id, name: TextEditingController(text: c.name), units: TextEditingController(text: '${c.units}'), price: TextEditingController(text: c.price.toStringAsFixed(2)), enabled: c.enabled);
  factory _CustomScaleDraft.newDraft() => _CustomScaleDraft(id: FinanceApiService.newId('scale'), name: TextEditingController(), units: TextEditingController(), price: TextEditingController());
  void dispose() { name.dispose(); units.dispose(); price.dispose(); }
}
