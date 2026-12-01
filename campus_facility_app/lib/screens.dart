import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'data/api_client.dart';
import 'data/api_report_repository.dart';
import 'data/secure_session_store.dart';
import 'main.dart' show AdminDashboardScreen, SplashScreen;

String friendlyError(Object error) {
  if (error is ApiException) {
    return [error.message, ...error.fields.entries.map((e) => '${e.key}: ${e.value}')].join('\n');
  }
  return 'Operasi gagal. Periksa koneksi, izin perangkat, dan konfigurasi server lalu coba lagi.';
}
const statusLabels = {'pending':'Menunggu', 'inProgress':'Diproses', 'completed':'Selesai', 'rejected':'Ditolak'};
const statusColors = [Color(0xFFF59E0B), Color(0xFF0284C7), Color(0xFF10B981), Color(0xFFEF4444)];

class ErrorPanel extends StatelessWidget {
  final String message;
  final VoidCallback retry;
  const ErrorPanel({super.key, required this.message, required this.retry});
  @override Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(message, textAlign: TextAlign.center), const SizedBox(height: 16), FilledButton(onPressed: retry, child: const Text('Coba lagi'))])));
}

class SessionGate extends StatefulWidget {
  const SessionGate({super.key});
  @override State<SessionGate> createState() => _SessionGateState();
}
class _SessionGateState extends State<SessionGate> {
  late final ApiClient api;
  Map<String, dynamic>? user;
  bool loading = true;
  String? error;
  final nav = GlobalKey<NavigatorState>();
  @override void initState() {
    super.initState();
    api = ApiClient(baseUrl: Uri.parse(const String.fromEnvironment('API_BASE_URL', defaultValue:'http://10.0.2.2:3000/api/v1/')), sessions: const SecureSessionStore(), onUnauthorized: () {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        nav.currentState?.popUntil((r) => r.isFirst);
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();
        setState(() { user = null; error = null; loading = false; });
      });
    });
    restore();
  }
  Future<void> restore() async {
    setState(() { loading = true; error = null; });
    try { await api.restoreSession(); if (api.hasSession) user = await api.me(); }
    catch(e) { if (api.hasSession) error = friendlyError(e); }
    finally { if (mounted) setState(() => loading = false); }
  }
  Future<void> logout() async {
    await api.logout();
    if (!mounted) return;
    nav.currentState?.popUntil((r) => r.isFirst);
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    setState(() => user = null);
  }
  @override void dispose() { api.close(); super.dispose(); }
  @override Widget build(BuildContext context) => SessionScope(api:api,user:user,logout:logout,authenticated:(u) {
    nav.currentState?.popUntil((r) => r.isFirst);
    setState(() => user = u);
  },child:Navigator(key: nav, pages: [MaterialPage(child: Builder(builder: (_) {
    if (loading) return const Scaffold(body: Center(child:CircularProgressIndicator()));
    if (error != null) return Scaffold(body:ErrorPanel(message:error!, retry:restore));
    return user == null ? const SplashScreen() : AdminDashboardScreen(key:ValueKey(user!['id']),isStudent:user!['role']=='student');
  }))], onDidRemovePage: (_) {}));
}

