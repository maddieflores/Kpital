import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/services/biometric_service.dart';
import '../../core/widgets/kpital_logo.dart';
import '../../main.dart';
import 'providers/auth_provider.dart';

enum _RecoveryStep { requestCode, verifyCode, newPassword }

/// Pantalla de recuperación de contraseña en 3 pasos:
/// 1. Solicitar código (por correo o WhatsApp usando correo, usuario o celular)
/// 2. Verificar el código de 6 dígitos
/// 3. Crear y guardar la nueva contraseña
class ForgotPasswordScreen extends StatefulWidget {
  final String initialIdentifier;

  const ForgotPasswordScreen({
    super.key,
    this.initialIdentifier = '',
  });

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _CountryDialCode {
  final String flag;
  final String name;
  final String dialCode;

  const _CountryDialCode(this.flag, this.name, this.dialCode);
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  static const _primaryPurple = Color(0xFF8261B8);
  // Cambiar a true cuando se configure Meta WhatsApp Cloud API en Render (ej. al publicar en Play Store).
  static const bool _enableWhatsAppRecovery = false;
  static const List<_CountryDialCode> _countryCodes = [
    _CountryDialCode('🇧🇴', 'Bolivia', '+591'),
    _CountryDialCode('🇦🇷', 'Argentina', '+54'),
    _CountryDialCode('🇵🇪', 'Perú', '+51'),
    _CountryDialCode('🇨🇱', 'Chile', '+56'),
    _CountryDialCode('🇨🇴', 'Colombia', '+57'),
    _CountryDialCode('🇲🇽', 'México', '+52'),
    _CountryDialCode('🇪🇨', 'Ecuador', '+593'),
    _CountryDialCode('🇵🇾', 'Paraguay', '+595'),
    _CountryDialCode('🇺🇾', 'Uruguay', '+598'),
    _CountryDialCode('🇪🇸', 'España', '+34'),
    _CountryDialCode('🇺🇸', 'EE.UU.', '+1'),
  ];

  late final TextEditingController _identifierController;
  final _phoneController = TextEditingController();
  final _codeController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  _RecoveryStep _step = _RecoveryStep.requestCode;
  bool _isLoading = false;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;
  String _channel = 'email'; // 'email' | 'whatsapp'
  String _selectedDialCode = '+591';
  int _resendCooldown = 0;
  Timer? _cooldownTimer;
  String? _statusBannerText;

  String get _activeIdentifier {
    if (_channel == 'whatsapp') {
      final digits = _phoneController.text.replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.isEmpty) return '';
      return '$_selectedDialCode$digits';
    }
    return _identifierController.text.trim();
  }

