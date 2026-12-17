import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:android_id/android_id.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'config.dart';

// =====================================================================
// Errors
// =====================================================================

/// Any problem coming from the API. message is always user-facing English.
class ApiException implements Exception {
  ApiException(this.message, {this.status = 0, this.code, this.field, this.data = const {}});

  final String message;
  final int status;       // HTTP status (0 = network problem)
  final String? code;     // server code, e.g. daily_limit, pending_exists
  final String? field;    // which field is wrong (for forms)
  final Map<String, dynamic> data;

  bool get isNetwork => status == 0;
  bool get isUnauthorized => status == 401;
  bool get isMaintenance => status == 503;

  @override
  String toString() => message;
}

// =====================================================================
// Models — read server JSON safely (wrong types must not crash)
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
  User({required this.id, required this.name, required this.phone, this.email, required this.referCode, this.countryCode = 'BD'});

  final int id;
  final String name;
  final String phone;
  final String? email;
  final String referCode;
  final String countryCode; // ISO2, e.g. BD, US

  factory User.fromJson(Map<String, dynamic> j) => User(
        id: _int(j['id']),
        name: _str(j['name']),
        phone: _str(j['phone']),
        email: _strN(j['email']),
        referCode: _str(j['refer_code']),
        countryCode: _str(j['country_code']).isEmpty ? 'BD' : _str(j['country_code']).toUpperCase(),
      );
}

/// Cash values (USD) are kept as strings ("125.50") — all math is server-side.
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
        currency: _str(j['currency'], 'USD'),
        todayCoins: _int(j['today_coins']),
      );

  static Wallet empty() =>
      Wallet(coins: 0, cashAvailable: '0.00', cashHeld: '0.00', cashPaid: '0.00', currency: 'USD');
}

/// The server's public settings
class AppSettings {
  AppSettings(this.raw);
  final Map<String, dynamic> raw;

  String get appName => _str(raw['app_name'], AppConfig.appName);
  String get currency => _str(raw['currency'], 'USD');
  String get notice => _str(raw['notice']);
  int get minAppVersion => _int(raw['min_app_version'], 1);
  int get signupBonus => _int(raw['signup_bonus_coins']);
  int get referralBonus => _int(raw['referral_bonus_coins']);
  int get referredBonus => _int(raw['referred_bonus_coins']);
  int get referralUnlockCoins => _int(raw['referral_unlock_coins'], 500);
  int get dailyCheckinCoins => _int(raw['daily_checkin_coins']);
  int get maxDailyCoins => _int(raw['max_daily_coins']);
  bool get spinDoubleEnabled =>
      raw.containsKey('spin_double_enabled') ? _bool(raw['spin_double_enabled']) : true;
  bool get mysteryEnabled =>
      raw.containsKey('mystery_enabled') ? _bool(raw['mystery_enabled']) : true;
  bool get bonusEnabled =>
      raw.containsKey('bonus_enabled') ? _bool(raw['bonus_enabled']) : true;
  int get bonusCoins => _int(raw['bonus_coins'], 10);
  int get bonusIntervalHours => _int(raw['bonus_interval_hours'], 4);
  bool get scratchEnabled =>
      raw.containsKey('scratch_enabled') ? _bool(raw['scratch_enabled']) : true;
  bool get quizEnabled =>
      raw.containsKey('quiz_enabled') ? _bool(raw['quiz_enabled']) : true;
  int get quizCoinsPerCorrect => _int(raw['quiz_coins_per_correct'], 10);
  int get quizQuestionsPerDay => _int(raw['quiz_questions_per_day'], 5);
  bool get leaderboardEnabled =>
      raw.containsKey('leaderboard_enabled') ? _bool(raw['leaderboard_enabled']) : true;
  /// Conversion is on by default; only an explicit server value turns it off.
  bool get convertEnabled => raw.containsKey('convert_enabled') ? _bool(raw['convert_enabled']) : true;

  /// Coins that make $1 when converting (default 5,000 coins = $1.00).
  int get coinsPerUsdConvert {
    final v = _int(raw['coins_per_usd_convert'], 5000);
    return v > 0 ? v : 5000;
  }

  int get minConvertCoins {
    final v = _int(raw['min_convert_coins'], 5000);
    return v > 0 ? v : 5000;
  }

  bool get withdrawEnabled => _bool(raw['withdraw_enabled']);

