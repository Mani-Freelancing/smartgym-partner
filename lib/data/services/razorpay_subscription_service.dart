import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

import '../../core/config/app_config.dart';

class SubscriptionCheckoutOutcome {
  final bool isSuccess;
  final String paymentId;
  final String paymentModeLabel;
  final String? errorMessage;

  const SubscriptionCheckoutOutcome._({
    required this.isSuccess,
    this.paymentId = '',
    this.paymentModeLabel = 'Razorpay',
    this.errorMessage,
  });

  const SubscriptionCheckoutOutcome.success({
    required String paymentId,
    String paymentModeLabel = 'Razorpay',
  }) : this._(
          isSuccess: true,
          paymentId: paymentId,
          paymentModeLabel: paymentModeLabel,
        );

  const SubscriptionCheckoutOutcome.failure(String message)
      : this._(
          isSuccess: false,
          errorMessage: message,
        );
}

abstract class SubscriptionPaymentGateway {
  Future<SubscriptionCheckoutOutcome> startCheckout({
    required String plan,
    required int amountInr,
    required String gymId,
    required String gymName,
    required String ownerPhone,
  });

  void dispose();
}

/// Launches official Razorpay Native Checkout (UPI, GPay, PhonePe, Paytm,
/// Cards, NetBanking) and returns the verified `paymentId` automatically
/// without any manual UTR entry.
///
/// Key resolution priority:
/// 1. `--dart-define=RAZORPAY_KEY_ID=rzp_...` (or `STAGING_RAZORPAY_KEY_ID` /
///    `PROD_RAZORPAY_KEY_ID`)
/// 2. Firestore `app_config/billing` document (`razorpayKeyId`, or
///    `stagingRazorpayKeyId` / `prodRazorpayKeyId`) — rotatable from Firebase
///    Console without rebuilding the app.
class RazorpaySubscriptionService implements SubscriptionPaymentGateway {
  Razorpay? _razorpay;
  Completer<SubscriptionCheckoutOutcome>? _pendingCompleter;
  static String? _cachedFirestoreKeyId;

  Razorpay _ensureInstance() {
    final existing = _razorpay;
    if (existing != null) return existing;

    final instance = Razorpay();
    instance.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);
    instance.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);
    instance.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
    _razorpay = instance;
    return instance;
  }

  Future<String> _resolveRazorpayKeyId() async {
    if (AppConfig.razorpayKeyId.isNotEmpty) {
      return AppConfig.razorpayKeyId;
    }
    if (_cachedFirestoreKeyId != null && _cachedFirestoreKeyId!.isNotEmpty) {
      return _cachedFirestoreKeyId!;
    }
    try {
      final doc = await FirebaseFirestore.instance
          .collection('app_config')
          .doc('billing')
          .get();
      final data = doc.data();
      if (data != null) {
        final envSpecific = AppConfig.isStaging
            ? (data['stagingRazorpayKeyId']?.toString().trim() ?? '')
            : (data['prodRazorpayKeyId']?.toString().trim() ?? '');
        final fallback = data['razorpayKeyId']?.toString().trim() ?? '';
        final resolved = envSpecific.isNotEmpty ? envSpecific : fallback;
        if (resolved.isNotEmpty) {
          _cachedFirestoreKeyId = resolved;
          return resolved;
        }
      }
    } catch (e) {
      debugPrint('[RAZORPAY] Could not read app_config/billing: $e');
    }
    return '';
  }

  @override
  Future<SubscriptionCheckoutOutcome> startCheckout({
    required String plan,
    required int amountInr,
    required String gymId,
    required String gymName,
    required String ownerPhone,
  }) async {
    if (_pendingCompleter != null && !_pendingCompleter!.isCompleted) {
      return const SubscriptionCheckoutOutcome.failure(
        'A payment checkout is already in progress.',
      );
    }

    final keyId = await _resolveRazorpayKeyId();
    if (keyId.isEmpty) {
      return const SubscriptionCheckoutOutcome.failure(
        'Razorpay Key ID not configured yet. Add "razorpayKeyId" in Firestore app_config/billing or pass --dart-define=RAZORPAY_KEY_ID=rzp_test_...',
      );
    }

    final completer = Completer<SubscriptionCheckoutOutcome>();
    _pendingCompleter = completer;

    final cleanPhone = ownerPhone.replaceAll(RegExp(r'\s+'), '');
    final options = <String, dynamic>{
      'key': keyId,
      'amount': amountInr * 100, // Razorpay expects amount in paise
      'currency': 'INR',
      'name': 'SmartGym Partner OS',
      'description': plan == 'yearly'
          ? 'Yearly Partner VIP (365 Days)'
          : 'Monthly Partner Plan (30 Days)',
      'retry': {'enabled': true, 'max_count': 2},
      'send_sms_hash': true,
      'prefill': {
        if (cleanPhone.isNotEmpty) 'contact': cleanPhone,
      },
      'notes': {
        'gymId': gymId,
        'gymName': gymName,
        'plan': plan,
        'amountInr': '$amountInr',
      },
      'theme': {
        'color': '#D98A16',
      },
    };

    try {
      _ensureInstance().open(options);
    } catch (e) {
      _pendingCompleter = null;
      return SubscriptionCheckoutOutcome.failure(
        'Could not launch Razorpay Checkout: $e',
      );
    }

    return completer.future;
  }

  void _handlePaymentSuccess(PaymentSuccessResponse response) {
    final paymentId = (response.paymentId ?? '').trim();
    final completer = _pendingCompleter;
    _pendingCompleter = null;
    if (completer == null || completer.isCompleted) return;

    if (paymentId.isEmpty) {
      completer.complete(
        const SubscriptionCheckoutOutcome.failure(
          'Payment response did not contain a valid Razorpay payment ID.',
        ),
      );
      return;
    }

    completer.complete(
      SubscriptionCheckoutOutcome.success(
        paymentId: paymentId,
        paymentModeLabel: 'Razorpay',
      ),
    );
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    final completer = _pendingCompleter;
    _pendingCompleter = null;
    if (completer == null || completer.isCompleted) return;

    final rawMsg = (response.message ?? '').trim();
    final friendly = response.code == Razorpay.PAYMENT_CANCELLED
        ? 'Payment cancelled.'
        : (rawMsg.isNotEmpty
            ? rawMsg
            : 'Payment could not be completed. Please try again.');
    completer.complete(SubscriptionCheckoutOutcome.failure(friendly));
  }

  void _handleExternalWallet(ExternalWalletResponse response) {
    debugPrint('[RAZORPAY] External wallet selected: ${response.walletName}');
  }

  @override
  void dispose() {
    _pendingCompleter = null;
    _razorpay?.clear();
    _razorpay = null;
  }
}