class AuthScreen extends StatefulWidget {
  final ApiClient api;
  final ValueChanged<Map<String, dynamic>> onAuthenticated;
  const AuthScreen({super.key, required this.api, required this.onAuthenticated});
  @override State<AuthScreen> createState() => _AuthScreenState();
}
class _AuthScreenState extends State<AuthScreen> {
  final form = GlobalKey<FormState>();
  final fields = {for (final k in ['name','nim','studyProgram','email','password']) k: TextEditingController()};
  bool register = false, busy = false;
  String role = 'student';
  String? error;
  @override void dispose() { for (final c in fields.values) { c.dispose(); } super.dispose(); }
  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    setState(() { busy = true; error = null; });
    try {
      final data = register ? await widget.api.register(name:fields['name']!.text.trim(), nim:fields['nim']!.text.trim(), studyProgram:fields['studyProgram']!.text.trim(), email:fields['email']!.text.trim(), password:fields['password']!.text)
        : await widget.api.login(fields['email']!.text.trim(), fields['password']!.text, selectedRole:role);
      if (mounted) widget.onAuthenticated(Map<String,dynamic>.from(data['user'] as Map));
    } catch(e) { if (mounted) setState(() => error = friendlyError(e)); }
    finally { if (mounted) setState(() => busy = false); }
  }
  @override Widget build(BuildContext context) => Scaffold(body:SafeArea(child:Center(child:SingleChildScrollView(padding:const EdgeInsets.all(24), child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:460), child:Card(child:Padding(padding:const EdgeInsets.all(24), child:Form(key:form, child:Column(crossAxisAlignment:CrossAxisAlignment.stretch, children:[
    const Icon(Icons.domain_verification_rounded, size:52, color:Color(0xFF0F766E)),
    const SizedBox(height:16), const Text('Sarpras Kampus', textAlign:TextAlign.center, style:TextStyle(fontSize:24,fontWeight:FontWeight.w800)),
    const SizedBox(height:20), Text(register ? 'Registrasi Mahasiswa' : 'Masuk ke akun', style:const TextStyle(fontSize:18,fontWeight:FontWeight.w700)),
    const SizedBox(height:12),
    if (!register) DropdownButtonFormField<String>(initialValue:role, decoration:const InputDecoration(labelText:'Masuk sebagai'), items:const [DropdownMenuItem(value:'student',child:Text('Mahasiswa')),DropdownMenuItem(value:'admin',child:Text('Admin / Petugas'))], onChanged:busy ? null : (v) => setState(() => role = v!)),
    if (register) ...[
      input(fields['name']!, 'Nama lengkap', min:2, max:100), input(fields['nim']!, 'NIM', min:1, max:40), input(fields['studyProgram']!, 'Program studi', min:2, max:100),
    ],
    input(fields['email']!, 'Email', email:true, max:254), input(fields['password']!, 'Password', secret:true, min:register ? 10 : 1, max:128),
    if (error != null) Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text(error!, style:const TextStyle(color:Colors.red))),
    const SizedBox(height:20), FilledButton(onPressed:busy ? null : submit, child:Text(busy ? 'Memproses…' : register ? 'Daftar' : 'Masuk')),
    TextButton(onPressed:busy ? null : () => setState(() { register = !register; error = null; form.currentState?.reset(); }),child:Text(register ? 'Sudah punya akun? Masuk' : 'Daftar akun mahasiswa')),
  ])))))))));
}

Widget input(TextEditingController controller, String label, {int min = 1, int max = 200, int lines = 1, bool email = false, bool secret = false}) => Padding(padding:const EdgeInsets.only(top:12), child:TextFormField(controller:controller, obscureText:secret, maxLines:lines, maxLength:max, keyboardType:email ? TextInputType.emailAddress : lines > 1 ? TextInputType.multiline : TextInputType.text, decoration:InputDecoration(labelText:label, border:const OutlineInputBorder(), counterText:''), validator:(v) {
  final value = secret ? (v ?? '') : (v ?? '').trim();
  if (value.length < min || value.length > max) return '$label: $min–$max karakter diperlukan';
  if (email && !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value)) return 'Email tidak valid';
  return null;
}));