  /// e.g. ["paypal", "binance", "bitcoin"]. If the key is missing entirely
  /// (older server), fall back to all three; an explicit empty list stays empty.
  List<String> get withdrawMethods {
    final v = raw['withdraw_methods'];
    if (v is! List) return const ['paypal', 'binance', 'bitcoin'];
    return v.map((e) => e.toString().trim().toLowerCase()).where((e) => e.isNotEmpty).toList();
  }

  /// Minimum withdrawal per method, in whole USD: {paypal: 20, binance: 5, bitcoin: 50}.
  /// Server values (ints or numeric strings) override these defaults per method.
  Map<String, int> get withdrawMethodMins {
    final mins = <String, int>{'paypal': 20, 'binance': 5, 'bitcoin': 50};
    final v = raw['withdraw_method_mins'];
    if (v is Map) {
      v.forEach((k, value) {
        final n = _int(value);
        if (n > 0) mins[k.toString().trim().toLowerCase()] = n;
      });
    }
    return mins;
  }

  /// Maximum single withdrawal in whole USD (default $500).
  int get maxWithdraw {
    final v = _int(raw['max_withdraw'], 500);
    return v > 0 ? v : 500;
  }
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

  /// Whether it can be claimed directly in the app (mirrors server rules)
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
  final String amount;       // coins: "50", cash (USD): "10.00"
  final String balanceAfter;
  final String source;
  final String? note;
  final String createdAt;

  bool get isCoin => walletType == 'coin';
  bool get isCredit => direction == 'credit';

  /// withdraw_paid does not reduce the balance (paid from held) — list shows "Sent ✓"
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
  final String method;        // paypal, binance, bitcoin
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
  final List<int> segments; // wheel segment coin values, in order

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
    this.spinId = 0,
    this.doubleAvailable = false,
    this.doubleCoins = 0,
  });

  final int segmentIndex;
  final int prizeCoins;
  final int coinsEarned;
  final bool capped;
  final int coins;
  final int spinsLeft;
  final String message;
  final bool duplicate;
  final int spinId;
  final bool doubleAvailable; // watch a video ad to double the prize
  final int doubleCoins; // extra coins the double would add

  factory SpinResult.fromJson(Map<String, dynamic> j) => SpinResult(
        segmentIndex: _int(j['segment_index']),
        prizeCoins: _int(j['prize_coins']),
        coinsEarned: _int(j['coins_earned']),
        capped: _bool(j['capped']),
        coins: _int(j['coins']),
        spinsLeft: _int(j['spins_left']),
        message: _str(j['message']),
        duplicate: _bool(j['duplicate']),
        spinId: _int(j['spin_id']),
        doubleAvailable: _bool(j['double_available']),
        doubleCoins: _int(j['double_coins']),
      );
}

class MysteryInfo {
  MysteryInfo({required this.enabled, required this.freeLeft, required this.adLeft});

  final bool enabled;
  final int freeLeft;
  final int adLeft;

  factory MysteryInfo.fromJson(Map<String, dynamic> j) => MysteryInfo(
        enabled: j.containsKey('enabled') ? _bool(j['enabled']) : true,
        freeLeft: _int(j['free_left']),
        adLeft: _int(j['ad_left']),
      );

  static MysteryInfo disabled() => MysteryInfo(enabled: false, freeLeft: 0, adLeft: 0);
}

class BonusInfo {
  BonusInfo({
    required this.enabled,
    required this.coins,
    required this.intervalHours,
    required this.claimsLeft,
    required this.available,
    this.nextAvailableAt,
  });

  final bool enabled;
  final int coins;
  final int intervalHours;
  final int claimsLeft;
  final bool available;
  final DateTime? nextAvailableAt;

  factory BonusInfo.fromJson(Map<String, dynamic> j) => BonusInfo(
        enabled: j.containsKey('enabled') ? _bool(j['enabled']) : true,
        coins: _int(j['coins'], 10),
        intervalHours: _int(j['interval_hours'], 4),
        claimsLeft: _int(j['claims_left']),
        available: _bool(j['available']),
        nextAvailableAt: DateTime.tryParse(_str(j['next_available_at']))?.toLocal(),
      );

  static BonusInfo disabled() => BonusInfo(
      enabled: false, coins: 10, intervalHours: 4, claimsLeft: 0, available: false);
}

