import 'package:flutter/material.dart';
import '../../../core/theme/app_design_tokens.dart';
import '../services/pricing_ai_service.dart';

class HybridFollowUpChips extends StatefulWidget {
  final List<FollowUpChip> chips;

  const HybridFollowUpChips({
    super.key,
    required this.chips,
  });

  @override
  State<HybridFollowUpChips> createState() => _HybridFollowUpChipsState();
}

class _HybridFollowUpChipsState extends State<HybridFollowUpChips> {
  String? _selectedId;

  @override
  void didUpdateWidget(covariant HybridFollowUpChips oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chips != widget.chips) {
      _selectedId = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.chips.isEmpty) return const SizedBox.shrink();

    final tokens = context.tokens;
    const accent = Color(0xFF3366D6);
    FollowUpChip? activeChip;
    for (final chip in widget.chips) {
      if (chip.id == _selectedId) {
        activeChip = chip;
        break;
      }
    }

    return Container(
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
              const Icon(Icons.forum_outlined, size: 18, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Preguntas Rápidas al Asesor IA',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Instantáneo',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF10B981),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Toca una duda frecuente para ver la recomendación táctica sin gastar otra consulta:',
            style: TextStyle(fontSize: 11, color: tokens.textSecondary),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: widget.chips.map((chip) {
              final isSelected = chip.id == _selectedId;
              return ChoiceChip(
                label: Text(
                  chip.question,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected ? Colors.white : tokens.textPrimary,
                  ),
                ),
                selected: isSelected,
                selectedColor: accent,
                backgroundColor: tokens.isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.04),
                onSelected: (_) {
                  setState(() {
                    _selectedId = isSelected ? null : chip.id;
                  });
                },
              );
            }).toList(),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: activeChip == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: accent.withValues(alpha: 0.28)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.auto_awesome, color: accent, size: 17),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              activeChip.answer,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.4,
                                color: tokens.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
