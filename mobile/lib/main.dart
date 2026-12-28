import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:intl/intl.dart';

const _apiBase = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://api.arzon-market.tj',
);

void main() => runApp(const ArzonMarketApp());

class ArzonMarketApp extends StatefulWidget {
  const ArzonMarketApp({super.key});

  @override
  State<ArzonMarketApp> createState() => _ArzonMarketAppState();
}

class _ArzonMarketAppState extends State<ArzonMarketApp> {
  Locale _locale = const Locale('tg');

  @override
  void initState() {
    super.initState();
    _loadLocale();
  }

  Future<void> _loadLocale() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString('locale') ?? 'tg';
    setState(() => _locale = Locale(code));
  }

  Future<void> _setLocale(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('locale', code);
    setState(() => _locale = Locale(code));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'АРЗОН МАРКЕТ',
      debugShowCheckedModeBanner: false,
      locale: _locale,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFFF7A00), brightness: Brightness.light),
        scaffoldBackgroundColor: const Color(0xFFF7F7F7),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
        ),
      ),
      home: HomePage(onLocaleChanged: _setLocale),
    );
  }
}

class Api {
  static String get base => _apiBase.replaceAll(RegExp(r'/+$'), '');

  static Future<String?> token() async =>
      (await SharedPreferences.getInstance()).getString('token');

  static Future<Map<String, String>> headers() async {
    final t = await token();
    return {
      'Content-Type': 'application/json',
      if (t != null) 'Authorization': 'Bearer $t',
    };
  }

  static Future<Map<String, dynamic>> login(String phone, String password) async {
    final r = await http.post(Uri.parse('$base/api/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'phone': phone, 'password': password}));
    final data = jsonDecode(r.body);
    if (r.statusCode != 200) throw data['error']?.toString() ?? 'Хатогӣ';
    return data;
  }

  static Future<Map<String, dynamic>> register(String name, String phone, String password, String city) async {
    final r = await http.post(Uri.parse('$base/api/auth/register'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'full_name': name, 'phone': phone, 'password': password, 'city': city}));
    final data = jsonDecode(r.body);
    if (r.statusCode != 200) throw data['error']?.toString() ?? 'Хатогӣ';
    return data;
  }

  static Future<List<dynamic>> ads({String? q, int? categoryId, String? city, String? sort}) async {
    final params = <String, String>{};
    if (q?.isNotEmpty == true) params['q'] = q!;
    if (categoryId != null) params['category_id'] = '$categoryId';
    if (city?.isNotEmpty == true) params['city'] = city!;
    if (sort != null) params['sort'] = sort;
    final uri = Uri.parse('$base/api/ads').replace(queryParameters: params);
    final r = await http.get(uri);
    if (r.statusCode != 200) throw 'Сервер дастрас нест';
    return jsonDecode(r.body) as List<dynamic>;
  }

  static Future<List<dynamic>> categories() async {
    final r = await http.get(Uri.parse('$base/api/categories'));
    if (r.statusCode != 200) throw 'Категорияҳо ёфт нашуданд';
    return jsonDecode(r.body) as List<dynamic>;
  }

  static Future<Map<String, dynamic>> createAd({
    required int categoryId,
    required String title,
    required String description,
    required double price,
    required String city,
    required String phone,
    required List<XFile> images,
  }) async {
    final t = await token();
    final request = http.MultipartRequest('POST', Uri.parse('$base/api/ads'))
      ..headers['Authorization'] = 'Bearer $t';
    request.fields.addAll({
      'category_id': '$categoryId',
      'title': title,
      'description': description,
      'price': '$price',
      'city': city,
      'phone': phone,
    });
    for (final image in images) {
      request.files.add(await http.MultipartFile.fromPath('images', image.path));
    }
    final response = await http.Response.fromStream(await request.send());
    final data = jsonDecode(response.body);
    if (response.statusCode != 200) throw data['error']?.toString() ?? 'Хатогӣ';
    return data;
  }

  static Future<List<dynamic>> myAds() async {
    final r = await http.get(Uri.parse('$base/api/my-ads'), headers: await headers());
    if (r.statusCode != 200) throw 'Иҷозат нест';
    return jsonDecode(r.body);
  }

  static Future<List<dynamic>> favorites() async {
    final r = await http.get(Uri.parse('$base/api/favorites'), headers: await headers());
    if (r.statusCode != 200) throw 'Иҷозат нест';
    return jsonDecode(r.body);
  }

  static Future<void> toggleFavorite(int adId) async {
    await http.post(Uri.parse('$base/api/favorites/$adId'), headers: await headers());
  }

  static Future<List<dynamic>> payments() async {
    final r = await http.get(Uri.parse('$base/api/payments/my'), headers: await headers());
    if (r.statusCode != 200) throw 'Иҷозат нест';
    return jsonDecode(r.body);
  }

  static Future<Map<String, dynamic>> submitPayment({
    required int adId,
    required String bank,
    XFile? receipt,
  }) async {
    final t = await token();
    final request = http.MultipartRequest('POST', Uri.parse('$base/api/payments'))
      ..headers['Authorization'] = 'Bearer $t'
      ..fields['ad_id'] = '$adId'
      ..fields['bank_name'] = bank;
    if (receipt != null) {
      request.files.add(await http.MultipartFile.fromPath('receipt', receipt.path));
    }
    final response = await http.Response.fromStream(await request.send());
    final data = jsonDecode(response.body);
    if (response.statusCode != 200) throw data['error']?.toString() ?? 'Хатогӣ';
    return data;
  }
}

class HomePage extends StatefulWidget {
  final Future<void> Function(String code) onLocaleChanged;
  const HomePage({super.key, required this.onLocaleChanged});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;
  bool _loading = true;
  List<dynamic> _ads = [];
  List<dynamic> _categories = [];
  String _search = '';
  String _sort = 'new';