class MysteryResult {
  MysteryResult({
    required this.prizeCoins,
    required this.coinsEarned,
    required this.viaAd,
    required this.capped,
    required this.coins,
    required this.freeLeft,
    required this.adLeft,
    required this.message,
    required this.duplicate,
  });

  final int prizeCoins;
  final int coinsEarned;
  final bool viaAd;
  final bool capped;
  final int coins;
  final int freeLeft;
  final int adLeft;
  final String message;
  final bool duplicate;

  factory MysteryResult.fromJson(Map<String, dynamic> j) {
    final left = _map(j['boxes_left']);
    return MysteryResult(
      prizeCoins: _int(j['prize_coins']),
      coinsEarned: _int(j['coins_earned']),
      viaAd: _bool(j['via_ad']),
      capped: _bool(j['capped']),
      coins: _int(j['coins']),
      freeLeft: _int(left['free']),
      adLeft: _int(left['ad']),
      message: _str(j['message']),
      duplicate: _bool(j['duplicate']),
    );
  }
}

class BonusResult {
  BonusResult({
    required this.coinsEarned,
    required this.capped,
    required this.coins,
    required this.claimsLeft,
    required this.message,
    required this.duplicate,
    this.nextAvailableAt,
  });

  final int coinsEarned;
  final bool capped;
  final int coins;
  final int claimsLeft;
  final String message;
  final bool duplicate;
  final DateTime? nextAvailableAt;

  factory BonusResult.fromJson(Map<String, dynamic> j) => BonusResult(
        coinsEarned: _int(j['coins_earned']),
        capped: _bool(j['capped']),
        coins: _int(j['coins']),
        claimsLeft: _int(j['claims_left']),
        message: _str(j['message']),
        duplicate: _bool(j['duplicate']),
        nextAvailableAt: DateTime.tryParse(_str(j['next_available_at']))?.toLocal(),
      );
}

class ScratchInfo {
  ScratchInfo({required this.enabled, required this.freeLeft, required this.adLeft});
  final bool enabled;
  final int freeLeft;
  final int adLeft;
  factory ScratchInfo.fromJson(Map<String, dynamic> j) => ScratchInfo(
        enabled: j.containsKey('enabled') ? _bool(j['enabled']) : true,
        freeLeft: _int(j['free_left']),
        adLeft: _int(j['ad_left']),
      );
  static ScratchInfo disabled() => ScratchInfo(enabled: false, freeLeft: 0, adLeft: 0);
}

class ScratchResult {
  ScratchResult({
    required this.prizeCoins, required this.coinsEarned, required this.viaAd,
    required this.capped, required this.coins, required this.freeLeft,
    required this.adLeft, required this.message, required this.duplicate,
  });
  final int prizeCoins;
  final int coinsEarned;
  final bool viaAd;
  final bool capped;
  final int coins;
  final int freeLeft;
  final int adLeft;
  final String message;
  final bool duplicate;
  factory ScratchResult.fromJson(Map<String, dynamic> j) {
    final left = _map(j['cards_left']);
    return ScratchResult(
      prizeCoins: _int(j['prize_coins']),
      coinsEarned: _int(j['coins_earned']),
      viaAd: _bool(j['via_ad']),
      capped: _bool(j['capped']),
      coins: _int(j['coins']),
      freeLeft: _int(left['free']),
      adLeft: _int(left['ad']),
      message: _str(j['message']),
      duplicate: _bool(j['duplicate']),
    );
  }
}

class QuizInfo {
  QuizInfo({
    required this.enabled, required this.done, required this.coinsPerCorrect,
    required this.questionsPerDay, this.correctCount = 0, this.coinsEarned = 0,
  });
  final bool enabled;
  final bool done;
  final int coinsPerCorrect;
  final int questionsPerDay;
  final int correctCount;
  final int coinsEarned;
  int get maxCoins => coinsPerCorrect * questionsPerDay;
  factory QuizInfo.fromJson(Map<String, dynamic> j) => QuizInfo(
        enabled: j.containsKey('enabled') ? _bool(j['enabled']) : true,
        done: _bool(j['done']),
        coinsPerCorrect: _int(j['coins_per_correct'], 10),
        questionsPerDay: _int(j['questions_per_day'], 5),
        correctCount: _int(j['correct_count']),
        coinsEarned: _int(j['coins_earned']),
      );
  static QuizInfo disabled() =>
      QuizInfo(enabled: false, done: false, coinsPerCorrect: 10, questionsPerDay: 5);
}