class ProtectedPhoto extends StatefulWidget {
  final ApiClient api;
  final String path;
  const ProtectedPhoto({super.key, required this.api, required this.path});
  @override State<ProtectedPhoto> createState() => _ProtectedPhotoState();
}
class _ProtectedPhotoState extends State<ProtectedPhoto> {
  Future<Uint8List>? bytes;
  @override void initState() { super.initState(); load(); }
  @override void didUpdateWidget(covariant ProtectedPhoto oldWidget) { super.didUpdateWidget(oldWidget); if (oldWidget.path != widget.path) load(); }
  void load() { bytes = widget.path.isEmpty ? null : widget.api.photoBytes(widget.path); }
  @override Widget build(BuildContext context) {
    if (bytes == null) return const Icon(Icons.image_outlined, color:Color(0xFF94A3B8));
    return FutureBuilder<Uint8List>(future:bytes,builder:(context,s) {
      if (s.hasError) return IconButton(tooltip:'Foto gagal dimuat. Coba lagi', icon:const Icon(Icons.broken_image_outlined), onPressed:() => setState(load));
      if (!s.hasData) return const Center(child:SizedBox(width:22,height:22,child:CircularProgressIndicator(strokeWidth:2)));
      return Image.memory(s.data!, fit:BoxFit.cover, gaplessPlayback:false, errorBuilder:(_, e, st) => const Icon(Icons.broken_image_outlined));
    });
  }
}

class ReportListScreen extends StatefulWidget {
  final ApiClient api;
  final bool admin;
  final ApiReportStatus? initialStatus;
  const ReportListScreen({super.key,required this.api,required this.admin,this.initialStatus});
  @override State<ReportListScreen> createState() => _ReportListScreenState();
}
class _ReportListScreenState extends State<ReportListScreen> {
  late final repo = ApiReportRepository(widget.api);
  final search = TextEditingController();
  ApiReportStatus? status;
  ReportPage? result;
  bool busy = false;
  String? error;
  int page = 1, generation = 0;
  @override void initState() { super.initState(); status = widget.initialStatus; load(); }
  @override void dispose() { search.dispose(); super.dispose(); }
  Future<void> load() async {
    final current = ++generation;
    setState(() {busy=true; error=null;});
    try { final r = await repo.list(page:page,status:status,query:search.text.trim()); if (mounted && current==generation) setState(() => result=r); }
    catch(e) { if(mounted && current==generation) setState(() => error=friendlyError(e)); }
    finally { if(mounted && current==generation) setState(() => busy=false); }
  }
  @override Widget build(BuildContext context) => Scaffold(appBar:AppBar(title:Text(widget.admin ? 'Daftar Laporan' : 'Riwayat Laporan')), body:Column(children:[
    Padding(padding:const EdgeInsets.all(16),child:Column(children:[
      if(widget.admin) TextField(controller:search,maxLength:100, decoration:InputDecoration(labelText:'Cari kode, nama, lokasi, deskripsi',counterText:'',suffixIcon:IconButton(onPressed:busy ? null : () {page=1;load();},icon:const Icon(Icons.search))), onSubmitted:(_) {page=1;load();}),
      DropdownButtonFormField<ApiReportStatus?>(initialValue:status,decoration:const InputDecoration(labelText:'Status'),items:[const DropdownMenuItem(value:null,child:Text('Semua')), ...ApiReportStatus.values.map((s) => DropdownMenuItem(value:s,child:Text(statusLabels[s.name]!)))],onChanged:busy ? null : (v) {setState(() {status=v;page=1;});load();}),
    ])),
    Expanded(child:busy ? const Center(child:CircularProgressIndicator()) : error != null ? ErrorPanel(message:error!,retry:load) : RefreshIndicator(onRefresh:load,child:ListView(physics:const AlwaysScrollableScrollPhysics(),padding:const EdgeInsets.symmetric(horizontal:16),children:[
      if(result?.reports.isEmpty ?? true) const Padding(padding:EdgeInsets.all(32),child:Text('Belum ada laporan yang sesuai.')),
      ...?result?.reports.map((r) => Card(child:ListTile(leading:SizedBox(width:52,height:52,child:ProtectedPhoto(api:widget.api,path:r.imageUrl)),title:Text(r.title),subtitle:Text('${r.code} • ${statusLabels[r.status.name]}\n${r.location}'),isThreeLine:true,onTap:() async {await Navigator.of(context).push(MaterialPageRoute(builder:(_) => ReportDetailScreen(api:widget.api,id:r.id,admin:widget.admin)));await load();}))),
      if(result!=null) Padding(padding:const EdgeInsets.all(16),child:Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[IconButton(tooltip:'Halaman sebelumnya',onPressed:page>1 ? () {page--;load();}:null,icon:const Icon(Icons.chevron_left)),Text('${result!.total} laporan • $page / ${result!.totalPages==0 ? 1 : result!.totalPages}'),IconButton(tooltip:'Halaman berikutnya',onPressed:page<result!.totalPages ? () {page++;load();}:null,icon:const Icon(Icons.chevron_right))])),
    ]))),
  ]));
}