  static const demoCategories = [
    {'id': 1, 'name_tg': 'Мошин ва нақлиёт', 'icon_name': 'directions_car'},
    {'id': 2, 'name_tg': 'Хона ва амвол', 'icon_name': 'home_work'},
    {'id': 3, 'name_tg': 'Телефон ва планшет', 'icon_name': 'smartphone'},
    {'id': 4, 'name_tg': 'Компютер ва техника', 'icon_name': 'computer'},
    {'id': 5, 'name_tg': 'Либос', 'icon_name': 'checkroom'},
    {'id': 7, 'name_tg': 'Мебел', 'icon_name': 'chair'},
    {'id': 8, 'name_tg': 'Асбобҳои рӯзгор', 'icon_name': 'kitchen'},
    {'id': 10, 'name_tg': 'Хизматрасонӣ', 'icon_name': 'build'},
  ];

  static const demoAds = [
    {'id': 1, 'title': 'iPhone 15 Pro', 'price': 7800, 'city': 'Душанбе', 'category_tg': 'Телефон ва планшет', 'description': 'Ҳолати аъло, гарантия мавҷуд', 'phone': '+992900000001', 'images': []},
    {'id': 2, 'title': 'Хона дар Фирдавсӣ', 'price': 950000, 'city': 'Душанбе', 'category_tg': 'Хона ва амвол', 'description': '3 хона, тарафи хомӯш', 'phone': '+992900000002', 'images': []},
    {'id': 3, 'title': 'Toyota Camry 2020', 'price': 265000, 'city': 'Хуҷанд', 'category_tg': 'Мошин ва нақлиёт', 'description': 'Ягона соҳиб, аломатҳои ҷаранг', 'phone': '+992900000003', 'images': []},
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final ads = await Api.ads(q: _search, sort: _sort == 'new' ? null : _sort);
      final cats = await Api.categories();
      setState(() {
        _ads = ads;
        _categories = cats;
      });
    } catch (_) {
      setState(() {
        _ads = demoAds;
        _categories = demoCategories;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openLocaleSheet() {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(title: Text('Забон / Язык / Language / 语言')),
          for (final item in const [
            {'code': 'tg', 'name': 'Тоҷикӣ', 'flag': '🇹🇯'},
            {'code': 'ru', 'name': 'Русский', 'flag': '🇷🇺'},
            {'code': 'en', 'name': 'English', 'flag': '🇬🇧'},
            {'code': 'zh', 'name': '中文', 'flag': '🇨🇳'},
          ])
            ListTile(
              leading: Text(item['flag']!, style: const TextStyle(fontSize: 24)),
              title: Text(item['name']!),
              onTap: () async {
                await widget.onLocaleChanged(item['code']!);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildHome(),
      const FavoritesPage(),
      const SizedBox(),
      const MessagesPage(),
      const ProfilePage(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: const Color(0xFFFF7A00), borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.local_offer_rounded, color: Colors.white),
          ),
          const SizedBox(width: 10),
          const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('АРЗОН МАРКЕТ', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Text('Ҳар чиз дар як ҷо', style: TextStyle(fontSize: 11, color: Colors.grey)),
          ]),
        ]),
        actions: [
          IconButton(onPressed: _openLocaleSheet, icon: const Icon(Icons.language)),
          IconButton(onPressed: () {}, icon: const Icon(Icons.notifications_none)),
        ],
      ),
      body: IndexedStack(index: _tab, children: pages),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateAdPage())).then((_) => _load()),
        backgroundColor: const Color(0xFFFF7A00),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Гузоштани эълон'),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        child: SizedBox(
          height: 64,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _navItem(0, Icons.home_rounded, 'Асосӣ'),
              _navItem(1, Icons.favorite_border, 'Дӯстдошта'),
              const SizedBox(width: 56),
              _navItem(3, Icons.chat_bubble_outline, 'Паёмҳо'),
              _navItem(4, Icons.person_outline, 'Профил'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(int index, IconData icon, String label) {
    final active = _tab == index;
    return InkWell(
      onTap: () => setState(() => _tab = index),
      child: SizedBox(
        width: 58,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: active ? const Color(0xFFFF7A00) : Colors.grey),
          Text(label, style: TextStyle(fontSize: 10, color: active ? const Color(0xFFFF7A00) : Colors.grey)),
        ]),
      ),
    );
  }

  Widget _buildHome() {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            onSubmitted: (v) {
              _search = v;
              _load();
            },
            decoration: InputDecoration(
              hintText: 'Ҷустуҷӯи мол ё хизмат...',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Категорияҳо', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final c = _categories[i];
                return GestureDetector(
                  onTap: () async {
                    setState(() => _loading = true);
                    try {
                      final ads = await Api.ads(categoryId: c['id'] as int);
                      setState(() => _ads = ads);
                    } catch (_) {}
                    setState(() => _loading = false);
                  },
                  child: Container(
                    width: 92,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                        boxShadow: [BoxShadow(color: Colors.black.withOpacity(.04), blurRadius: 8)]),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(categoryIcon(c['icon_name']), color: const Color(0xFFFF7A00), size: 30),
                      const SizedBox(height: 6),
                      Text('${c['name_tg']}'.split(' ').take(2).join(' '),
                          maxLines: 2, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
                    ]),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 18),
          Row(children: [
            const Expanded(child: Text('Эълонҳои нав', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            PopupMenuButton<String>(
              initialValue: _sort,
              onSelected: (v) {
                _sort = v;
                _load();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'new', child: Text('Навтарин')),
                PopupMenuItem(value: 'cheapest', child: Text('Арзонтарин')),
                PopupMenuItem(value: 'expensive', child: Text('Гаронтарин')),
              ],
              child: const Row(children: [Icon(Icons.sort, size: 18), SizedBox(width: 4), Text('Филтр')]),
            ),
          ]),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _ads.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2, childAspectRatio: .72, crossAxisSpacing: 10, mainAxisSpacing: 10,
              ),
              itemBuilder: (_, i) => AdCard(ad: _ads[i]),
            ),
        ],
      ),
    );
  }
}

