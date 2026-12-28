import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

const apiBase = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://api.arzon-market.tj',
);

void main() {
  runApp(const ArzonMarketApp());
}

class ArzonMarketApp extends StatefulWidget {
  const ArzonMarketApp({super.key});

  @override
  State<ArzonMarketApp> createState() => _ArzonMarketAppState();
}

class _ArzonMarketAppState extends State<ArzonMarketApp> {
  Locale locale = const Locale('tg');

  @override
  void initState() {
    super.initState();
    loadLocale();
  }

  Future<void> loadLocale() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => locale = Locale(prefs.getString('locale') ?? 'tg'));
  }

  Future<void> setLocale(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('locale', code);
    setState(() => locale = Locale(code));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'АРЗОН МАРКЕТ',
      locale: locale,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF7F7F7),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFFF7A00)),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
        ),
      ),
      home: HomePage(onLocaleChanged: setLocale),
    );
  }

class Api {
  static String get base => apiBase.replaceAll(RegExp(r'/+$'), '');

  static Future<Map<String, String>> authHeaders() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  static Future<List<dynamic>> ads({String? query, int? categoryId, String? sort}) async {
    final params = <String, String>{};
    if (query != null && query.isNotEmpty) params['q'] = query;
    if (categoryId != null) params['category_id'] = '$categoryId';
    if (sort != null) params['sort'] = sort;
    final uri = Uri.parse('$base/api/ads').replace(queryParameters: params);
    final response = await http.get(uri);
    if (response.statusCode != 200) throw 'Сервер дастрас нест';
    return jsonDecode(response.body) as List<dynamic>;
  }

  static Future<List<dynamic>> categories() async {
    final response = await http.get(Uri.parse('$base/api/categories'));
    if (response.statusCode != 200) throw 'Категорияҳо ёфт нашуданд';
    return jsonDecode(response.body) as List<dynamic>;
  }

  static Future<Map<String, dynamic>> login(String phone, String password) async {
    final response = await http.post(
      Uri.parse('$base/api/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'phone': phone, 'password': password}),
    );
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200) throw data['error'] ?? 'Хатогии воридшавӣ';
    return data;
  }