class ReportDetailScreen extends StatefulWidget {
  final ApiClient api;
  final String id;
  final bool admin;
  const ReportDetailScreen({super.key,required this.api,required this.id,required this.admin});
  @override State<ReportDetailScreen> createState() => _ReportDetailScreenState();
}
class _ReportDetailScreenState extends State<ReportDetailScreen> {
  late final repo = ApiReportRepository(widget.api);
  ApiReport? report;
  ApiReportStatus? status;
  final response = TextEditingController();
  bool busy = true, saving = false;
  String? error;
  @override void initState() {super.initState();load();}
  @override void dispose() {response.dispose();super.dispose();}
  Future<void> load() async {
    setState(() {busy=true;error=null;});
    try {final r=await repo.detail(widget.id);if(mounted) setState(() {report=r;status=r.status;});}
    catch(e) {if(mounted) setState(() => error=friendlyError(e));}
    finally {if(mounted) setState(() => busy=false);}
  }
  Future<void> save() async {
    if(status==report!.status && response.text.trim().isEmpty) {setState(() => error='Pilih status baru atau isi tanggapan.');return;}
    setState(() {saving=true;error=null;});
    try {
      await repo.updateStatus(widget.id,status!,response:response.text.trim().isEmpty ? null : response.text.trim());
      response.clear(); await load();
      if(mounted && error==null) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Perubahan tersimpan dan dimuat ulang.')));
    } catch(e) {if(mounted) setState(() => error=friendlyError(e));}
    finally {if(mounted) setState(() => saving=false);}
  }
  @override Widget build(BuildContext context) => Scaffold(appBar:AppBar(title:const Text('Detail Laporan'),actions:[IconButton(onPressed:saving?null:load,icon:const Icon(Icons.refresh))]),body:busy ? const Center(child:CircularProgressIndicator()) : report==null ? ErrorPanel(message:error??'Laporan tidak ditemukan',retry:load) : RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(20),children:[
    Text(report!.code,style:const TextStyle(color:Color(0xFF0F766E),fontWeight:FontWeight.w800)),const SizedBox(height:8),Text(report!.title,style:const TextStyle(fontSize:22,fontWeight:FontWeight.w800)),
    Text('${report!.category}\n${report!.location}\nPelapor: ${report!.reporterName}\n${report!.createdAt.toLocal()}'),const SizedBox(height:16),Chip(label:Text(statusLabels[report!.status.name]!)),Text(report!.description),
    for(final p in report!.photos) Padding(padding:const EdgeInsets.only(top:12),child:SizedBox(height:240,child:ProtectedPhoto(api:widget.api,path:p.url))),
    const SizedBox(height:20),const Text('Tanggapan petugas',style:TextStyle(fontWeight:FontWeight.w800)),Text(report!.officerResponse??'Belum ada tanggapan.'),
    const SizedBox(height:16),const Text('Riwayat perubahan',style:TextStyle(fontWeight:FontWeight.w700)),
    for(final u in report!.updates) ListTile(contentPadding:EdgeInsets.zero,title:Text('${statusLabels[u.status]} • ${u.officerName}'),subtitle:Text('${u.response??'Perubahan status'}\n${u.createdAt.toLocal()}')),
    if(widget.admin) ...[
      const Divider(),DropdownButtonFormField<ApiReportStatus>(key:ValueKey(report!.updatedAt),initialValue:status,decoration:const InputDecoration(labelText:'Status baru'),items:ApiReportStatus.values.map((s) => DropdownMenuItem(value:s,child:Text(statusLabels[s.name]!))).toList(),onChanged:saving?null:(v) => setState(() => status=v)),
      TextField(controller:response,maxLength:5000,maxLines:4,decoration:const InputDecoration(labelText:'Catatan tanggapan (opsional jika status berubah)')),
      if(error!=null) Text(error!,style:const TextStyle(color:Colors.red)),FilledButton(onPressed:saving?null:save,child:Text(saving?'Menyimpan…':'Update Progres')),
    ],
  ])));
}