IconData categoryIcon(dynamic value) {
  switch (value) {
    case 'directions_car': return Icons.directions_car;
    case 'home_work': return Icons.home_work;
    case 'smartphone': return Icons.smartphone;
    case 'computer': return Icons.computer;
    case 'checkroom': return Icons.checkroom;
    case 'chair': return Icons.chair;
    case 'kitchen': return Icons.kitchen;
    case 'build': return Icons.build;
    default: return Icons.category;
  }
}

class AdCard extends StatelessWidget {
  final Map<String, dynamic> ad;
  const AdCard({super.key, required dynamic ad}) : ad = ad as Map<String, dynamic>;

  @override
  Widget build(BuildContext context) {
    final images = ad['images'];
    final imagePath = images is List && images.isNotEmpty ? images.first.toString() : null;
    final imageUrl = imagePath == null ? null : (imagePath.startsWith('http') ? imagePath : '${Api.base}$imagePath');

    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AdDetailsPage(ad: ad))),
      child: Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(.05), blurRadius: 8)]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFFFE7CF),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                image: imageUrl == null ? null : DecorationImage(image: NetworkImage(imageUrl), fit: BoxFit.cover),
              ),
              child: imageUrl == null ? const Icon(Icons.inventory_2_outlined, size: 56, color: Color(0xFFFF7A00)) : null,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${ad['title']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 5),
              Text('${NumberFormat('#,###').format(num.tryParse('${ad['price']}') ?? 0)} сомонӣ',
                  style: const TextStyle(color: Color(0xFFFF7A00), fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('${ad['city'] ?? 'Душанбе'}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class AdDetailsPage extends StatelessWidget {
  final Map<String, dynamic> ad;
  const AdDetailsPage({super.key, required this.ad});

  Future<void> _call() async {
    final phone = '${ad['phone'] ?? '+992711480202'}';
    final uri = Uri.parse('tel:${phone.replaceAll(' ', '')}');
    await launchUrl(uri);
  }

  Future<void> _share() async {
    await Share.share(
      '${ad['title']}\n${NumberFormat('#,###').format(num.tryParse('${ad['price']}') ?? 0)} сомонӣ\n'
      '${ad['city'] ?? ''}\n+992711480202',
      subject: 'АРЗОН МАРКЕТ',
    );
  }

  @override
  Widget build(BuildContext context) {
    final images = ad['images'];
    final imagePath = images is List && images.isNotEmpty ? images.first.toString() : null;
    final imageUrl = imagePath == null ? null : (imagePath.startsWith('http') ? imagePath : '${Api.base}$imagePath');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Маълумоти эълон'),
        actions: [
          IconButton(onPressed: () async {
            if (ad['id'] != null) await Api.toggleFavorite(ad['id'] as int);
          }, icon: const Icon(Icons.favorite_border)),
          IconButton(onPressed: _share, icon: const Icon(Icons.share)),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        AspectRatio(
          aspectRatio: 16 / 10,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: imageUrl == null
                ? Container(
                    color: const Color(0xFFFFE7CF),
                    child: const Icon(Icons.inventory_2_outlined, size: 90, color: Color(0xFFFF7A00)),
                  )
                : Image.network(imageUrl, fit: BoxFit.cover),
          ),
        ),
        const SizedBox(height: 16),
        Text('${ad['title']}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        Text('${NumberFormat('#,###').format(num.tryParse('${ad['price']}') ?? 0)} сомонӣ',
            style: const TextStyle(fontSize: 20, color: Color(0xFFFF7A00), fontWeight: FontWeight.w900)),
        const SizedBox(height: 12),
        Row(children: [
          const Icon(Icons.location_on_outlined, size: 18, color: Colors.grey),
          Text('${ad['city'] ?? 'Душанбе'}', style: const TextStyle(color: Colors.grey)),
        ]),
        const Divider(height: 32),
        const Text('Тавсиф', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text('${ad['description'] ?? 'Маълумоти иловагӣ нест'}'),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _call,
                icon: const Icon(Icons.phone),
                label: const Text('Занг задан'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => ChatPage(ad: ad)));
                },
                icon: const Icon(Icons.chat),
                label: const Text('Паём'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class CreateAdPage extends StatefulWidget {
  const CreateAdPage({super.key});

  @override
  State<CreateAdPage> createState() => _CreateAdPageState();
}

class _CreateAdPageState extends State<CreateAdPage> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _price = TextEditingController();
  final _phone = TextEditingController();
  final _city = TextEditingController(text: 'Душанбе');
  int _category = 16;
  bool _loading = false;
  final List<XFile> _images = [];

  Future<void> _pickImages() async {
    final picker = ImagePicker();
    final files = await picker.pickMultiImage(limit: 6);
    setState(() {
      _images
        ..clear()
        ..addAll(files.take(6));
    });
  }

  Future<void> _submit() async {
    if (_title.text.trim().isEmpty || _price.text.trim().isEmpty || _phone.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ном, нарх ва телефонро пур кунед')));
      return;
    }
    setState(() => _loading = true);
    try {
      final result = await Api.createAd(
        categoryId: _category,
        title: _title.text,
        description: _description.text,
        price: double.parse(_price.text),
        city: _city.text,
        phone: _phone.text,
        images: _images,
      );
      if (!mounted) return;
      final ad = result['ad'] as Map<String, dynamic>;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => PaymentPage(adId: ad['id'] as int)),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Эълони нав')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          OutlinedButton.icon(
            onPressed: _pickImages,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: Text(_images.isEmpty ? 'Илова кардани аксҳо' : '${_images.length} акс интихоб шуд'),
          ),
          if (_images.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: SizedBox(
                height: 90,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: _images.map((file) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(File(file.path), width: 120, height: 90, fit: BoxFit.cover),
                    ),
                  )).toList(),
                ),
              ),
            ),
          const SizedBox(height: 12),
          _field(_title, 'Номи мол'),
          const SizedBox(height: 12),
          _field(_description, 'Тавсиф', maxLines: 4),
          const SizedBox(height: 12),
          _field(_price, 'Нарх, сомонӣ', keyboardType: TextInputType.number),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            value: _category,
            decoration: const InputDecoration(labelText: 'Категория', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 1, child: Text('Мошин ва нақлиёт')),
              DropdownMenuItem(value: 2, child: Text('Хона ва амвол')),
              DropdownMenuItem(value: 3, child: Text('Телефон ва планшет')),
              DropdownMenuItem(value: 4, child: Text('Компютер ва техника')),
              DropdownMenuItem(value: 5, child: Text('Либос')),
              DropdownMenuItem(value: 6, child: Text('Пойафзол')),
              DropdownMenuItem(value: 7, child: Text('Мебел')),
              DropdownMenuItem(value: 8, child: Text('Асбобҳои рӯзгор')),
              DropdownMenuItem(value: 9, child: Text('Кор')),
              DropdownMenuItem(value: 10, child: Text('Хизматрасонӣ')),
              DropdownMenuItem(value: 11, child: Text('Ҳайвонот')),
              DropdownMenuItem(value: 12, child: Text('Молҳои кӯдакона')),
              DropdownMenuItem(value: 13, child: Text('Варзиш')),
              DropdownMenuItem(value: 14, child: Text('Зебоӣ ва саломатӣ')),
              DropdownMenuItem(value: 15, child: Text('Молҳои чинӣ')),
              DropdownMenuItem(value: 16, child: Text('Дигар молҳо')),
            ],
            onChanged: (v) => setState(() => _category = v ?? 16),
          ),
          const SizedBox(height: 12),
          _field(_city, 'Шаҳр / минтақа'),
          const SizedBox(height: 12),
          _field(_phone, 'Рақами телефон', keyboardType: TextInputType.phone),
          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: _loading ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF7A00),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(52),
            ),
            child: _loading
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text('Идома ва пардохт'),
          ),
        ],
      ),
    );
  }

  Widget _field(TextEditingController c, String label, {int maxLines = 1, TextInputType? keyboardType}) {
    return TextField(
      controller: c,
      maxLines: maxLines,
      keyboardType: keyboardType,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
    );
  }
}

