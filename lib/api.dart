import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'config.dart';

// =====================================================================
// এরর
// =====================================================================

/// API থেকে আসা যেকোনো সমস্যা। message সবসময় ইউজারকে দেখানোর মতো বাংলা।
class ApiException implements Exception {
  ApiException(this.message, {this.status = 0, this.code, this.field, this.data = const {}});

  final String message;
  final int status;       // HTTP status (0 = নেটওয়ার্ক সমস্যা)
  final String? code;     // সার্ভারের code, যেমন daily_limit, pending_exists
  final String? field;    // কোন ঘরে ভুল (ফর্মের জন্য)
  final Map<String, dynamic> data;

  bool get isNetwork => status == 0;
  bool get isUnauthorized => status == 401;
  bool get isMaintenance => status == 503;

  @override
  String toString() => message;
}

// =====================================================================
// মডেল — সার্ভারের JSON থেকে নিরাপদে পড়া (ভুল টাইপ এলে ক্র্যাশ নয়)
// =====================================================================

int _int(dynamic v, [int d = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? double.tryParse(v)?.toInt() ?? d;
  return d;
}

String _str(dynamic v, [String d = '']) => v == null ? d : v.toString();
String? _strN(dynamic v) => v?.toString();
bool _bool(dynamic v) => v == true || v == 1 || v == '1';

Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<dynamic> _list(dynamic v) => v is List ? v : const [];

class User {
  User({required this.id, required this.name, required this.phone, this.email, required this.referCode});

  final int id;
  final String name;
  final String phone;
  final String? email;
  final String referCode;

  factory User.fromJson(Map<String, dynamic> j) => User(
        id: _int(j['id']),
        name: _str(j['name']),
        phone: _str(j['phone']),
        email: _strN(j['email']),
        referCode: _str(j['refer_code']),
      );
}

/// টাকার মান string হিসেবে রাখা হয় ("125.50") — হিসাব সব সার্ভারে।
class Wallet {
  Wallet({
    required this.coins,
    required this.cashAvailable,
    required this.cashHeld,
    required this.cashPaid,
    required this.currency,
    this.todayCoins = 0,
  });

  final int coins;
  final String cashAvailable;
  final String cashHeld;
  final String cashPaid;
  final String currency;
  final int todayCoins;

  factory Wallet.fromJson(Map<String, dynamic> j) => Wallet(
        coins: _int(j['coins']),
        cashAvailable: _str(j['cash_available'], '0.00'),
        cashHeld: _str(j['cash_held'], '0.00'),
        cashPaid: _str(j['cash_paid'], '0.00'),
        currency: _str(j['currency'], 'BDT'),
        todayCoins: _int(j['today_coins']),
      );

  static Wallet empty() =>
      Wallet(coins: 0, cashAvailable: '0.00', cashHeld: '0.00', cashPaid: '0.00', currency: 'BDT');
}

/// সার্ভারের public settings
class AppSettings {
  AppSettings(this.raw);
  final Map<String, dynamic> raw;

  String get appName => _str(raw['app_name'], AppConfig.appName);
  String get currency => _str(raw['currency'], 'BDT');
  String get notice => _str(raw['notice']);
  int get minAppVersion => _int(raw['min_app_version'], 1);
  int get signupBonus => _int(raw['signup_bonus_coins']);
  int get referralBonus => _int(raw['referral_bonus_coins']);
  int get referredBonus => _int(raw['referred_bonus_coins']);
  int get referralUnlockCoins => _int(raw['referral_unlock_coins'], 500);
  int get dailyCheckinCoins => _int(raw['daily_checkin_coins']);
  int get maxDailyCoins => _int(raw['max_daily_coins']);
  bool get convertEnabled => _bool(raw['convert_enabled']);
  int get coinsPerTaka => _int(raw['coins_per_taka'], 100);
  int get minConvertCoins => _int(raw['min_convert_coins']);
  bool get withdrawEnabled => _bool(raw['withdraw_enabled']);
  List<String> get withdrawMethods => _list(raw['withdraw_methods']).map((e) => e.toString()).toList();
  int get minWithdraw => _int(raw['min_withdraw']);
  int get maxWithdraw => _int(raw['max_withdraw']);
  String get withdrawFeePercent => _str(raw['withdraw_fee_percent'], '0');
  String get supportTelegram => _str(raw['support_telegram']);
  String get privacyUrl => _str(raw['privacy_url']);

  bool get needsUpdate => minAppVersion > AppConfig.buildNumber;
}

class TaskItem {
  TaskItem({
    required this.id,
    required this.title,
    this.description,
    required this.type,
    this.url,
    this.icon,
    required this.rewardCoins,
    required this.repeatType,
    required this.minSeconds,
    required this.completed,
  });

  final int id;
  final String title;
  final String? description;
  final String type;        // checkin, link, video, youtube, app_install, custom
  final String? url;
  final String? icon;
  final int rewardCoins;
  final String repeatType;  // once, daily
  final int minSeconds;
  final bool completed;

  /// অ্যাপ থেকে সরাসরি ক্লেইম করা যায় কিনা (সার্ভারের নিয়মের সাথে মিল)
  bool get claimable => type == 'checkin' || type == 'link';

  factory TaskItem.fromJson(Map<String, dynamic> j) => TaskItem(
        id: _int(j['id']),
        title: _str(j['title']),
        description: _strN(j['description']),
        type: _str(j['type']),
        url: _strN(j['url']),
        icon: _strN(j['icon']),
        rewardCoins: _int(j['reward_coins']),
        repeatType: _str(j['repeat_type'], 'once'),
        minSeconds: _int(j['min_seconds']),
        completed: _bool(j['completed']),
      );
}

class Txn {
  Txn({
    required this.id,
    required this.walletType,
    required this.direction,
    required this.amount,
    required this.balanceAfter,
    required this.source,
    this.note,
    required this.createdAt,
  });

  final int id;
  final String walletType;   // coin, cash
  final String direction;    // credit, debit
  final String amount;       // কয়েন হলে "50", টাকা হলে "10.00"
  final String balanceAfter;
  final String source;
  final String? note;
  final String createdAt;

  bool get isCoin => walletType == 'coin';
  bool get isCredit => direction == 'credit';

  /// withdraw_paid ব্যালেন্স কমায় না (held থেকে পাঠানো) — তালিকায় "পাঠানো হয়েছে ✓" দেখাতে হবে
  bool get isPayoutInfo => source == 'withdraw_paid';

  factory Txn.fromJson(Map<String, dynamic> j) => Txn(
        id: _int(j['id']),
        walletType: _str(j['wallet_type']),
        direction: _str(j['direction']),
        amount: _str(j['amount'], '0'),
        balanceAfter: _str(j['balance_after'], '0'),
        source: _str(j['source']),
        note: _strN(j['note']),
        createdAt: _str(j['created_at']),
      );
}

class Withdrawal {
  Withdrawal({
    required this.id,
    required this.amount,
    required this.fee,
    required this.netAmount,
    required this.method,
    required this.accountNumber,
    required this.status,
    this.payoutTxnId,
    this.reason,
    required this.createdAt,
    this.processedAt,
  });

  final int id;
  final String amount;
  final String fee;
  final String netAmount;
  final String method;        // bkash, nagad, rocket
  final String accountNumber;
  final String status;        // pending, approved, paid, rejected
  final String? payoutTxnId;
  final String? reason;
  final String createdAt;
  final String? processedAt;

  factory Withdrawal.fromJson(Map<String, dynamic> j) => Withdrawal(
        id: _int(j['id']),
        amount: _str(j['amount'], '0.00'),
        fee: _str(j['fee'], '0.00'),
        netAmount: _str(j['net_amount'], '0.00'),
        method: _str(j['method']),
        accountNumber: _str(j['account_number']),
        status: _str(j['status']),
        payoutTxnId: _strN(j['payout_txn_id']),
        reason: _strN(j['reason']),
        createdAt: _str(j['created_at']),
        processedAt: _strN(j['processed_at']),
      );
}

class SpinInfo {
  SpinInfo({required this.enabled, required this.dailyLimit, required this.usedToday, required this.leftToday, required this.segments});

  final bool enabled;
  final int dailyLimit;
  final int usedToday;
  final int leftToday;
  final List<int> segments; // চাকার ঘরের কয়েন, ক্রম অনুযায়ী

  factory SpinInfo.fromJson(Map<String, dynamic> j) => SpinInfo(
        enabled: _bool(j['enabled']),
        dailyLimit: _int(j['daily_limit']),
        usedToday: _int(j['used_today']),
        leftToday: _int(j['left_today']),
        segments: _list(j['segments']).map((e) => _int(e)).toList(),
      );

  static SpinInfo disabled() => SpinInfo(enabled: false, dailyLimit: 0, usedToday: 0, leftToday: 0, segments: const []);
}

class SpinResult {
  SpinResult({
    required this.segmentIndex,
    required this.prizeCoins,
    required this.coinsEarned,
    required this.capped,
    required this.coins,
    required this.spinsLeft,
    required this.message,
    required this.duplicate,
  });

  final int segmentIndex;
  final int prizeCoins;
  final int coinsEarned;
  final bool capped;
  final int coins;
  final int spinsLeft;
  final String message;
  final bool duplicate;

  factory SpinResult.fromJson(Map<String, dynamic> j) => SpinResult(
        segmentIndex: _int(j['segment_index']),
        prizeCoins: _int(j['prize_coins']),
        coinsEarned: _int(j['coins_earned']),
        capped: _bool(j['capped']),
        coins: _int(j['coins']),
        spinsLeft: _int(j['spins_left']),
        message: _str(j['message']),
        duplicate: _bool(j['duplicate']),
      );
}

class Dashboard {
  Dashboard({
    required this.user,
    required this.wallet,
    required this.settings,
    required this.tasks,
    required this.referralCount,
    required this.referralCoins,
    this.referralPending = 0,
    this.myReferralPending = false,
    this.myReferralEarned = 0,
    required this.recent,
    required this.spin,
    required this.serverDate,
  });

  final User user;
  final Wallet wallet;
  final AppSettings settings;
  final List<TaskItem> tasks;
  final int referralCount;
  final int referralCoins;
  final int referralPending;
  final bool myReferralPending;
  final int myReferralEarned;
  final List<Txn> recent;
  final SpinInfo spin;
  final String serverDate;

  factory Dashboard.fromJson(Map<String, dynamic> j) {
    final ref = _map(j['referral']);
    final spin = j['spin'];
    return Dashboard(
      user: User.fromJson(_map(j['user'])),
      wallet: Wallet.fromJson(_map(j['wallet'])),
      settings: AppSettings(_map(j['config'])),
      tasks: _list(j['tasks']).map((e) => TaskItem.fromJson(_map(e))).toList(),
      referralCount: _int(ref['count']),
      referralCoins: _int(ref['coins_total']),
      referralPending: _int(ref['pending']),
      myReferralPending: _bool(ref['my_pending']),
      myReferralEarned: _int(ref['my_earned']),
      recent: _list(j['recent_transactions']).map((e) => Txn.fromJson(_map(e))).toList(),
      spin: spin is Map ? SpinInfo.fromJson(_map(spin)) : SpinInfo.disabled(),
      serverDate: _str(j['server_date']),
    );
  }
}

class WalletPage {
  WalletPage({
    required this.wallet,
    required this.items,
    required this.page,
    required this.totalPages,
    required this.total,
    required this.withdrawals,
  });

  final Wallet wallet;
  final List<Txn> items;
  final int page;
  final int totalPages;
  final int total;
  final List<Withdrawal> withdrawals;

  factory WalletPage.fromJson(Map<String, dynamic> j) {
    final t = _map(j['transactions']);
    return WalletPage(
      wallet: Wallet.fromJson(_map(j['wallet'])),
      items: _list(t['items']).map((e) => Txn.fromJson(_map(e))).toList(),
      page: _int(t['page'], 1),
      totalPages: _int(t['total_pages'], 1),
      total: _int(t['total']),
      withdrawals: _list(j['withdrawals']).map((e) => Withdrawal.fromJson(_map(e))).toList(),
    );
  }
}

/// লগইন/রেজিস্টারের ফল
class AuthResult {
  AuthResult(this.user, this.wallet, this.message, {this.referralBonus = false});
  final User user;
  final Wallet wallet;
  final String message;
  final bool referralBonus;
}

// =====================================================================
// API ক্লায়েন্ট
// =====================================================================

class Api {
  Api._();
  static final Api I = Api._();

  static const _kToken = 'auth_token';
  static const _kDevice = 'device_id';
  static const _kOnboarded = 'onboarded';

  static const _uuid = Uuid();

  late SharedPreferences _prefs;
  final http.Client _client = http.Client();

  String? _token;
  late String _deviceId;

  /// লগইন অবস্থা। false হলে main.dart লগইন স্ক্রিনে পাঠায়।
  final ValueNotifier<bool> loggedIn = ValueNotifier<bool>(false);

  bool get hasToken => _token != null;
  String get deviceId => _deviceId;
  bool get onboarded => _prefs.getBool(_kOnboarded) ?? false;
  Future<void> setOnboarded() => _prefs.setBool(_kOnboarded, true);

  /// অ্যাপ চালুর সময় একবার
  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _token = _prefs.getString(_kToken);

    // device_id: প্রথমবার একটা র‍্যান্ডম আইডি বানিয়ে রাখা হয়।
    // (অ্যাপ মুছে আবার ইনস্টল বা "Clear data" করলে নতুন আইডি হবে — জেনে রাখা দরকার)
    final saved = _prefs.getString(_kDevice);
    if (saved != null && RegExp(r'^[A-Za-z0-9._:\-]{8,100}$').hasMatch(saved)) {
      _deviceId = saved;
    } else {
      _deviceId = 'and-${_uuid.v4()}';
      await _prefs.setString(_kDevice, _deviceId);
    }

    loggedIn.value = _token != null;
  }

  /// টাকা/স্পিনের প্রতিটা নতুন অনুরোধের জন্য নতুন key।
  /// নেটওয়ার্ক ফেইলে আবার পাঠালে একই key ব্যবহার করুন।
  String newRequestKey() => _uuid.v4();

  Future<void> _saveToken(String token) async {
    _token = token;
    await _prefs.setString(_kToken, token);
    loggedIn.value = true;
  }

  Future<void> _clearSession() async {
    _token = null;
    await _prefs.remove(_kToken);
    loggedIn.value = false;
  }

  // -------------------------------------------------------------------
  // মূল রিকোয়েস্ট
  // -------------------------------------------------------------------

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool auth = true,
  }) async {
    var uri = Uri.parse(AppConfig.apiBase + path);
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: query);
    }

    final headers = <String, String>{
      'Accept': 'application/json',
      'X-App-Build': '${AppConfig.buildNumber}',
    };
    if (body != null) headers['Content-Type'] = 'application/json; charset=utf-8';
    if (auth && _token != null) headers['Authorization'] = 'Bearer $_token';

    http.Response res;
    try {
      final future = method == 'GET'
          ? _client.get(uri, headers: headers)
          : _client.post(uri, headers: headers, body: jsonEncode(body ?? const {}));
      res = await future.timeout(AppConfig.timeout);
    } on TimeoutException {
      throw ApiException('সার্ভার সাড়া দিচ্ছে না। একটু পর আবার চেষ্টা করুন।');
    } on SocketException {
      throw ApiException('ইন্টারনেট সংযোগ নেই। সংযোগ দেখে আবার চেষ্টা করুন।');
    } on http.ClientException {
      throw ApiException('ইন্টারনেট সংযোগে সমস্যা। আবার চেষ্টা করুন।');
    } on HandshakeException {
      throw ApiException('নিরাপদ সংযোগ তৈরি হয়নি। ফোনের তারিখ-সময় ঠিক আছে কিনা দেখুন।');
    }

    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      data = decoded is Map ? Map<String, dynamic>.from(decoded) : <String, dynamic>{};
    } catch (_) {
      // HTML পেজ (যেমন হোস্টিংয়ের bot-check) বা ভাঙা উত্তর
      data = <String, dynamic>{};
    }

    final ok = data['ok'] == true && res.statusCode >= 200 && res.statusCode < 300;
    if (ok) return data;

    final serverMsg = data['message'] is String ? data['message'] as String : null;

    if (res.statusCode == 401 && auth) {
      await _clearSession();
      throw ApiException(serverMsg ?? 'সেশন শেষ, আবার লগইন করুন।', status: 401, data: data);
    }
    if (res.statusCode == 503) {
      throw ApiException(serverMsg ?? 'সার্ভারের কাজ চলছে, কিছুক্ষণ পর আবার চেষ্টা করুন।', status: 503, data: data);
    }

    throw ApiException(
      serverMsg ?? (data.isEmpty
          ? 'সার্ভার থেকে সঠিক উত্তর আসেনি (${res.statusCode})। একটু পর আবার চেষ্টা করুন।'
          : 'কিছু একটা ভুল হয়েছে (${res.statusCode})।'),
      status: res.statusCode,
      code: data['code'] is String ? data['code'] as String : null,
      field: data['field'] is String ? data['field'] as String : null,
      data: data,
    );
  }

  // -------------------------------------------------------------------
  // অ্যাকাউন্ট
  // -------------------------------------------------------------------
  Future<AuthResult> register({
    required String name,
    required String phone,
    required String password,
    String? email,
    String? referCode,
  }) async {
    final d = await _request('POST', 'register.php', auth: false, body: {
      'name': name,
      'phone': phone,
      'password': password,
      if (email != null && email.isNotEmpty) 'email': email,
      if (referCode != null && referCode.isNotEmpty) 'refer_code': referCode,
      'device_id': _deviceId,
    });
    await _saveToken(_str(d['token']));
    return AuthResult(
      User.fromJson(_map(d['user'])),
      Wallet.fromJson(_map(d['wallet'])),
      _str(d['message']),
      referralBonus: _bool(d['referral_bonus']),
    );
  }

  Future<AuthResult> login({required String phone, required String password}) async {
    final d = await _request('POST', 'login.php', auth: false, body: {
      'phone': phone,
      'password': password,
      'device_id': _deviceId,
    });
    await _saveToken(_str(d['token']));
    return AuthResult(User.fromJson(_map(d['user'])), Wallet.fromJson(_map(d['wallet'])), _str(d['message']));
  }

  /// সার্ভারে টোকেন মোছার চেষ্টা করে; নেট না থাকলেও ফোন থেকে লগআউট হবে
  Future<void> logout() async {
    try {
      if (_token != null) {
        await _request('POST', 'logout.php', body: const {});
      }
    } catch (_) {
      // উপেক্ষা — ফোনের সেশন মুছলেই যথেষ্ট
    }
    await _clearSession();
  }

  // -------------------------------------------------------------------
  // ডাটা
  // -------------------------------------------------------------------
  /// অফারওয়ালের সাইন করা entry link (সার্ভার বানিয়ে দেয়)
  Future<String> offerwallLink(String network) async {
    final d = await _request('GET', 'offerwall_link.php', query: {'network': network});
    final url = d['url'];
    if (url is! String || url.isEmpty) throw ApiException('অফার লিংক পাওয়া যায়নি। পরে আবার চেষ্টা করুন।');
    return url;
  }

  Future<Dashboard> dashboard() async => Dashboard.fromJson(await _request('GET', 'dashboard.php'));

  Future<WalletPage> wallet({int page = 1, String? type}) async {
    final d = await _request('GET', 'wallet.php', query: {
      'page': '$page',
      if (type == 'coin' || type == 'cash') 'type': type!,
    });
    return WalletPage.fromJson(d);
  }

  // -------------------------------------------------------------------
  // আয়
  // -------------------------------------------------------------------

  /// ফেরত: সার্ভারের পুরো উত্তর (coins_earned, coins, today_coins, message)
  Future<Map<String, dynamic>> claimTask(int taskId) =>
      _request('POST', 'claim_task.php', body: {'task_id': taskId});

  Future<SpinResult> spin(String requestKey) async =>
      SpinResult.fromJson(await _request('POST', 'spin.php', body: {'request_key': requestKey}));

  // -------------------------------------------------------------------
  // টাকা
  // -------------------------------------------------------------------

  /// ফেরত: coins_converted, cash_received, wallet, duplicate, message
  Future<Map<String, dynamic>> convert({required int coins, required String requestKey}) =>
      _request('POST', 'convert.php', body: {'coins': coins, 'request_key': requestKey});

  /// ফেরত: withdrawal, wallet, duplicate, message
  Future<Map<String, dynamic>> withdraw({
    required String amount,
    required String method,
    required String accountNumber,
    required String requestKey,
  }) =>
      _request('POST', 'withdraw.php', body: {
        'amount': amount,
        'method': method,
        'account_number': accountNumber,
        'request_key': requestKey,
      });
}

/// সার্ভারের উত্তর থেকে Wallet বের করা (convert/withdraw-এর পর)
Wallet walletFrom(Map<String, dynamic> d) => Wallet.fromJson(_map(d['wallet']));