class CreateReportScreen extends StatefulWidget {
  final ApiClient api;
  const CreateReportScreen({super.key,required this.api});
  @override State<CreateReportScreen> createState() => _CreateReportScreenState();
}
class _CreateReportScreenState extends State<CreateReportScreen> {
  final form=GlobalKey<FormState>();
  final fields={for(final k in ['category','facilityName','location','description']) k:TextEditingController()};
  final photos=<PhotoUpload>[];
  bool busy=false, picking=false;
  String? error;
  @override void dispose() {for(final c in fields.values) {c.dispose();}super.dispose();}
  Future<void> pick() async {
    setState(() {picking=true;error=null;});
    try {
      final selected=await ImagePicker().pickMultiImage();
      if(photos.length+selected.length>3) throw ArgumentError('Maksimal 3 foto. Hapus foto terlebih dahulu.');
      final added=<PhotoUpload>[];
      for(final f in selected) {
        if(await f.length()>5*1024*1024) throw ArgumentError('Setiap foto maksimal 5 MiB.');
        final bytes=await f.readAsBytes();
        final mime=photoMime(bytes);
        if(mime==null) throw ArgumentError('Pilih JPEG, PNG, atau WebP. HEIC perlu dikonversi terlebih dahulu.');
        added.add(PhotoUpload(filename:f.name,mime:mime,bytes:bytes));
      }
      if(mounted) setState(() => photos.addAll(added));
    } catch(e) {if(mounted) setState(() => error=e is ArgumentError ? e.message.toString():friendlyError(e));}
    finally {if(mounted) setState(() => picking=false);}
  }
  Future<void> submit() async {
    if(!form.currentState!.validate()) return;
    setState(() {busy=true;error=null;});
    try {
      final r=await widget.api.createReport(category:fields['category']!.text.trim(),facilityName:fields['facilityName']!.text.trim(),location:fields['location']!.text.trim(),description:fields['description']!.text.trim(),photos:photos);
      if(mounted && r['id'] != null) Navigator.pop(context);
    } catch(e) {if(mounted) setState(() => error=friendlyError(e));}
    finally {if(mounted) setState(() => busy=false);}
  }
  @override Widget build(BuildContext context) => Container(
    decoration:const BoxDecoration(color:Colors.white,borderRadius:BorderRadius.vertical(top:Radius.circular(24))),
    padding:EdgeInsets.only(bottom:MediaQuery.of(context).viewInsets.bottom),
    child:Form(key:form,child:ListView(padding:const EdgeInsets.all(20),children:[
    Center(child:Container(width:40,height:4,decoration:BoxDecoration(color:const Color(0xFFCBD5E1),borderRadius:BorderRadius.circular(2)))),
    const SizedBox(height:16),
    const Text('Buat Laporan Kerusakan Baru',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900,color:Color(0xFF0F172A))),
    const SizedBox(height:6),const Text('Sampaikan kendala fasilitas kampus dengan jelas.',style:TextStyle(fontSize:12,color:Color(0xFF64748B))),const SizedBox(height:16),
    input(fields['category']!,'Kategori fasilitas',min:2,max:100),input(fields['facilityName']!,'Judul Kerusakan',min:2),input(fields['location']!,'Lokasi Fasilitas',min:2),input(fields['description']!,'Deskripsi Tambahan',min:5,max:5000,lines:2),
    const SizedBox(height:16),Text('${photos.length}/3 foto • JPEG / PNG / WebP • maksimal 5 MiB/foto'),
    Wrap(spacing:8,children:[for(final p in photos) SizedBox(width:100,child:Column(children:[Image.memory(p.bytes,height:80,width:100,fit:BoxFit.cover),IconButton(tooltip:'Hapus foto',onPressed:busy?null:() => setState(() => photos.remove(p)),icon:const Icon(Icons.delete_outline))]))]),
    OutlinedButton.icon(onPressed:busy||picking?null:pick,icon:const Icon(Icons.add_photo_alternate_outlined),label:Text(picking?'Membuka galeri…':'Pilih foto')),
    if(error!=null) Text(error!,style:const TextStyle(color:Colors.red)),const SizedBox(height:16),FilledButton(onPressed:busy||picking?null:submit,child:Text(busy?'Mengirim…':'Kirim Laporan')),
    const Text('Jika permintaan habis waktu, periksa riwayat sebelum mengirim ulang agar tidak menduplikasi laporan.',style:TextStyle(fontSize:12)),
  ])));
}
String? photoMime(Uint8List b) {
  if(b.length>=8 && b[0]==137 && b[1]==80 && b[2]==78 && b[3]==71) return 'image/png';
  if(b.length>=3 && b[0]==255 && b[1]==216 && b[2]==255) return 'image/jpeg';
  if(b.length>=12 && String.fromCharCodes(b.sublist(0,4))=='RIFF' && String.fromCharCodes(b.sublist(8,12))=='WEBP') return 'image/webp';
  return null;
}