  static Future<Map<String, dynamic>> register(
    String name,
    String phone,
    String password,
    String city,
  ) async {
    final response = await http.post(
      Uri.parse('$base/api/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'full_name': name,
        'phone': phone,
        'password': password,
        'city': city,
      }),
    );
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200) throw data['error'] ?? 'Хатогии сабти ном';
    return data;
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
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    final request = http.MultipartRequest('POST', Uri.parse('$base/api/ads'))
      ..headers['Authorization'] = 'Bearer $token'
      ..fields.addAll({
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
    final result = await http.Response.fromStream(await request.send());
    final data = jsonDecode(result.body) as Map<String, dynamic>;
    if (result.statusCode != 200) throw data['error'] ?? 'Хатогии эълон';
    return data;
  }

  static Future<List<dynamic>> myAds() async {
    final response = await http.get(
      Uri.parse('$base/api/my-ads'),
      headers: await authHeaders(),
    );
    if (response.statusCode != 200) throw 'Иҷозат нест';
    return jsonDecode(response.body) as List<dynamic>;
  }

  static Future<List<dynamic>> favorites() async {
    final response = await http.get(
      Uri.parse('$base/api/favorites'),
      headers: await authHeaders(),
    );
    if (response.statusCode != 200) throw 'Иҷозат нест';
    return jsonDecode(response.body) as List<dynamic>;
  }

  static Future<void> toggleFavorite(int adId) async {
    await http.post(
      Uri.parse('$base/api/favorites/$adId'),
      headers: await authHeaders(),
    );
  }

  static Future<void> submitPayment({
    required int adId,
    required String bank,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    final request = http.MultipartRequest('POST', Uri.parse('$base/api/payments'))
      ..headers['Authorization'] = 'Bearer $token'
      ..fields['ad_id'] = '$adId'
      ..fields['bank_name'] = bank;
    final response = await http.Response.fromStream(await request.send());
    if (response.statusCode != 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      throw data['error'] ?? 'Хатогии пардохт';
    }
  }
}

class HomePage extends StatefulWidget {
  final Future<void> Function(String code) onLocaleChanged;

  const HomePage({super.key, required this.onLocaleChanged});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;
  bool loading = true;
  List<dynamic> adsList = [];
  List<dynamic> categoriesList = [];
  String search = '';
  String sort = 'new';

  final demoAds = const [
    {
      'id': 1,
      'title': 'iPhone 15 Pro',
      'price': 7800,
      'city': 'Душанбе',
      'description': 'Ҳолати аъло, гарантия мавҷуд',
      'phone': '+992900000001',
      'images': <dynamic>[],
    },
    {
      'id': 2,
      'title': 'Хона дар Фирдавсӣ',
      'price': 950000,
      'city': 'Душанбе',
      'description': '3 хона, хеле хоҷа',
      'phone': '+992900000002',
      'images': <dynamic>[],
    },
  ];

  final demoCategories = const [
    {'id': 1, 'name_tg': 'Мошин ва нақлиёт'},
    {'id': 2, 'name_tg': 'Хона ва амвол'},
    {'id': 3, 'name_tg': 'Телефон ва планшет'},
    {'id': 4, 'name_tg': 'Компютер ва техника'},
    {'id': 5, 'name_tg': 'Либос'},
    {'id': 7, 'name_tg': 'Мебел'},
    {'id': 8, 'name_tg': 'Асбобҳои рӯзгор'},
    {'id': 10, 'name_tg': 'Хизматрасонӣ'},
  ];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final data = await Api.ads(query: search, sort: sort == 'new' ? null : sort);
      final cats = await Api.categories();
      setState(() {
        adsList = data;
        categoriesList = cats;
      });
    } catch (_) {
      setState(() {
        adsList = demoAds;
        categoriesList = demoCategories;
      });
    }
    if (mounted) setState(() => loading = false);
  }

  void showLanguages() {
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            ListTile(title: Text('🇹🇯 Тоҷикӣ'), onTap: null),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      buildHome(),
      const FavoritesPage(),
      const MessagesPage(),
      const ProfilePage(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            CircleAvatar(
              backgroundColor: Color(0xFFFF7A00),
              child: Icon(Icons.local_offer, color: Colors.white),
            ),
            SizedBox(width: 10),
            Text(
              'АРЗОН МАРКЕТ',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () {
              showModalBottomSheet(
                context: context,
                builder: (_) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final item in const [
                        ('tg', '🇹🇯 Тоҷикӣ'),
                        ('ru', '🇷🇺 Русский'),
                        ('en', '🇬🇧 English'),
                        ('zh', '🇨🇳 中文'),
                      ])
                        ListTile(
                          title: Text(item.$2),
                          onTap: () async {
                            await widget.onLocaleChanged(item.$1);
                            if (context.mounted) Navigator.pop(context);
                          },
                        ),
                    ],
                  ),
                ),
              );
            },
            icon: const Icon(Icons.language),
          ),
        ],
      ),
      body: IndexedStack(index: tab, children: pages),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CreateAdPage()),
          );
          load();
        },
        backgroundColor: const Color(0xFFFF7A00),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Гузоштани эълон'),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        child: SizedBox(
          height: 64,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              navItem(0, Icons.home, 'Асосӣ'),
              navItem(1, Icons.favorite_border, 'Дӯстдошта'),
              const SizedBox(width: 48),
              navItem(2, Icons.chat_bubble_outline, 'Паёмҳо'),
              navItem(3, Icons.person_outline, 'Профил'),
            ],
          ),
        ),
      ),
    );
  }

  Widget navItem(int index, IconData icon, String label) {
    final active = tab == index;
    return InkWell(
      onTap: () => setState(() => tab = index),
      child: SizedBox(
        width: 58,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: active ? const Color(0xFFFF7A00) : Colors.grey),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: active ? const Color(0xFFFF7A00) : Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildHome() {
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            onSubmitted: (value) {
              search = value;
              load();
            },
            decoration: InputDecoration(
              hintText: 'Ҷустуҷӯи мол ё хизмат...',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Категорияҳо',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 86,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: categoriesList.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, index) {
                final category = categoriesList[index] as Map<String, dynamic>;
                return GestureDetector(
                  onTap: () async {
                    setState(() => loading = true);
                    try {
                      adsList = await Api.ads(categoryId: category['id'] as int);
                    } catch (_) {}
                    setState(() => loading = false);
                  },
                  child: Container(
                    width: 92,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.category,
                          color: Color(0xFFFF7A00),
                          size: 28,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${category['name_tg']}',
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Эълонҳои нав',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (loading)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: adsList.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.72,
              ),
              itemBuilder: (_, index) {
                final ad = adsList[index] as Map<String, dynamic>;
                return AdCard(ad: ad);
              },
            ),
        ],
      ),
    );
  }
}