class PaymentPage extends StatefulWidget {
  final int adId;
  const PaymentPage({super.key, required this.adId});

  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  String _bank = 'Душанбе Сити';
  XFile? _receipt;
  bool _loading = false;

  Future<void> _pickReceipt() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery);
    setState(() => _receipt = f);
  }

  Future<void> _submit() async {
    setState(() => _loading = true);
    try {
      await Api.submitPayment(adId: widget.adId, bank: _bank, receipt: _receipt);
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Пардохт фиристода шуд'),
          content: const Text('Пас аз санҷиш аз ҷониби администратор эълон фаъол мешавад.'),
          actions: [TextButton(onPressed: () => Navigator.popUntil(context, (route) => route.isFirst), child: const Text('OK'))],
        ),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  class ChatPage extends StatefulWidget {
    final Map<String, dynamic> ad;
    const ChatPage({super.key, required this.ad});

    @override
    State<ChatPage> createState() => _ChatPageState();
  }

  class _ChatPageState extends State<ChatPage> {
    final _text = TextEditingController();
    final List<String> _messages = [];

    Future<void> _send() async {
      if (_text.text.trim().isEmpty) return;
      final text = _text.text.trim();
      setState(() {
        _messages.insert(0, text);
        _text.clear();
      });
    }

    @override
    Widget build(BuildContext context) {
      return Scaffold(
        appBar: AppBar(title: Text('${widget.ad['title']}')),
        body: Column(children: [
          Expanded(
            child: _messages.isEmpty
                ? const Center(child: Text('Паёми аввалро нависед'))
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length,
                    itemBuilder: (_, i) => Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF7A00),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(_messages[i], style: const TextStyle(color: Colors.white)),
                      ),
                    ),
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _text,
                    decoration: const InputDecoration(hintText: 'Паём...', border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _send,
                  icon: const Icon(Icons.send),
                  style: IconButton.styleFrom(backgroundColor: const Color(0xFFFF7A00)),
                ),
              ]),
            ),
          ),
        ]),
      );
    }
  }

  class FavoritesPage extends StatefulWidget {
    const FavoritesPage({super.key});

    @override
    State<FavoritesPage> createState() => _FavoritesPageState();
  }

  class _FavoritesPageState extends State<FavoritesPage> {
    bool _loading = true;
    List<dynamic> _items = [];

    @override
    void initState() {
      super.initState();
      _load();
    }

    Future<void> _load() async {
      setState(() => _loading = true);
      try {
        _items = await Api.favorites();
      } catch (_) {
        _items = [];
      }
      if (mounted) setState(() => _loading = false);
    }

    @override
    Widget build(BuildContext context) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Дӯстдоштаҳо', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_items.isEmpty)
              const Padding(padding: EdgeInsets.only(top: 80), child: Center(child: Text('Эълонҳои дӯстдошта ҳанӯз нестанд')))
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _items.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  childAspectRatio: .72,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemBuilder: (_, i) => AdCard(ad: _items[i]),
              ),
          ],
        ),
      );
    }
  }

  class MessagesPage extends StatefulWidget {
    const MessagesPage({super.key});

    @override
    State<MessagesPage> createState() => _MessagesPageState();
  }

  class _MessagesPageState extends State<MessagesPage> {
    @override
    Widget build(BuildContext context) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.chat_bubble_outline, size: 64, color: Color(0xFFFF7A00)),
            SizedBox(height: 12),
            Text('Паёмҳои дохилӣ', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            SizedBox(height: 6),
            Text('Аз саҳифаи эълон тугмаи «Паём»-ро истифода баред.', textAlign: TextAlign.center),
          ]),
        ),
      );
    }
  }

  class ProfilePage extends StatefulWidget {
    const ProfilePage({super.key});

    @override
    State<ProfilePage> createState() => _ProfilePageState();
  }

  class _ProfilePageState extends State<ProfilePage> {
    Map<String, dynamic>? _user;
    List<dynamic> _myAds = [];
    List<dynamic> _payments = [];
    bool _loading = true;

    @override
    void initState() {
      super.initState();
      _load();
    }

    Future<void> _load() async {
      setState(() => _loading = true);
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('user');
      if (raw != null) _user = jsonDecode(raw);
      try {
        _myAds = await Api.myAds();
        _payments = await Api.payments();
      } catch (_) {}
      if (mounted) setState(() => _loading = false);
    }

    Future<void> _logout() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('token');
      await prefs.remove('user');
      setState(() => _user = null);
    }

    @override
    Widget build(BuildContext context) {
      if (_loading) return const Center(child: CircularProgressIndicator());
      if (_user == null) return AuthPage(onDone: _load);

      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Row(children: [
            const CircleAvatar(
              radius: 32,
              backgroundColor: Color(0xFFFF7A00),
              child: Icon(Icons.person, size: 38, color: Colors.white),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_user!['full_name']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                Text('${_user!['phone']}', style: const TextStyle(color: Colors.grey)),
              ]),
            ),
            IconButton(onPressed: _logout, icon: const Icon(Icons.logout)),
          ]),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: _stat('Эълонҳои ман', '${_myAds.length}')),
            const SizedBox(width: 10),
            Expanded(child: _stat('Пардохтҳо', '${_payments.length}')),
          ]),
          const SizedBox(height: 16),
          const Text('Эълонҳои ман', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (_myAds.isEmpty)
            const Card(child: ListTile(title: Text('Эълонҳо ҳанӯз нестанд')))
          else
            ..._myAds.map((ad) => Card(
              child: ListTile(
                title: Text('${ad['title']}'),
                subtitle: Text('${ad['status']} • ${ad['city']}'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {},
                ),
              ),
            )),
          const SizedBox(height: 12),
          const Text('Таърихи пардохт', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (_payments.isEmpty)
            const Card(child: ListTile(title: Text('Пардохтҳо ҳанӯз нестанд')))
          else
            ..._payments.map((p) => Card(
              child: ListTile(
                leading: const Icon(Icons.receipt_long, color: Color(0xFFFF7A00)),
                title: Text('${p['amount']} сомонӣ'),
                subtitle: Text('${p['bank_name']} • ${p['status']}'),
              ),
            )),
        ]),
      );
    }

    Widget _stat(String label, String value) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(children: [
            Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFFFF7A00))),
            Text(label, style: const TextStyle(fontSize: 12)),
          ]),
        ),
      );
    }
  }

  class AuthPage extends StatefulWidget {
    final Future<void> Function() onDone;
    const AuthPage({super.key, required this.onDone});

    @override
    State<AuthPage> createState() => _AuthPageState();
  }

  class _AuthPageState extends State<AuthPage> {
    bool _login = true;
    bool _loading = false;
    final _name = TextEditingController();
    final _phone = TextEditingController();
    final _password = TextEditingController();
    final _city = TextEditingController(text: 'Душанбе');

    Future<void> _submit() async {
      setState(() => _loading = true);
      try {
        final data = _login
            ? await Api.login(_phone.text.trim(), _password.text)
            : await Api.register(_name.text.trim(), _phone.text.trim(), _password.text, _city.text.trim());
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('token', data['token']);
        await prefs.setString('user', jsonEncode(data['user']));
        await widget.onDone();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    }

    @override
    Widget build(BuildContext context) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 24),
          const Icon(Icons.account_circle, size: 78, color: Color(0xFFFF7A00)),
          const SizedBox(height: 12),
          Text(_login ? 'Воридшавӣ' : 'Сабти ном',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
          const SizedBox(height: 24),
          if (!_login) ...[
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Ном', border: OutlineInputBorder())),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Рақами телефон', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Парол', border: OutlineInputBorder()),
          ),
          if (!_login) ...[
            const SizedBox(height: 12),
            TextField(controller: _city, decoration: const InputDecoration(labelText: 'Шаҳр', border: OutlineInputBorder())),
          ],
          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: _loading ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF7A00),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(52),
            ),
            child: _loading
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : Text(_login ? 'Ворид шудан' : 'Сабти ном'),
          ),
          TextButton(
            onPressed: () => setState(() => _login = !_login),
            child: Text(_login ? 'Ҳисоби нав? Сабти ном' : 'Ҳисоб доред? Ворид шавед'),
          ),
        ],
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Пардохти эълон')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Нархи ҷойгиркунӣ', style: TextStyle(color: Colors.grey)),
              const SizedBox(height: 6),
              const Text('25 сомонӣ', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Color(0xFFFF7A00))),
              const SizedBox(height: 12),
              const Text('Ба рақам:', style: TextStyle(fontWeight: FontWeight.w700)),
              SelectableText('+992711480202', style: Theme.of(context).textTheme.titleLarge),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          value: _bank,
          decoration: const InputDecoration(labelText: 'Бонк', border: OutlineInputBorder()),
          items: const [
            'Душанбе Сити', 'Алиф', 'Эсхата', 'Спитамен', 'IBT', 'Ҳумо',
          ].map((b) => DropdownMenuItem(value: b, child: Text(b))).toList(),
          onChanged: (v) => setState(() => _bank = v ?? _bank),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _pickReceipt,
          icon: const Icon(Icons.receipt_long),
          label: Text(_receipt == null ? 'Фиристодани расиди пардохт' : 'Расид интихоб шуд'),
        ),
        const SizedBox(height: 16),
        const Text(
          'Пардохти устувор: интегратсияҳои расмии API-и бонкҳоро пеш аз кор истифода кардани даромад додани раками шохиси иҷозатномавӣ талаб мекунанд.',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: _loading ? null : _submit,
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF7A00), foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(52)),
          child: _loading ? const CircularProgressIndicator(color: Colors.white) : const Text('Тасдиқи фиристодани расид'),
        ),
      ]),
    );
  }
}
