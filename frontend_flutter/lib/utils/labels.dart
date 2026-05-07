import 'package:flutter/material.dart';
import '../models/request.dart';

class LabelStyle {
  final Color background;
  final Color foreground;
  const LabelStyle(this.background, this.foreground);
}

LabelStyle labelStyle(Label l) {
  switch (l) {
    case Label.critical:
      return const LabelStyle(Color(0xFFD32F2F), Colors.white); // red
    case Label.high:
      return const LabelStyle(Color(0xFFEF6C00), Colors.white); // orange
    case Label.medium:
      return const LabelStyle(Color(0xFFFBC02D), Colors.black); // amber
    case Label.low:
      return const LabelStyle(Color(0xFF388E3C), Colors.white); // green
    case Label.unscored:
      return const LabelStyle(Color(0xFF616161), Colors.white); // grey
  }
}

LabelStyle statusStyle(String status) {
  switch (status) {
    case 'AT RISK':
      return const LabelStyle(Color(0xFFB71C1C), Colors.white);
    case 'URGENT':
      return const LabelStyle(Color(0xFFE65100), Colors.white);
    case 'COMPLETED':
      return const LabelStyle(Color(0xFF2E7D32), Colors.white);
    case 'ACKNOWLEDGED':
      return const LabelStyle(Color(0xFF1565C0), Colors.white);
    case 'ASSIGNED':
      return const LabelStyle(Color(0xFF4527A0), Colors.white);
    case 'NEW':
    default:
      return const LabelStyle(Color(0xFF546E7A), Colors.white);
  }
}

String lifecycleStatusLabel(GuestRequest r, int simNowMs) {
  if (r.status == RequestStatus.fulfilled) return 'COMPLETED';
  final lead = switch (r.effectiveLabel) {
    Label.critical => 15,
    Label.high => 10,
    Label.medium || Label.low || Label.unscored => null,
  };
  if (lead != null && simNowMs >= r.arrivalEpochMs - lead * 60000) {
    return r.effectiveLabel == Label.critical ? 'AT RISK' : 'URGENT';
  }

  if (!r.isAssigned) return 'NEW';
  if (!r.isAcknowledged) return 'ASSIGNED';
  return 'ACKNOWLEDGED';
}

String formatHHMMfromMs(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final hh = d.hour.toString().padLeft(2, '0');
  final mm = d.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

String snippet(String text, {int max = 60}) {
  final t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.length <= max) return t;
  return '${t.substring(0, max - 1)}\u2026';
}
