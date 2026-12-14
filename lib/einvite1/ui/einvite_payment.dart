/// Paying for a paid invitation design — port of the website's
/// `share/payForInvitation.js`:
///
///   1. `POST einvites/cards/:id/checkout` creates the order;
///   2. Razorpay opens with exactly the options the server returns;
///   3. `POST einvites/orders/verify` confirms the payment, after which the
///      server marks the card `isUnlocked`.
///
/// Resolves with the paid order (`orderNumber`, …), or null when the customer
/// closes checkout. Throws [EinviteApiException] on anything else.
///
/// Reuses the app's shared [RazorpayCheckout] (native SDK on phones), the
/// same gateway wrapper the hotel, flight and cab flows use.
library;

import 'package:flutter/material.dart';

import '../../honeymoon/models/booking_models.dart'
    show PaymentOrder, PaymentResult;
import '../../honeymoon/payment/razorpay_checkout.dart';
import '../data/einvite_api.dart';
import '../data/einvite_share_models.dart';

/// Opens the gateway. Injected in tests; defaults to [RazorpayCheckout.open].
typedef EinviteGatewayOpener =
    Future<RazorpayOutcome> Function(
      BuildContext context, {
      required PaymentOrder order,
      required String title,
      required String description,
      required RazorpayPrefill prefill,
    });

Future<RazorpayOutcome> _openRazorpay(
  BuildContext context, {
  required PaymentOrder order,
  required String title,
  required String description,
  required RazorpayPrefill prefill,
}) {
  return RazorpayCheckout.open(
    context,
    order: order,
    title: title,
    description: description,
    prefill: prefill,
    // Razorpay's own retry, as on the web: a declined attempt lets the
    // customer pick another method, and only closing ends the payment.
    allowRetry: true,
  );
}

/// Replaced in tests so no real gateway opens.
@visibleForTesting
EinviteGatewayOpener einviteGatewayOpener = _openRazorpay;

Future<Map<String, dynamic>?> payForInvitation(
  BuildContext context, {
  required EinviteApi api,
  required String cardId,
}) async {
  final EinviteCheckout checkout = await api.checkout(cardId);
  if (!context.mounted) return null;

  final outcome = await einviteGatewayOpener(
    context,
    order: PaymentOrder(
      orderId: checkout.orderId,
      keyId: checkout.keyId,
      amountInPaise: checkout.amountInPaise,
      currency: checkout.currency,
      description: checkout.description,
    ),
    title: checkout.name,
    description: checkout.description,
    prefill: (
      name: checkout.prefillName,
      email: checkout.prefillEmail,
      contact: checkout.prefillContact,
    ),
  );

  switch (outcome) {
    case RazorpayDismissed():
      return null;
    case RazorpayFailure(:final message):
      throw EinviteApiException(
        message.isEmpty ? "The payment didn't go through." : message,
      );
    case RazorpaySuccess(:final result):
      return _verify(api, result);
  }
}

Future<Map<String, dynamic>> _verify(
  EinviteApi api,
  PaymentResult result,
) async {
  try {
    final order = await api.verifyPayment(result.toVerifyJson());
    return order;
  } on EinviteApiException catch (e) {
    // The webhook still confirms a real payment, so it isn't lost.
    throw EinviteApiException(
      '${e.message}. If money was taken, it will be confirmed shortly.',
    );
  }
}