class ProfileScreen extends StatefulWidget {
  final ApiClient api;
  final Future<void> Function() onLogout;
  const ProfileScreen({super.key,required this.api,required this.onLogout});
  @override State<ProfileScreen> createState() => _ProfileScreenState();
}
class _ProfileScreenState extends State<ProfileScreen> {
  final form=GlobalKey<FormState>();
  final fields={for(final k in ['name','email','nim','studyProgram']) k:TextEditingController()};
  Map<String,dynamic>? user;
  bool busy=true,saving=false;
  String? error;
  @override void initState(){super.initState();load();}
  @override void dispose(){for(final c in fields.values){c.dispose();}super.dispose();}
  Future<void> load() async {
    setState(() {busy=true;error=null;});
    try {final u=await widget.api.me();for(final k in fields.keys){fields[k]!.text=u[k] as String? ?? '';}if(mounted) setState(() => user=u);}
    catch(e){if(mounted)setState(() => error=friendlyError(e));}
    finally{if(mounted)setState(() => busy=false);}
  }
  Future<void> save() async {
    if(!form.currentState!.validate())return;
    setState((){saving=true;error=null;});
    try{await widget.api.updateProfile({for(final k in fields.keys) if(user!['role']=='student'||k=='name'||k=='email') k:fields[k]!.text.trim()});await load();if(mounted&&error==null)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Profil tersimpan.')));}
    catch(e){if(mounted)setState(() => error=friendlyError(e));}
    finally{if(mounted)setState(() => saving=false);}
  }
  Future<void> logout() async {
    setState((){saving=true;error=null;});
    try{await widget.onLogout();}catch(e){if(mounted)setState(() => error=friendlyError(e));}
    finally{if(mounted)setState(() => saving=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Profil & Pengaturan')),body:busy?const Center(child:CircularProgressIndicator()):user==null?ErrorPanel(message:error??'Gagal memuat profil',retry:load):Form(key:form,child:ListView(padding:const EdgeInsets.all(20),children:[
    Text(user!['role']=='admin'?'Admin / Petugas':'Mahasiswa',style:const TextStyle(fontSize:20,fontWeight:FontWeight.w800)),input(fields['name']!,'Nama lengkap',min:2,max:100),input(fields['email']!,'Email',email:true,max:254),if(user!['role']=='student')...[input(fields['nim']!,'NIM',max:40),input(fields['studyProgram']!,'Program studi',min:2,max:100)],
    if(error!=null)Text(error!,style:const TextStyle(color:Colors.red)),const SizedBox(height:16),FilledButton(onPressed:saving?null:save,child:Text(saving?'Memproses…':'Simpan Profil')),const SizedBox(height:12),OutlinedButton(onPressed:saving?null:logout,child:const Text('Keluar akun')),
  ])));
}

