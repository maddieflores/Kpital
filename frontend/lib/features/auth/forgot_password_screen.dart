import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/services/biometric_service.dart';
import '../../core/widgets/kpital_logo.dart';
import '../../main.dart';
import 'providers/auth_provider.dart';

/// Pantalla de recuperación de contraseña por código enviado al correo registrado
class ForgotPasswordScreen extends StatefulWidget {
  final String initialIdentifier;

  const ForgotPasswordScreen({
    super.key,
    this.initialIdentifier = '',
  });

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  static const _primaryPurple = Color(0xFF8261B8);

  late final TextEditingController _identifierController;
  final _codeController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _codeSent = false;
  bool _isLoading = false;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;
  String _channel = 'email'; // 'email' | 'whatsapp'
  int _resendCooldown = 0;
  Timer? _cooldownTimer;
  String? _statusBannerText;

  @override
  void initState() {
    super.initState();
    _identifierController = TextEditingController(text: widget.initialIdentifier);
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _identifierController.dispose();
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

  Future<void> _sendCode() async {
    final identifier = _identifierController.text.trim();
    if (identifier.isEmpty) {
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
      _codeSent = true;
      _statusBannerText = message;
    });
    _startCooldown(45);
  }

  Future<void> _submitReset() async {
    final identifier = _identifierController.text.trim();
    final code = _codeController.text.trim();
    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (identifier.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa tu correo, usuario o celular registrado.')),
      );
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const KpitalAppBar(
        showBackButton: true,
        showWordmark: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              Text(
                _codeSent ? 'Ingresa tu código' : 'Recuperar contraseña',
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  color: Color(0xFF1E1A29),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _codeSent
                    ? (_channel == 'whatsapp'
                        ? 'Revisa tus mensajes de WhatsApp en el número celular registrado en tu cuenta.'
                        : 'Revisa la bandeja de entrada (y Spam) del correo con el que registraste tu cuenta.')
                    : 'Escribe tu correo electrónico, usuario o número celular registrado y elige por dónde recibir tu código de 6 dígitos.',
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: Color(0xFF6E6879),
                ),
              ),
              const SizedBox(height: 24),

              if (_codeSent && _statusBannerText != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F0FC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2D4F4)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        _channel == 'whatsapp'
                            ? Icons.chat_outlined
                            : Icons.mark_email_read_outlined,
                        color: _primaryPurple,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _channel == 'whatsapp'
                              ? _statusBannerText!
                              : '$_statusBannerText El correo también te recordará tu nombre de usuario exacto.',
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: Color(0xFF3E3552),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],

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

              const Text(
                'Correo, usuario o celular registrado',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1E1A29),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _identifierController,
                enabled: !_isLoading,
                keyboardType: _channel == 'whatsapp'
                    ? TextInputType.phone
                    : TextInputType.emailAddress,
                decoration: _inputDecoration(
                  hintText: _channel == 'whatsapp'
                      ? 'Ej: 71234567 o ejemplo@correo.com'
                      : 'ejemplo@correo.com o 71234567',
                ),
              ),

              if (!_codeSent) ...[
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _sendCode,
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
                            _channel == 'whatsapp'
                                ? 'Enviar código por WhatsApp'
                                : 'Enviar código al correo',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: TextButton(
                    onPressed: _isLoading
                        ? null
                        : () => setState(() {
                              _codeSent = true;
                              _statusBannerText = null;
                            }),
                    child: const Text(
                      'Ya tengo un código de 6 dígitos',
                      style: TextStyle(
                        color: _primaryPurple,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ] else ...[
                const SizedBox(height: 20),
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
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 6,
                  ),
                  decoration: _inputDecoration(hintText: '000000'),
                ),

                const SizedBox(height: 20),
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
                ),

                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _submitReset,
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
                        : const Text(
                            'Guardar contraseña y entrar',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                  ),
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

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
