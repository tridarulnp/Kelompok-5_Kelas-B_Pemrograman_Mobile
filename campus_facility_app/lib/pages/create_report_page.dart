import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../core/app_exceptions.dart';
import '../providers/app_state_provider.dart';

class CreateReportPage extends StatefulWidget {
  final ImagePicker? imagePicker;

  const CreateReportPage({super.key, this.imagePicker});

  @override
  State<CreateReportPage> createState() => _CreateReportPageState();
}

class _CreateReportPageState extends State<CreateReportPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  late final ImagePicker _picker = widget.imagePicker ?? ImagePicker();

  String _selectedCategory = 'Mebel & Ruang Kelas';
  final List<String> _categories = const [
    'Mebel & Ruang Kelas',
    'Elektrikal & HVAC',
    'Multimedia',
    'Plumbing',
    'Keamanan & Gedung',
  ];

  static const int maxPhotosPerReport = 5;
  final List<String> _uploadedCloudinaryUrls = [];
  bool _isUploading = false;
  bool _isSaving = false;
  bool _hasSubmitted = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _locationCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    if (_uploadedCloudinaryUrls.length >= maxPhotosPerReport) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Maksimal $maxPhotosPerReport foto per laporan.'),
          backgroundColor: Color(0xFFB45309),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final appState = context.read<AppStateProvider>();
    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (file == null) return;

      setState(() => _isUploading = true);
      final res = await appState.uploadPhotoToCloudinary(
        file: file,
        reportCode: 'DRAFT',
      );
      if (!mounted) return;
      setState(() {
        _uploadedCloudinaryUrls.add(res.secureUrl);
        _isUploading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Foto berhasil diunggah ke Cloudinary.'),
          backgroundColor: Color(0xFF0F766E),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _isUploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengunggah foto: $e'),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _submit() async {
    setState(() => _hasSubmitted = true);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    try {
      await context.read<AppStateProvider>().addReport(
            title: _titleCtrl.text,
            location: _locationCtrl.text,
            category: _selectedCategory,
            description: _descCtrl.text,
            cloudinaryPhotoUrls: _uploadedCloudinaryUrls,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengirim laporan: $e'),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text(
          'Buat Laporan Baru',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17.5),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Upload Foto Box (Single Source of Truth: Cloudinary URL)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: const Color(0xFFFDE68A),
                    width: 1.4,
                  ),
                ),
                child: Column(
                  children: [
                    if (_uploadedCloudinaryUrls.isNotEmpty) ...[
                      SizedBox(
                        height: 84,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _uploadedCloudinaryUrls.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 10),
                          itemBuilder: (_, idx) {
                            final url = _uploadedCloudinaryUrls[idx];
                            return Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.network(
                                    url,
                                    width: 84,
                                    height: 84,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(
                                      width: 84,
                                      height: 84,
                                      color: Colors.white,
                                      child: const Icon(Icons.image_outlined),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: 2,
                                  top: 2,
                                  child: GestureDetector(
                                    onTap: () => setState(
                                      () => _uploadedCloudinaryUrls.removeAt(idx),
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF0F172A),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.close_rounded,
                                        size: 12,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                    ] else ...[
                      const Icon(
                        Icons.camera_alt_outlined,
                        size: 38,
                        color: Color(0xFFB45309),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Lampirkan Foto Bukti Kerusakan',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: Color(0xFF92400E),
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Foto diunggah langsung ke Cloudinary via Kamera atau Galeri',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFFB45309),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_isUploading)
                      const Padding(
                        padding: EdgeInsets.all(8),
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Color(0xFFB45309),
                        ),
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 44,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFD97706),
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: () => _pickPhoto(ImageSource.camera),
                                icon: const Icon(Icons.photo_camera_outlined,
                                    size: 18),
                                label: const Text('Kamera'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: SizedBox(
                              height: 44,
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF92400E),
                                  side: const BorderSide(
                                      color: Color(0xFFF59E0B)),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: () =>
                                    _pickPhoto(ImageSource.gallery),
                                icon: const Icon(Icons.photo_library_outlined,
                                    size: 18),
                                label: const Text('Galeri'),
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    TextFormField(
                      controller: _titleCtrl,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'Judul Kerusakan',
                        hintText: 'Contoh: Kursi kelas rusak',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) {
                        if (!_hasSubmitted && (v == null || v.isEmpty)) return null;
                        return (v == null || v.trim().length < 4)
                            ? 'Judul minimal 4 karakter'
                            : null;
                      },
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedCategory,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Kategori Fasilitas',
                        border: OutlineInputBorder(),
                      ),
                      items: _categories
                          .map(
                            (c) => DropdownMenuItem(
                              value: c,
                              child: Text(
                                c,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedCategory = v);
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _locationCtrl,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'Lokasi Ruangan / Gedung',
                        hintText: 'Contoh: Gedung A, R.203',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) {
                        if (!_hasSubmitted && (v == null || v.isEmpty)) return null;
                        return (v == null || v.trim().isEmpty)
                            ? 'Lokasi wajib diisi'
                            : null;
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _descCtrl,
                      maxLines: 3,
                      maxLength: 500,
                      decoration: const InputDecoration(
                        labelText: 'Deskripsi Kerusakan',
                        hintText: 'Jelaskan detail kerusakan secara singkat...',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) {
                        if (!_hasSubmitted && (v == null || v.isEmpty)) return null;
                        return (v == null || v.trim().length < 8)
                            ? 'Deskripsi minimal 8 karakter'
                            : null;
                      },
                    ),
                  ],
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
                  onPressed: (_isSaving || _isUploading) ? null : _submit,
                  child: Text(
                    _isSaving ? 'Mengirim Laporan...' : 'Kirim Laporan',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
