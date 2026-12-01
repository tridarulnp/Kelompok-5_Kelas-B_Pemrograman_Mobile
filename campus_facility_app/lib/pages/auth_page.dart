import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/facility_report.dart';
import '../providers/app_state_provider.dart';

/// Halaman Awal: Pemilihan Peran (identik dengan prototipe SiLapor / Lapor Kampus)
/// lalu berlanjut ke form Login / Registrasi sesuai peran yang dipilih.
class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _formKey = GlobalKey<FormState>();
  UserRole? _chosenRole;
  bool _isRegister = false;
  bool _obscurePassword = true;
  bool _hasSubmitted = false;

  // Tidak ada kredensial hardcode — semua input dimulai kosong bersih.
  final _nameCtrl = TextEditingController();
  final _nimCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _nimCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _selectRole(UserRole role) {
    setState(() {
      _chosenRole = role;
      _isRegister = false;
    });
  }

  void _backToRoleSelection() {
    setState(() {
      _chosenRole = null;
      _isRegister = false;
    });
  }

  Future<void> _submit() async {
    setState(() => _hasSubmitted = true);
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final role = _chosenRole ?? UserRole.student;
    final appState = context.read<AppStateProvider>();

    final ok = _isRegister
        ? await appState.registerStudent(
            name: _nameCtrl.text,
            nim: _nimCtrl.text,
            email: _emailCtrl.text,
            password: _passwordCtrl.text,
          )
        : await appState.login(
            email: _emailCtrl.text,
            password: _passwordCtrl.text,
            role: role,
          );

    if (!mounted) return;

    if (!ok && appState.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(appState.errorMessage!),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_chosenRole == null) {
      return _buildRoleSelectionScreen();
    }
    return _buildCredentialsScreen(_chosenRole!);
  }

  /// Layar 1: Pilih Peran (identik dengan desain referensi)
  Widget _buildRoleSelectionScreen() {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0F766E), Color(0xFF042F2E)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0F766E).withValues(alpha: 0.28),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.fact_check_rounded,
                        color: Color(0xFF5EEAD4),
                        size: 34,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'Selamat Datang!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0F172A),
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Silakan pilih peran Anda untuk melanjutkan.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: Color(0xFF64748B),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Card 1: Mahasiswa (PELAPOR)
                  _buildRoleCard(
                    role: UserRole.student,
                    title: 'Mahasiswa',
                    description:
                        'Buat laporan kerusakan dan pantau status pengaduan fasilitas kampus.',
                    badgeText: 'PELAPOR',
                    badgeBg: const Color(0xFFCCFBF1),
                    badgeTextColor: const Color(0xFF0F766E),
                    icon: Icons.school_rounded,
                    iconBg: const Color(0xFFCCFBF1),
                    iconColor: const Color(0xFF0F766E),
                  ),
                  const SizedBox(height: 16),

                  // Card 2: Admin / Petugas (PENGELOLA)
                  _buildRoleCard(
                    role: UserRole.admin,
                    title: 'Admin / Petugas',
                    description:
                        'Kelola laporan, tindak lanjuti kerusakan, dan pantau fasilitas kampus.',
                    badgeText: 'PENGELOLA',
                    badgeBg: const Color(0xFFE0F2FE),
                    badgeTextColor: const Color(0xFF0284C7),
                    icon: Icons.admin_panel_settings_rounded,
                    iconBg: const Color(0xFFE0F2FE),
                    iconColor: const Color(0xFF0284C7),
                  ),

                  const SizedBox(height: 36),
                  const Text(
                    'LAPOR KAMPUS',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.8,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Satu Laporan, Langkah untuk Perubahan.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRoleCard({
    required UserRole role,
    required String title,
    required String description,
    required String badgeText,
    required Color badgeBg,
    required Color badgeTextColor,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: () => _selectRole(role),
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: iconBg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: iconColor, size: 24),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: badgeTextColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                description,
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF64748B),
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'Lanjutkan',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: iconColor,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 17,
                    color: iconColor,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Layar 2: Form Login / Registrasi sesuai peran yang dipilih
  Widget _buildCredentialsScreen(UserRole role) {
    final appState = context.watch<AppStateProvider>();
    final busy = appState.isLoading;
    final isAdmin = role == UserRole.admin;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Kembali pilih peran',
          onPressed: busy ? null : _backToRoleSelection,
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF0F172A)),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 4, 22, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Container(
                  padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: isAdmin
                                ? const Color(0xFFE0F2FE)
                                : const Color(0xFFCCFBF1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            isAdmin
                                ? Icons.admin_panel_settings_rounded
                                : Icons.school_rounded,
                            color: isAdmin
                                ? const Color(0xFF0284C7)
                                : const Color(0xFF0F766E),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _isRegister
                                    ? 'Daftar Akun Mahasiswa'
                                    : (isAdmin
                                        ? 'Masuk Admin / Petugas'
                                        : 'Masuk Mahasiswa'),
                                style: const TextStyle(
                                  fontSize: 17.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _isRegister
                                    ? 'Lengkapi identitas untuk mulai melapor.'
                                    : 'Gunakan email & password terdaftar.',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    if (_isRegister) ...[
                      _buildField(
                        controller: _nameCtrl,
                        label: 'Nama Lengkap',
                        icon: Icons.person_outline_rounded,
                        hint: 'Masukkan nama lengkap',
                        enabled: !busy,
                        maxLength: 80,
                        validator: (v) {
                          if (!_hasSubmitted && (v == null || v.isEmpty)) return null;
                          return (v == null || v.trim().length < 2)
                              ? 'Nama minimal 2 karakter'
                              : null;
                        },
                      ),
                      const SizedBox(height: 12),
                      _buildField(
                        controller: _nimCtrl,
                        label: 'NIM',
                        icon: Icons.badge_outlined,
                        hint: 'Masukkan NIM mahasiswa',
                        enabled: !busy,
                        maxLength: 20,
                        validator: (v) {
                          if (!_hasSubmitted && (v == null || v.isEmpty)) return null;
                          return (v == null || v.trim().length < 3)
                              ? 'NIM minimal 3 karakter'
                              : null;
                        },
                      ),
                      const SizedBox(height: 12),
                    ],

                    _buildField(
                      controller: _emailCtrl,
                      label: 'Email',
                      icon: Icons.email_outlined,
                      hint: 'nama@gmail.com',
                      keyboardType: TextInputType.emailAddress,
                      enabled: !busy,
                      maxLength: 100,
                      validator: (v) {
                        if (!_hasSubmitted && (v == null || v.isEmpty)) return null;
                        final val = (v ?? '').trim();
                        if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(val)) {
                          return 'Format email tidak valid';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _passwordCtrl,
                      enabled: !busy,
                      maxLength: 64,
                      obscureText: _obscurePassword,
                      validator: (v) {
                        if (!_hasSubmitted && (v == null || v.isEmpty)) return null;
                        return (v == null || v.length < 6)
                            ? 'Password minimal 6 karakter'
                            : null;
                      },
                      decoration: InputDecoration(
                        counterText: '',
                        labelText: 'Password',
                        hintText: 'Minimal 6 karakter',
                        prefixIcon: const Icon(
                          Icons.lock_outline_rounded,
                          color: Color(0xFF0F766E),
                          size: 20,
                        ),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 20,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: Color(0xFF0F766E),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F766E),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                        onPressed: busy ? null : _submit,
                        child: busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _isRegister ? 'Daftar & Masuk' : 'Masuk',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                      ),
                    ),
                    if (!isAdmin) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 44,
                        child: TextButton(
                          onPressed: busy
                              ? null
                              : () => setState(() => _isRegister = !_isRegister),
                          child: Text(
                            _isRegister
                                ? 'Sudah punya akun? Masuk di sini'
                                : 'Belum punya akun mahasiswa? Daftar',
                            style: const TextStyle(
                              color: Color(0xFF0F766E),
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required bool enabled,
    String? hint,
    TextInputType? keyboardType,
    int maxLength = 80,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      enabled: enabled,
      maxLength: maxLength,
      keyboardType: keyboardType,
      validator: validator,
      decoration: InputDecoration(
        counterText: '',
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: const Color(0xFF0F766E), size: 20),
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF0F766E), width: 1.5),
        ),
      ),
    );
  }
}
