import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:campus_facility_app/main.dart';
import 'package:campus_facility_app/screens.dart';
import 'package:campus_facility_app/data/api_client.dart';
class Store implements SessionStore {
 String? token;
 @override Future<String?> read() async=>token;
 @override Future<void> write(String v) async{token=v;}
 @override Future<void> clear() async{token=null;}
}
void main(){
 testWidgets('registration screen invokes real binding and reports API error without success',(tester) async {
  final calls=<String>[];
  final api=ApiClient(baseUrl:Uri.parse('http://localhost/api/v1/'),sessions:Store(),client:MockClient((r) async {
   calls.add(r.url.path);
   expect(jsonDecode(r.body)['name'],'Mahasiswa Uji');
   return http.Response(jsonEncode({'error':{'code':'EMAIL_EXISTS','message':'Email sudah digunakan'}}),409);
  }));
  await tester.pumpWidget(MaterialApp(home:SessionScope(api:api,user:null,logout:() async{},authenticated:(_)=>fail('must not authenticate'),child:const StudentRegisterScreen())));
  final fields=find.byType(TextFormField);
  for(final entry in ['Mahasiswa Uji','D123456','Informatika','uji@example.test','password1234'].asMap().entries){await tester.enterText(fields.at(entry.key),entry.value);}
  await tester.ensureVisible(find.text('Daftar Sekarang'));await tester.tap(find.text('Daftar Sekarang'));await tester.pumpAndSettle();
  expect(calls,['/api/v1/auth/register']);expect(find.textContaining('Email sudah digunakan'),findsOneWidget);
 });
 testWidgets('authenticated dashboard loads API totals and navigation opens actual profile',(tester) async {
  final calls=<String>[];
  final user={'id':'student-1','name':'Mahasiswa Uji','role':'student','email':'uji@example.test','nim':'D123456','studyProgram':'Informatika'};
  final api=ApiClient(baseUrl:Uri.parse('http://localhost/api/v1/'),sessions:Store(),client:MockClient((r) async {
   calls.add(r.url.path);
   if(r.url.path.endsWith('/reports')) return http.Response(jsonEncode({'data':[],'meta':{'page':1,'pageSize':100,'total':0,'totalPages':0}}),200);
   return http.Response(jsonEncode({'data':r.url.path.endsWith('/me')?user:{'stats':{'total':7,'pending':2,'inProgress':1,'completed':3,'rejected':1,'resolutionRate':42.8},'recentReports':[]}}),200);
  }));
  await tester.pumpWidget(MaterialApp(home:SessionScope(api:api,user:user,logout:() async{},authenticated:(_){},child:const AdminDashboardScreen(isStudent:true))));
  await tester.pumpAndSettle();expect(find.text('7'),findsWidgets);
  await tester.tap(find.text('Pengaturan'));await tester.pumpAndSettle();
  await tester.tap(find.text('Profil Akun'));await tester.pumpAndSettle();
  expect(calls,contains('/api/v1/me'));expect(find.text('Simpan Profil'),findsOneWidget);
 });
}