  @override
  void initState() {
    super.initState();
    _identifierController = TextEditingController(text: widget.initialIdentifier);
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _identifierController.dispose();
    _phoneController.dispose();
    _codeController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _startCooldown([int seconds = 45]) {
    _cooldownTimer?.cancel();
    setState(() => _resendCooldown = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldown <= 1) {
        timer.cancel();
        setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown--);
      }
    });
  }

  void _handleBack() {
    if (_isLoading) return;
    if (_step == _RecoveryStep.newPassword) {
      setState(() => _step = _RecoveryStep.verifyCode);
    } else if (_step == _RecoveryStep.verifyCode) {
      setState(() => _step = _RecoveryStep.requestCode);
    } else {
      Navigator.maybePop(context);
    }
  }

  Future<void> _sendCode() async {
    final identifier = _activeIdentifier;
    if (_channel == 'whatsapp') {
      final phoneDigits = _phoneController.text.replaceAll(RegExp(r'[^0-9]'), '');
      if (phoneDigits.length < 7) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ingresa un número de celular válido (solo números).'),
            backgroundColor: _primaryPurple,
          ),
        );
        return;
      }
    } else if (identifier.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ingresa el correo, usuario o celular de tu cuenta.'),
          backgroundColor: _primaryPurple,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    final authProvider = context.read<AuthProvider>();
    final message = await authProvider.requestPasswordReset(
      identifier: identifier,
      channel: _channel,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (message == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            authProvider.errorMessage ?? 'No se pudo solicitar el código de recuperación.',
          ),
        ),
      );
      return;
    }

    setState(() {
      _step = _RecoveryStep.verifyCode;
      _statusBannerText = message;
    });
    _startCooldown(45);
  }

  Future<void> _verifyCode() async {
    final identifier = _activeIdentifier;
    final code = _codeController.text.trim();

    if (identifier.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _channel == 'whatsapp'
                ? 'Primero ingresa tu número de celular registrado.'
                : 'Primero ingresa tu correo, usuario o celular registrado.',
          ),
        ),
      );
      setState(() => _step = _RecoveryStep.requestCode);
      return;
    }
    if (code.length != 6 || int.tryParse(code) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _channel == 'whatsapp'
                ? 'Ingresa el código numérico de 6 dígitos que llegó a tu WhatsApp.'
                : 'Ingresa el código numérico de 6 dígitos que llegó a tu correo.',
          ),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    final authProvider = context.read<AuthProvider>();
    final verified = await authProvider.verifyPasswordResetCode(
      identifier: identifier,
      code: code,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (!verified) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            authProvider.errorMessage ?? 'El código es incorrecto o ha expirado.',
          ),
        ),
      );
      return;
    }

    setState(() => _step = _RecoveryStep.newPassword);
  }

  Future<void> _submitReset() async {
    final identifier = _activeIdentifier;
    final code = _codeController.text.trim();
    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (newPassword.length < 12) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('La nueva contraseña debe tener al menos 12 caracteres.')),
      );
      return;
    }
    if (newPassword != confirmPassword) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Las contraseñas no coinciden. Verifícalas.')),
      );
      return;
    }

    setState(() => _isLoading = true);
    final authProvider = context.read<AuthProvider>();
    final success = await authProvider.confirmPasswordReset(
      identifier: identifier,
      code: code,
      newPassword: newPassword,
      rememberMe: true,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(authProvider.errorMessage ?? 'No se pudo restablecer la contraseña.'),
        ),
      );
      return;
    }

    if (BiometricAuthService.isPlatformSupported) {
      await BiometricAuthService.saveBiometricCredentials(
        identifier: identifier,
        password: newPassword,
      );
    }

    if (!mounted) return;
    final name = authProvider.currentUser.fullName;
    final isOwner = authProvider.isOwner;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: _primaryPurple,
        content: Row(
          children: [
            Icon(
              isOwner ? Icons.workspace_premium : Icons.check_circle_outline,
              color: isOwner ? Colors.amber : Colors.white,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                isOwner
                    ? '¡Contraseña actualizada! Bienvenida, $name (Owner).'
                    : '¡Contraseña actualizada! Bienvenido/a, $name.',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      (route) => false,
    );
  }

  InputDecoration _inputDecoration({
    required String hintText,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(color: Color(0xFFB0A9BB)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      filled: true,
      fillColor: const Color(0xFFFAFAFC),
      counterText: '',
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFE5E0EC)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFE5E0EC)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: _primaryPurple, width: 1.8),
      ),
      suffixIcon: suffixIcon,
    );
  }

  Widget _buildStepIndicator() {
    final currentIndex = _step.index;
    const labels = ['Cuenta', 'Código', 'Contraseña'];
    return Row(
      children: List.generate(labels.length, (i) {
        final isActive = i == currentIndex;
        final isDone = i < currentIndex;
        return Expanded(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      height: 4,
                      decoration: BoxDecoration(
                        color: (isActive || isDone)
                            ? _primaryPurple
                            : const Color(0xFFE9E4F0),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${i + 1}. ${labels[i]}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                        color: isActive
                            ? _primaryPurple
                            : (isDone ? const Color(0xFF4A4458) : const Color(0xFF9C94A8)),
                      ),
                    ),
                  ],
                ),
              ),
              if (i < labels.length - 1) const SizedBox(width: 8),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildPrimaryButton({
    required String label,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: _primaryPurple,
          foregroundColor: Colors.white,
          elevation: 3,
          shadowColor: _primaryPurple.withValues(alpha: 0.35),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
        child: _isLoading
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
              )
            : Text(
                label,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
      ),
    );
  }

  Widget _buildStep1RequestCode() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Recuperar contraseña',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            color: Color(0xFF1E1A29),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          _enableWhatsAppRecovery
              ? 'Escribe tu correo electrónico, usuario o número celular registrado y elige por dónde recibir tu código de 6 dígitos.'
              : 'Escribe tu correo electrónico, usuario o número celular registrado y te enviaremos un código de 6 dígitos a tu correo.',
          style: TextStyle(
            fontSize: 14,
            height: 1.4,
            color: Color(0xFF6E6879),
          ),
        ),
        const SizedBox(height: 24),
        if (_enableWhatsAppRecovery) ...[
          const Text(
            '¿Dónde quieres recibir el código?',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E1A29),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.email_outlined, size: 18),
                      SizedBox(width: 6),
                      Text('Correo'),
                    ],
                  ),
                  selected: _channel == 'email',
                  selectedColor: const Color(0xFFEDE5F8),
                  checkmarkColor: _primaryPurple,
                  labelStyle: TextStyle(
                    color: _channel == 'email' ? _primaryPurple : const Color(0xFF4A4458),
                    fontWeight: FontWeight.w600,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: _channel == 'email' ? _primaryPurple : const Color(0xFFE5E0EC),
                    ),
                  ),
                  onSelected: _isLoading ? null : (_) => setState(() => _channel = 'email'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ChoiceChip(
                  label: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.chat_outlined, size: 18),
                      SizedBox(width: 6),
                      Text('WhatsApp'),
                    ],
                  ),
                  selected: _channel == 'whatsapp',
                  selectedColor: const Color(0xFFEDE5F8),
                  checkmarkColor: _primaryPurple,
                  labelStyle: TextStyle(
                    color: _channel == 'whatsapp' ? _primaryPurple : const Color(0xFF4A4458),
                    fontWeight: FontWeight.w600,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: _channel == 'whatsapp' ? _primaryPurple : const Color(0xFFE5E0EC),
                    ),
                  ),
                  onSelected: _isLoading ? null : (_) => setState(() => _channel = 'whatsapp'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
        ],
        Text(
          _channel == 'whatsapp'
              ? 'Número de celular registrado'
              : 'Correo, usuario o celular registrado',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1E1A29),
          ),
        ),
        const SizedBox(height: 8),
        if (_channel == 'whatsapp')
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 54,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFAFAFC),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE5E0EC)),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedDialCode,
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: Color(0xFF6E6879),
                      size: 20,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1E1A29),
                    ),
                    selectedItemBuilder: (context) => _countryCodes
                        .map(
                          (c) => Center(
                            child: Text('${c.flag} ${c.dialCode}'),
                          ),
                        )
                        .toList(),
                    items: _countryCodes
                        .map(
                          (c) => DropdownMenuItem<String>(
                            value: c.dialCode,
                            child: Text('${c.flag} ${c.name} (${c.dialCode})'),
                          ),
                        )
                        .toList(),
                    onChanged: _isLoading
                        ? null
                        : (val) {
                            if (val != null) {
                              setState(() => _selectedDialCode = val);
                            }
                          },
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _phoneController,
                  enabled: !_isLoading,
                  keyboardType: TextInputType.number,
                  maxLength: 12,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: _inputDecoration(hintText: 'Ej: 71234567'),
                ),
              ),
            ],
          )
        else
          TextField(
            controller: _identifierController,
            enabled: !_isLoading,
            keyboardType: TextInputType.emailAddress,
            decoration: _inputDecoration(hintText: 'ejemplo@correo.com o 71234567'),
          ),
        const SizedBox(height: 24),
        _buildPrimaryButton(
          label: _channel == 'whatsapp'
              ? 'Enviar código por WhatsApp'
              : 'Enviar código al correo',
          onPressed: _isLoading ? null : _sendCode,
        ),
        const SizedBox(height: 16),
        Center(
          child: TextButton(
            onPressed: _isLoading
                ? null
                : () {
                    if (_activeIdentifier.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            _channel == 'whatsapp'
                                ? 'Escribe primero tu número de celular.'
                                : 'Escribe primero tu correo, usuario o celular.',
                          ),
                          backgroundColor: _primaryPurple,
                        ),
                      );
                      return;
                    }
                    setState(() {
                      _step = _RecoveryStep.verifyCode;
                      _statusBannerText = null;
                    });
                  },
            child: const Text(
              'Ya tengo un código de 6 dígitos',
              style: TextStyle(
                color: _primaryPurple,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStep2VerifyCode() {
    final identifier = _activeIdentifier;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Verifica tu código',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            color: Color(0xFF1E1A29),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _channel == 'whatsapp'
              ? 'Revisa tus mensajes de WhatsApp e introduce el código de 6 dígitos.'
              : 'Revisa tu bandeja de entrada (y Spam) e introduce el código de 6 dígitos.',
          style: const TextStyle(
            fontSize: 14,
            height: 1.4,
            color: Color(0xFF6E6879),
          ),
        ),
        const SizedBox(height: 20),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFF5F0FC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2D4F4)),
          ),
          child: Row(
            children: [
              Icon(
                _channel == 'whatsapp'
                    ? Icons.chat_outlined
                    : Icons.mark_email_read_outlined,
                color: _primaryPurple,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      identifier,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF2B2240),
                      ),
                    ),
                    if (_statusBannerText != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        _statusBannerText!,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: Color(0xFF5A4E72),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              TextButton(
                onPressed: _isLoading
                    ? null
                    : () => setState(() => _step = _RecoveryStep.requestCode),
                child: const Text(
                  'Cambiar',
                  style: TextStyle(
                    color: _primaryPurple,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'Código de verificación (6 dígitos)',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1E1A29),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _codeController,
          enabled: !_isLoading,
          autofocus: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textAlign: TextAlign.center,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: 10,
            color: Color(0xFF1E1A29),
          ),
          decoration: _inputDecoration(hintText: '000000'),
          onSubmitted: (_) {
            if (!_isLoading) _verifyCode();
          },
        ),
        const SizedBox(height: 24),
        _buildPrimaryButton(
          label: 'Verificar código',
          onPressed: _isLoading ? null : _verifyCode,
        ),
        const SizedBox(height: 14),
        Center(
          child: TextButton(
            onPressed: (_isLoading || _resendCooldown > 0) ? null : _sendCode,
            child: Text(
              _resendCooldown > 0
                  ? 'Reenviar código en ${_resendCooldown}s'
                  : '¿No te llegó? Reenviar código',
              style: TextStyle(
                color: _resendCooldown > 0 ? Colors.grey.shade500 : _primaryPurple,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStep3NewPassword() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFFEAF7EE),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFB7E4C7)),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.verified_rounded, size: 16, color: Color(0xFF2D6A4F)),
              SizedBox(width: 6),
              Text(
                'Código verificado',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF2D6A4F),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Crea tu nueva contraseña',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            color: Color(0xFF1E1A29),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Elige una contraseña segura de al menos 12 caracteres para proteger tu cuenta.',
          style: TextStyle(
            fontSize: 14,
            height: 1.4,
            color: Color(0xFF6E6879),
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'Nueva contraseña',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1E1A29),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _newPasswordController,
          enabled: !_isLoading,
          autofocus: true,
          obscureText: _obscureNewPassword,
          decoration: _inputDecoration(
            hintText: 'Mínimo 12 caracteres',
            suffixIcon: IconButton(
              icon: Icon(
                _obscureNewPassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: _primaryPurple,
              ),
              onPressed: () => setState(() => _obscureNewPassword = !_obscureNewPassword),
            ),
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Confirmar nueva contraseña',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1E1A29),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _confirmPasswordController,
          enabled: !_isLoading,
          obscureText: _obscureConfirmPassword,
          decoration: _inputDecoration(
            hintText: 'Repite tu nueva contraseña',
            suffixIcon: IconButton(
              icon: Icon(
                _obscureConfirmPassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: _primaryPurple,
              ),
              onPressed: () =>
                  setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
            ),
          ),
          onSubmitted: (_) {
            if (!_isLoading) _submitReset();
          },
        ),
        const SizedBox(height: 24),
        _buildPrimaryButton(
          label: 'Guardar contraseña y entrar',
          onPressed: _isLoading ? null : _submitReset,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == _RecoveryStep.requestCode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: KpitalAppBar(
          showBackButton: true,
          showWordmark: true,
          onBack: _handleBack,
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),
                    _buildStepIndicator(),
                    const SizedBox(height: 24),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: KeyedSubtree(
                        key: ValueKey(_step),
                        child: switch (_step) {
                          _RecoveryStep.requestCode => _buildStep1RequestCode(),
                          _RecoveryStep.verifyCode => _buildStep2VerifyCode(),
                          _RecoveryStep.newPassword => _buildStep3NewPassword(),
                        },
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