class QuizQuestion {
  QuizQuestion({required this.id, required this.question, required this.options});
  final int id;
  final String question;
  final List<String> options;
  factory QuizQuestion.fromJson(Map<String, dynamic> j) => QuizQuestion(
        id: _int(j['id']),
        question: _str(j['question']),
        options: _list(j['options']).map((e) => _str(e)).toList(),
      );
}

class QuizState {
  QuizState({
    required this.enabled, required this.done, required this.coinsPerCorrect,
    required this.questions, this.correctCount = 0, this.coinsEarned = 0,
  });
  final bool enabled;
  final bool done;
  final int coinsPerCorrect;
  final List<QuizQuestion> questions;
  final int correctCount;
  final int coinsEarned;
  factory QuizState.fromJson(Map<String, dynamic> j) {
    final r = _map(j['result']);
    return QuizState(
      enabled: _bool(j['enabled']),
      done: _bool(j['done']),
      coinsPerCorrect: _int(j['coins_per_correct'], 10),
      questions: _list(j['questions']).map((e) => QuizQuestion.fromJson(_map(e))).toList(),
      correctCount: _int(r['correct_count']),
      coinsEarned: _int(r['coins_earned']),
    );
  }
}

class QuizResult {
  QuizResult({
    required this.correctCount, required this.questionCount,
    required this.coinsEarned, required this.capped, required this.coins,
    required this.message, required this.duplicate,
  });
  final int correctCount;
  final int questionCount;
  final int coinsEarned;
  final bool capped;
  final int coins;
  final String message;
  final bool duplicate;
  factory QuizResult.fromJson(Map<String, dynamic> j) => QuizResult(
        correctCount: _int(j['correct_count']),
        questionCount: _int(j['question_count']),
        coinsEarned: _int(j['coins_earned']),
        capped: _bool(j['capped']),
        coins: _int(j['coins']),
        message: _str(j['message']),
        duplicate: _bool(j['duplicate']),
      );
}

class LeaderboardEntry {
  LeaderboardEntry({required this.rank, required this.name, required this.earned, required this.isMe});
  final int rank;
  final String name;
  final int earned;
  final bool isMe;
  factory LeaderboardEntry.fromJson(Map<String, dynamic> j) => LeaderboardEntry(
        rank: _int(j['rank']),
        name: _str(j['name'], 'Player'),
        earned: _int(j['earned']),
        isMe: _bool(j['is_me']),
      );
}

class LeaderboardData {
  LeaderboardData({
    required this.enabled, required this.weekStart, required this.weekEnd,
    required this.prizes, required this.top, required this.myEarned, this.myRank,
  });
  final bool enabled;
  final String weekStart;
  final String weekEnd;
  final List<int> prizes;
  final List<LeaderboardEntry> top;
  final int myEarned;
  final int? myRank;
  factory LeaderboardData.fromJson(Map<String, dynamic> j) {
    final me = _map(j['me']);
    return LeaderboardData(
      enabled: j.containsKey('enabled') ? _bool(j['enabled']) : true,
      weekStart: _str(j['week_start']),
      weekEnd: _str(j['week_end']),
      prizes: _list(j['prizes']).map((e) => _int(e)).toList(),
      top: _list(j['top']).map((e) => LeaderboardEntry.fromJson(_map(e))).toList(),
      myEarned: _int(me['earned']),
      myRank: me['rank'] == null ? null : _int(me['rank']),
    );
  }
}