class AdCard extends StatelessWidget {
  final Map<String, dynamic> ad;

  const AdCard({super.key, required this.ad});

  @override
  Widget build(BuildContext context) {
    final images = ad['images'];
    final imagePath = images is List && images.isNotEmpty ? '${images.first}' : null;
    final imageUrl = imagePath == null
        ? null
        : imagePath.startsWith('http')
            ? imagePath
            : '${Api.base}$imagePath';

    return InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => AdDetailsPage(ad: ad)),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                child: Container(
                  width: double.infinity,
                  color: const Color(0xFFFFE7CF),
                  child: imageUrl == null
                      ? const Icon(
                          Icons.inventory_2_outlined,
                          size: 56,
                          color: Color(0xFFFF7A00),
                        )
                      : Image.network(imageUrl, fit: BoxFit.cover),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${ad['title']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${ad['price']} сомонӣ',
                    style: const TextStyle(
                      color: Color(0xFFFF7A00),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${ad['city'] ?? 'Душанбе'}',
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AdDetailsPage extends StatelessWidget {
  final Map<String, dynamic> ad;

  const AdDetailsPage({super.key, required this.ad});

  Future<void> callSeller() async {
    final phone = '${ad['phone'] ?? '+992711480202'}';
    await launchUrl(Uri.parse('tel:${phone.replaceAll(' ', '')}'));
  }

  Future<void> shareAd() async {
    await Share.share(
      '${ad['title']}\n${ad['price']} сомонӣ\n${ad['city'] ?? ''}',
      subject: 'АРЗОН МАРКЕТ',
    );
  }

  @override
  Widget build(BuildContext context) {
    final images = ad['images'];
    final imagePath = images is List && images.isNotEmpty ? '${images.first}' : null;
    final imageUrl = imagePath == null
        ? null
        : imagePath.startsWith('http')
            ? imagePath
            : '${Api.base}$imagePath';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Маълумоти эълон'),
        actions: [
          IconButton(
            onPressed: () async {
              if (ad['id'] != null) {
                await Api.toggleFavorite(ad['id'] as int);
              }
            },
            icon: const Icon(Icons.favorite_border),
          ),
          IconButton(onPressed: shareAd, icon: const Icon(Icons.share)),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AspectRatio(
            aspectRatio: 16 / 10,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: imageUrl == null
                  ? Container(
                      color: const Color(0xFFFFE7CF),
                      child: const Icon(
                        Icons.inventory_2_outlined,
                        size: 90,
                        color: Color(0xFFFF7A00),
                      ),
                    )
                  : Image.network(imageUrl, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '${ad['title']}',
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          Text(
            '${ad['price']} сомонӣ',
            style: const TextStyle(
              fontSize: 20,
              color: Color(0xFFFF7A00),
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.location_on_outlined, size: 18, color: Colors.grey),
              Text(
                '${ad['city'] ?? 'Душанбе'}',
                style: const TextStyle(color: Colors.grey),
              ),
            ],
          ),
          const Divider(height: 32),
          const Text(
            'Тавсиф',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text('${ad['description'] ?? 'Маълумоти иловагӣ нест'}'),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: callSeller,
                  icon: const Icon(Icons.phone),
                  label: const Text('Занг задан'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => ChatPage(ad: ad)),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF7A00),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.chat),
                  label: const Text('Паём'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChatPage extends StatefulWidget {
  final Map<String, dynamic> ad;

  const ChatPage({super.key, required this.ad});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final controller = TextEditingController();
  final messages = <String>[];

  void sendMessage() {
    final text = controller.text.trim();
    if (text.isEmpty) return;
    setState(() {
      messages.insert(0, text);
      controller.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.ad['title']}')),
      body: Column(
        children: [
          Expanded(
            child: messages.isEmpty
                ? const Center(child: Text('Паёми аввалро нависед'))
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(16),
                    itemCount: messages.length,
                    itemBuilder: (_, index) => Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF7A00),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          messages[index],
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      decoration: const InputDecoration(
                        hintText: 'Паём...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: sendMessage,
                    icon: const Icon(Icons.send),
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFFFF7A00),
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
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
  final title = TextEditingController();
  final description = TextEditingController();
  final price = TextEditingController();
  final city = TextEditingController(text: 'Душанбе');
  final phone = TextEditingController();
  int category = 16;
  bool loading = false;
  final images = <XFile>[];

  Future<void> pickImages() async {
    final files = await ImagePicker().pickMultiImage();
    setState(() {
      images
        ..clear()
        ..addAll(files.take(6));
    });
  }

  Future<void> submit() async {
    if (title.text.isEmpty || price.text.isEmpty || phone.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ном, нарх ва телефонро пур кунед')),
      );
      return;
    }
    setState(() => loading = true);
    try {
      final result = await Api.createAd(
        categoryId: category,
        title: title.text,
        description: description.text,
        price: double.parse(price.text),
        city: city.text,
        phone: phone.text,
        images: images,
      );
      if (!mounted) return;
      final ad = result['ad'] as Map<String, dynamic>;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => PaymentPage(adId: ad['id'] as int),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$error')),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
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
            onPressed: pickImages,
            icon: const Icon(Icons.add_photo_alternate),
            label: Text(
              images.isEmpty
                  ? 'Илова кардани аксҳо'
                  : '${images.length} акс интихоб шуд',
            ),
          ),
          const SizedBox(height: 12),
          input(title, 'Номи мол'),
          const SizedBox(height: 12),
          input(description, 'Тавсиф', maxLines: 4),
          const SizedBox(height: 12),
          input(price, 'Нарх, сомонӣ', number: true),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            value: category,
            decoration: const InputDecoration(
              labelText: 'Категория',
              border: OutlineInputBorder(),
            ),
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
            onChanged: (value) => setState(() => category = value ?? 16),
          ),
          const SizedBox(height: 12),
          input(city, 'Шаҳр / минтақа'),
          const SizedBox(height: 12),
          input(phone, 'Рақами телефон', phone: true),
          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: loading ? null : submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF7A00),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(52),
            ),
            child: loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Text('Идома ва пардохт'),
          ),
        ],
      ),
    );
  }

  Widget input(
    TextEditingController controller,
    String label, {
    int maxLines = 1,
    bool number = false,
    bool phone = false,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: number
          ? TextInputType.number
          : phone
              ? TextInputType.phone
              : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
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
  String bank = 'Душанбе Сити';
  bool loading = false;

  Future<void> submit() async {
    setState(() => loading = true);
    try {
      await Api.submitPayment(adId: widget.adId, bank: bank);
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Пардохт фиристода шуд'),
          content: const Text(
            'Пас аз санҷиш аз ҷониби администратор эълон фаъол мешавад.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.popUntil(
                context,
                (route) => route.isFirst,
              ),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$error')),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Пардохти эълон')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Нархи ҷойгиркунӣ', style: TextStyle(color: Colors.grey)),
                  const SizedBox(height: 6),
                  const Text(
                    '25 сомонӣ',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFF7A00),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text('Ба рақам:', style: TextStyle(fontWeight: FontWeight.w700)),
                  SelectableText(
                    '+992711480202',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: bank,
            decoration: const InputDecoration(
              labelText: 'Бонк',
              border: OutlineInputBorder(),
            ),
            items: const [
              'Душанбе Сити',
              'Алиф',
              'Эсхата',
              'Спитамен',
              'IBT',
              'Ҳумо',
            ].map((item) => DropdownMenuItem(value: item, child: Text(item))).toList(),
            onChanged: (value) => setState(() => bank = value ?? bank),
          ),
          const SizedBox(height: 16),
          const Text(
            'Пардохти расмӣ: API-и бонкҳоро пас аз гирифтани мазмунҳои иҷозатномавӣ истифода баред.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: loading ? null : submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF7A00),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(52),
            ),
            child: loading
                ? const CircularProgressIndicator(color: Colors.white)
                : const Text('Тасдиқи фиристодани дархост'),
          ),
        ],
      ),
    );
  }
}

class FavoritesPage extends StatefulWidget {
  const FavoritesPage({super.key});

  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
    bool loading = true;
    List<dynamic> items = [];

    @override
    void initState() {
      super.initState();
      load();
    }

    Future<void> load() async {
      setState(() => loading = true);
      try {
        items = await Api.favorites();
      } catch (_) {
        items = [];
      }
      if (mounted) setState(() => loading = false);
    }

    @override
    Widget build(BuildContext context) {
      return RefreshIndicator(
        onRefresh: load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Дӯстдоштаҳо',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            if (loading)
              const Center(child: CircularProgressIndicator())
            else if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 80),
                child: Center(child: Text('Эълонҳои дӯстдошта нестанд')),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: items.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.72,
                ),
                itemBuilder: (_, index) => AdCard(
                  ad: items[index] as Map<String, dynamic>,
                ),
              ),
          ],
        ),
      );
    }
  }

  class MessagesPage extends StatelessWidget {
    const MessagesPage({super.key});

    @override
    Widget build(BuildContext context) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.chat_bubble_outline,
                size: 64,
                color: Color(0xFFFF7A00),
              ),
              SizedBox(height: 12),
              Text(
                'Паёмҳои дохилӣ',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              SizedBox(height: 6),
              Text(
                'Аз саҳифаи эълон тугмаи «Паём»-ро истифода баред.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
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
    Map<String, dynamic>? user;
    List<dynamic> myAds = [];
    bool loading = true;

    @override
    void initState() {
      super.initState();
      load();
    }

    Future<void> load() async {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('user');
      setState(() {
        user = raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
        loading = false;
      });
      if (user != null) {
        try {
          myAds = await Api.myAds();
          if (mounted) setState(() {});
        } catch (_) {}
      }
    }

    Future<void> logout() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('token');
      await prefs.remove('user');
      setState(() => user = null);
    }

    @override
    Widget build(BuildContext context) {
      if (loading) return const Center(child: CircularProgressIndicator());
      if (user == null) return AuthPage(onDone: load);

      return RefreshIndicator(
        onRefresh: load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                const CircleAvatar(
                  radius: 32,
                  backgroundColor: Color(0xFFFF7A00),
                  child: Icon(Icons.person, size: 38, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${user!['full_name']}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        '${user!['phone']}',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                IconButton(onPressed: logout, icon: const Icon(Icons.logout)),
              ],
            ),
            const SizedBox(height: 18),
            Card(
              child: ListTile(
                leading: const Icon(
                  Icons.inventory_2_outlined,
                  color: Color(0xFFFF7A00),
                ),
                title: const Text('Эълонҳои ман'),
                trailing: Text('${myAds.length}'),
              ),
            ),
            const SizedBox(height: 12),
            if (myAds.isEmpty)
              const Card(
                child: ListTile(title: Text('Эълонҳо ҳанӯз нестанд')),
              )
            else
              ...myAds.map(
                (ad) => Card(
                  child: ListTile(
                    title: Text('${ad['title']}'),
                    subtitle: Text('${ad['status']} • ${ad['city']}'),
                  ),
                ),
              ),
          ],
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
    bool loginMode = true;
    bool loading = false;
    final name = TextEditingController();
    final phone = TextEditingController();
    final password = TextEditingController();
    final city = TextEditingController(text: 'Душанбе');

    Future<void> submit() async {
      setState(() => loading = true);
      try {
        final data = loginMode
            ? await Api.login(phone.text.trim(), password.text)
            : await Api.register(
                name.text.trim(),
                phone.text.trim(),
                password.text,
                city.text.trim(),
              );
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('token', data['token'] as String);
        await prefs.setString(
          'user',
          jsonEncode(data['user']),
        );
        await widget.onDone();
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$error')),
          );
        }
      } finally {
        if (mounted) setState(() => loading = false);
      }
    }

    @override
    Widget build(BuildContext context) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 24),
          const Icon(
            Icons.account_circle,
            size: 78,
            color: Color(0xFFFF7A00),
          ),
          const SizedBox(height: 12),
          Text(
            loginMode ? 'Воридшавӣ' : 'Сабти ном',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 24),
          if (!loginMode) ...[
            TextField(
              controller: name,
              decoration: const InputDecoration(
                labelText: 'Ном',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Рақами телефон',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: password,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Парол',
              border: OutlineInputBorder(),
            ),
          ),
          if (!loginMode) ...[
            const SizedBox(height: 12),
            TextField(
              controller: city,
              decoration: const InputDecoration(
                labelText: 'Шаҳр',
                border: OutlineInputBorder(),
              ),
            ),
          ],
          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: loading ? null : submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF7A00),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(52),
            ),
            child: loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : Text(loginMode ? 'Ворид шудан' : 'Сабти ном'),
          ),
          TextButton(
            onPressed: () => setState(() => loginMode = !loginMode),
            child: Text(
              loginMode
                  ? 'Ҳисоби нав? Сабти ном'
                  : 'Ҳисоб доред? Ворид шавед',
            ),
          ),
        ],
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Пардохти эълон')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Нархи ҷойгиркунӣ',
                    style: TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '25 сомонӣ',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFF7A00),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Ба рақам:',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  SelectableText(
                    '+992711480202',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: bank,
            decoration: const InputDecoration(
              labelText: 'Бонк',
              border: OutlineInputBorder(),
            ),
            items: const [
              'Душанбе Сити',
              'Алиф',
              'Эсхата',
              'Спитамен',
              'IBT',
              'Ҳумо',
            ].map((item) {
              return DropdownMenuItem(value: item, child: Text(item));
            }).toList(),
            onChanged: (value) => setState(() => bank = value ?? bank),
          ),
          const SizedBox(height: 16),
          const Text(
            'Пардохти расмӣ: интегратсияҳои API-и бонкҳо пас аз гирифтани мазмунҳои иҷозатномавӣ фаъол мешаванд.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: loading ? null : submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF7A00),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(52),
            ),
            child: loading
                ? const CircularProgressIndicator(color: Colors.white)
                : const Text('Тасдиқи фиристодани дархост'),
          ),
        ],
      ),
    );
  }
}