class StatisticsScreen extends StatefulWidget {
  final ApiClient api;
  const StatisticsScreen({super.key,required this.api});
  @override State<StatisticsScreen> createState()=>_StatisticsScreenState();
}
class _StatisticsScreenState extends State<StatisticsScreen> {
  DateTimeRange? range;
  Map<String,dynamic>? data;
  bool busy=true;
  String? error;
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){busy=true;error=null;});
    try{final d=await ApiReportRepository(widget.api).statistics(from:range?.start,to:range==null?null:DateTime(range!.end.year,range!.end.month,range!.end.day+1));if(mounted)setState(() => data=d);}
    catch(e){if(mounted)setState(() => error=friendlyError(e));}
    finally{if(mounted)setState(() => busy=false);}
  }
  Future<void> choose() async {
    final r=await showDateRangePicker(context:context,firstDate:DateTime(2000),lastDate:DateTime.now(),initialDateRange:range);
    if(r!=null){setState(() => range=r);await load();}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Statistik Laporan')),body:Column(children:[
    Padding(padding:const EdgeInsets.all(16),child:Wrap(spacing:12,children:[OutlinedButton(onPressed:busy?null:choose,child:Text(range==null?'Pilih periode':'${range!.start.toLocal().toString().split(' ')[0]} – ${range!.end.toLocal().toString().split(' ')[0]}')),TextButton(onPressed:busy?null:(){setState(() => range=null);load();},child:const Text('Semua waktu'))])),
    Expanded(child:busy?const Center(child:CircularProgressIndicator()):error!=null?ErrorPanel(message:error!,retry:load):RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(24),children:[
      Center(child:SizedBox(width:220,height:220,child:CustomPaint(painter:DonutPainter([for(final s in statusLabels.keys)(data!['stats'][s] as num).toDouble()]),child:Center(child:Text('${data!['stats']['total']}\nlaporan',textAlign:TextAlign.center,style:const TextStyle(fontSize:24,fontWeight:FontWeight.w800)))))),const SizedBox(height:24),
      for(final s in statusLabels.keys) ListTile(leading:Icon(Icons.circle,color:statusColors[statusLabels.keys.toList().indexOf(s)]),title:Text(statusLabels[s]!),trailing:Text('${data!['stats'][s]} • ${(data!['percentages'][s] as num).toStringAsFixed(1)}%')),
      const Text('Berdasarkan tanggal laporan dibuat dan status saat ini. Tanggal akhir yang dipilih termasuk satu hari penuh. Periode kosong berarti semua waktu.'),
    ]))),
  ]));
}
class DonutPainter extends CustomPainter {
  final List<double> values;
  DonutPainter(this.values);
  @override void paint(Canvas canvas,Size size){
    final total=values.fold(0.0,(a,b)=>a+b);
    final rect=Rect.fromLTWH(16,16,size.width-32,size.height-32);
    final paint=Paint()..style=PaintingStyle.stroke..strokeWidth=26;
    canvas.drawArc(rect,0,math.pi*2,false,paint..color=const Color(0xFFE2E8F0));
    if(total==0)return;
    var start=-math.pi/2;
    for(var i=0;i<values.length;i++){final sweep=values[i]/total*math.pi*2;canvas.drawArc(rect,start,sweep,false,paint..color=statusColors[i]);start+=sweep;}
  }
  @override bool shouldRepaint(covariant DonutPainter oldDelegate)=>true;
}

class SessionScope extends InheritedWidget {
  final ApiClient api;
  final Map<String,dynamic>? user;
  final Future<void> Function() logout;
  final ValueChanged<Map<String,dynamic>> authenticated;
  const SessionScope({super.key,required this.api,required this.user,required this.logout,required this.authenticated,required super.child});
  static SessionScope of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SessionScope>()!;
  @override bool updateShouldNotify(SessionScope oldWidget) => user != oldWidget.user;
}