class OfferwallInfo {
  OfferwallInfo({required this.slug, required this.title, required this.subtitle});
  final String slug; final String title; final String subtitle;
  factory OfferwallInfo.fromJson(Map<String, dynamic> j) => OfferwallInfo(
    slug: _str(j['slug']),
    title: _str(j['title']).isEmpty ? 'Offers & surveys' : _str(j['title']),
    subtitle: _str(j['subtitle']).isEmpty ? 'Complete offers to earn coins' : _str(j['subtitle']),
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
    required this.mystery,
    required this.bonus,
    required this.scratch,
    required this.quiz,
    required this.serverDate,
    this.offerwalls = const [],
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
  final MysteryInfo mystery;
  final BonusInfo bonus;
  final ScratchInfo scratch;
  final QuizInfo quiz;
  final String serverDate;
  final List<OfferwallInfo> offerwalls;

  factory Dashboard.fromJson(Map<String, dynamic> j) {
    final ref = _map(j['referral']);
    final spin = j['spin'];
    final mystery = j['mystery'];
    final bonus = j['bonus'];
    final scratch = j['scratch'];
    final quiz = j['quiz'];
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
      mystery: mystery is Map ? MysteryInfo.fromJson(_map(mystery)) : MysteryInfo.disabled(),
      bonus: bonus is Map ? BonusInfo.fromJson(_map(bonus)) : BonusInfo.disabled(),
      scratch: scratch is Map ? ScratchInfo.fromJson(_map(scratch)) : ScratchInfo.disabled(),
      quiz: quiz is Map ? QuizInfo.fromJson(_map(quiz)) : QuizInfo.disabled(),
      serverDate: _str(j['server_date']),
      offerwalls: _list(j['offerwalls']).map((e) => OfferwallInfo.fromJson(_map(e))).where((o) => o.slug.isNotEmpty).toList(),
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

/// Login/register result
class AuthResult {
  AuthResult(this.user, this.wallet, this.message, {this.referralBonus = false});
  final User user;
  final Wallet wallet;
  final String message;
  final bool referralBonus;
}

// =====================================================================
// API client
// =====================================================================


class NotificationItem {
  NotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.createdAt,
    required this.isRead,
  });

  final int id;
  final String title;
  final String body;
  final String type;
  final String createdAt;
  final bool isRead;

  factory NotificationItem.fromJson(Map<String, dynamic> j) => NotificationItem(
        id: _int(j['id']),
        title: _str(j['title']),
        body: _str(j['body']),
        type: _str(j['type'], 'info'),
        createdAt: _str(j['created_at']),
        isRead: _bool(j['is_read']),
      );

  NotificationItem copyWith({bool? isRead}) => NotificationItem(
        id: id,
        title: title,
        body: body,
        type: type,
        createdAt: createdAt,
        isRead: isRead ?? this.isRead,
      );
}

class NotificationsPage {
  NotificationsPage(this.items, this.unread);
  final List<NotificationItem> items;
  final int unread;

  factory NotificationsPage.fromJson(Map<String, dynamic> j) => NotificationsPage(
        [for (final e in _list(j['notifications'])) NotificationItem.fromJson(_map(e))],
        _int(j['unread']),
      );
}

class Api {
  Api._();
  static final Api I = Api._();

  static const _kToken = 'auth_token';
  static const _kDevice = 'device_id';
  static const _kOnboarded = 'onboarded';
  static const _kFcmToken = 'fcm_token';
  static const _kUserId = 'user_id';

  static const _uuid = Uuid();

  late SharedPreferences _prefs;
  final http.Client _client = http.Client();

  String? _token;
  late String _deviceId;
  String? _fingerprint; // sha256 of Android ID, survives reinstall
  int? _userId;

  /// Login state. When false, main.dart sends the user to the login screen.
  final ValueNotifier<bool> loggedIn = ValueNotifier<bool>(false);

  bool get hasToken => _token != null;
  String get deviceId => _deviceId;
  int? get userId => _userId;
  bool get onboarded => _prefs.getBool(_kOnboarded) ?? false;
  Future<void> setOnboarded() => _prefs.setBool(_kOnboarded, true);

  /// Once, at app startup
  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _token = _prefs.getString(_kToken);

    // device_id: a random id is generated and stored on first run.
    // (Reinstalling or "Clear data" creates a new id — worth knowing)
    final saved = _prefs.getString(_kDevice);
    if (saved != null && RegExp(r'^[A-Za-z0-9._:\-]{8,100}$').hasMatch(saved)) {
      _deviceId = saved;
    } else {
      _deviceId = 'and-${_uuid.v4()}';
      await _prefs.setString(_kDevice, _deviceId);
    }

    _userId = _prefs.getInt(_kUserId);

    // Stable device fingerprint (guarded: failure = old UUID only).
    try {
      final androidId = await const AndroidId().getId()
          .timeout(const Duration(seconds: 3));
      if (androidId != null && androidId.isNotEmpty) {
        _fingerprint =
            sha256.convert(utf8.encode('droplo-earn:$androidId')).toString();
      }
    } catch (_) {
      _fingerprint = null;
    }

    loggedIn.value = _token != null;
  }

  Future<void> _saveUserId(dynamic id) async {
    final v = _int(id);
    if (v > 0) {
      _userId = v;
      await _prefs.setInt(_kUserId, v);
    }
  }

  /// A fresh key for each new money/spin request.
  /// Reuse the same key when retrying after a network failure.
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
  // Core request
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
      throw ApiException('The server is not responding. Please try again in a moment.');
    } on SocketException {
      throw ApiException('No internet connection. Check your connection and try again.');
    } on http.ClientException {
      throw ApiException('Internet connection problem. Please try again.');
    } on HandshakeException {
      throw ApiException('Could not make a secure connection. Check your phone date and time.');
    }

    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      data = decoded is Map ? Map<String, dynamic>.from(decoded) : <String, dynamic>{};
    } catch (_) {
      // HTML page (e.g. hosting bot-check) or a broken response
      data = <String, dynamic>{};
    }

    final ok = data['ok'] == true && res.statusCode >= 200 && res.statusCode < 300;
    if (ok) return data;

    final serverMsg = data['message'] is String ? data['message'] as String : null;

    if (res.statusCode == 401 && auth) {
      await _clearSession();
      throw ApiException(serverMsg ?? 'Session expired. Please sign in again.', status: 401, data: data);
    }
    if (res.statusCode == 503) {
      throw ApiException(serverMsg ?? 'Server maintenance in progress. Please try again shortly.', status: 503, data: data);
    }

    throw ApiException(
      serverMsg ?? (data.isEmpty
          ? 'The server sent an invalid response (${res.statusCode}). Please try again in a moment.'
          : 'Something went wrong (${res.statusCode}).'),
      status: res.statusCode,
      code: data['code'] is String ? data['code'] as String : null,
      field: data['field'] is String ? data['field'] as String : null,
      data: data,
    );
  }

  // -------------------------------------------------------------------
  // Account
  // -------------------------------------------------------------------
  Future<AuthResult> register({
    required String name,
    required String phone,
    required String password,
    String? email,
    String? referCode,
    String countryCode = 'BD',
  }) async {
    final d = await _request('POST', 'register.php', auth: false, body: {
      'name': name,
      'phone': phone,
      'password': password,
      'country_code': countryCode,
      if (email != null && email.isNotEmpty) 'email': email,
      if (referCode != null && referCode.isNotEmpty) 'refer_code': referCode,
      'device_id': _deviceId,
      if (_fingerprint != null) 'device_fingerprint': _fingerprint,
    });
    await _saveToken(_str(d['token']));
    await _saveUserId(_map(d['user'])['id']);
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
      if (_fingerprint != null) 'device_fingerprint': _fingerprint,
    });
    await _saveToken(_str(d['token']));
    await _saveUserId(_map(d['user'])['id']);
    return AuthResult(User.fromJson(_map(d['user'])), Wallet.fromJson(_map(d['wallet'])), _str(d['message']));
  }

  /// Tries to revoke the token on the server; logs out on the phone either way
  Future<void> logout() async {
    try {
      final fcm = _prefs.getString(_kFcmToken);
      if (_token != null && fcm != null && fcm.isNotEmpty) {
        await _request('POST', 'register_fcm_token.php',
            body: {'token': fcm, 'action': 'unregister'});
      }
    } catch (_) {
      // Ignore: token row is reassigned on next login anyway.
    }
    try {
      if (_token != null) {
        await _request('POST', 'logout.php', body: const {});
      }
    } catch (_) {
      // Ignore — clearing the local session is enough
    }
    await _clearSession();
  }

  // -------------------------------------------------------------------
  // Data
  // -------------------------------------------------------------------
  /// Signed offerwall entry link (built by the server)
  Future<String> offerwallLink(String network) async {
    final d = await _request('GET', 'offerwall_link.php', query: {'network': network});
    final url = d['url'];
    if (url is! String || url.isEmpty) throw ApiException('Offer link not available. Please try again later.');
    return url;
  }

  Future<Dashboard> dashboard() async {
    final d = Dashboard.fromJson(await _request('GET', 'dashboard.php'));
    await _saveUserId(d.user.id);
    return d;
  }

  /// Retry while the server waits for Google SSV callback (409 ssv_pending).
  Future<T> _withSsvRetry<T>(Future<T> Function() call) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await call();
      } on ApiException catch (e) {
        if (e.code != 'ssv_pending' || attempt >= 5) rethrow;
        await Future<void>.delayed(const Duration(seconds: 3));
      }
    }
  }

  Future<WalletPage> wallet({int page = 1, String? type}) async {
    final d = await _request('GET', 'wallet.php', query: {
      'page': '$page',
      if (type == 'coin' || type == 'cash') 'type': type!,
    });
    return WalletPage.fromJson(d);
  }

  // -------------------------------------------------------------------
  // Earn
  // -------------------------------------------------------------------

  /// Returns the full server response (coins_earned, coins, today_coins, message)
  Future<Map<String, dynamic>> claimTask(int taskId) =>
      _request('POST', 'claim_task.php', body: {'task_id': taskId});

  Future<SpinResult> spin(String requestKey) async =>
      SpinResult.fromJson(await _request('POST', 'spin.php', body: {'request_key': requestKey}));

  /// After the rewarded video reward: credit the spin prize again (once).
  /// Returns the full server response (coins_earned, doubled_total, coins, message).
  Future<Map<String, dynamic>> spinDouble(int spinId) => _withSsvRetry(
      () => _request('POST', 'spin_double.php', body: {'spin_id': spinId}));

  /// Open a Mystery Box. viaAd=true only after the rewarded video reward.
  Future<MysteryResult> mysteryBox({required bool viaAd, required String requestKey}) async {
    Future<MysteryResult> call() async => MysteryResult.fromJson(
        await _request('POST', 'mystery_box.php',
            body: {'request_key': requestKey, 'via_ad': viaAd}));
    return viaAd ? _withSsvRetry(call) : call();
  }

  /// Scratch a card. viaAd=true only after the rewarded video reward.
  Future<ScratchResult> scratchCard({required bool viaAd, required String requestKey}) async {
    Future<ScratchResult> call() async => ScratchResult.fromJson(
        await _request('POST', 'scratch_card.php',
            body: {'request_key': requestKey, 'via_ad': viaAd}));
    return viaAd ? _withSsvRetry(call) : call();
  }

  /// Today quiz state + questions (answers are checked on the server).
  Future<QuizState> quizState() async =>
      QuizState.fromJson(await _request('GET', 'quiz.php'));

  /// Submit quiz answers: {questionId: choiceIndex}.
  Future<QuizResult> submitQuiz(Map<int, int> answers, String requestKey) async =>
      QuizResult.fromJson(await _request('POST', 'quiz.php', body: {
        'request_key': requestKey,
        'answers': [
          for (final e in answers.entries)
            {'question_id': e.key, 'choice_index': e.value},
        ],
      }));

  /// Weekly leaderboard (top 20 + own rank).
  Future<LeaderboardData> leaderboard() async =>
      LeaderboardData.fromJson(await _request('GET', 'leaderboard.php'));

  /// Claim the Free Bonus (server enforces interval + daily limit).
  Future<BonusResult> freeBonus(String requestKey) async =>
      BonusResult.fromJson(
          await _request('POST', 'free_bonus.php', body: {'request_key': requestKey}));


  // -------------------------------------------------------------------
  // Notifications
  // -------------------------------------------------------------------

  Future<NotificationsPage> notifications() async =>
      NotificationsPage.fromJson(await _request('GET', 'notifications.php'));

  /// Returns the remaining unread count.
  Future<int> markNotificationRead(int id) async {
    final d = await _request('POST', 'notifications.php', body: {'id': id});
    return _int(d['unread']);
  }

  Future<int> markAllNotificationsRead() async {
    final d = await _request('POST', 'notifications.php', body: {'all': true});
    return _int(d['unread']);
  }

  Future<void> registerFcmToken(String token) async {
    await _prefs.setString(_kFcmToken, token);
    await _request('POST', 'register_fcm_token.php',
        body: {'token': token, 'platform': 'android'});
  }

  // -------------------------------------------------------------------
  // Money
  // -------------------------------------------------------------------

  /// Returns: coins_converted, cash_received, wallet, duplicate, message
  Future<Map<String, dynamic>> convert({required int coins, required String requestKey}) =>
      _request('POST', 'convert.php', body: {'coins': coins, 'request_key': requestKey});

  /// Returns: withdrawal, wallet, duplicate, message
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

/// Extract the Wallet from a server response (after convert/withdraw)
Wallet walletFrom(Map<String, dynamic> d) => Wallet.fromJson(_map(d['wallet']));
