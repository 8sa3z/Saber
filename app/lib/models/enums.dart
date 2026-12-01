import 'package:flutter/material.dart';

import '../core/theme.dart';

enum StaffRole {
  doctor('الطبيب', Icons.medical_services_outlined),
  secretary('السكرتارية', Icons.support_agent_outlined),
  assistant('المساعد', Icons.health_and_safety_outlined);

  const StaffRole(this.label, this.icon);
  final String label;
  final IconData icon;

  static StaffRole parse(String s) => StaffRole.values.byName(s);
}

enum Gender {
  male('ذكر'),
  female('أنثى');

  const Gender(this.label);
  final String label;
}

enum ApplianceType {
  metal('معدني'),
  ceramic('سيراميك'),
  aligners('شفاف (Aligners)'),
  removable('متحرك'),
  retainer('مثبت');

  const ApplianceType(this.label);
  final String label;
}

enum JawType {
  upper('علوي'),
  lower('سفلي'),
  both('الفكين');

  const JawType(this.label);
  final String label;
}

/// مراحل التقويم الثمانية
class TreatmentStage {
  static const names = [
    'استشارة وفحص',
    'الطبعات والأشعة والصور',
    'خطة العلاج والموافقة',
    'تركيب التقويم',
    'جلسات الشد والمتابعة',
    'فك التقويم',
    'تركيب المثبت',
    'متابعة ما بعد العلاج',
  ];
  static String name(int stage) => names[(stage - 1).clamp(0, 7)];
}

enum AppointmentType {
  consultation('استشارة', Icons.chat_bubble_outline),
  bonding('تركيب', Icons.build_circle_outlined),
  adjustment('شد', Icons.tune),
  emergency('طوارئ', Icons.warning_amber_rounded),
  debonding('فك', Icons.layers_clear_outlined),
  followUp('متابعة', Icons.event_repeat);

  const AppointmentType(this.label, this.icon);
  final String label;
  final IconData icon;

  String get db => this == followUp ? 'follow_up' : name;
  static AppointmentType parse(String s) => s == 'follow_up' ? followUp : AppointmentType.values.byName(s);
}

enum AppointmentStatus {
  booked('محجوز', AppColors.info),
  confirmed('مؤكد', AppColors.goldDeep),
  attended('حضر', AppColors.success),
  noShow('ما حضر', AppColors.warning),
  cancelled('ملغي', AppColors.danger);

  const AppointmentStatus(this.label, this.color);
  final String label;
  final Color color;

  String get db => this == noShow ? 'no_show' : name;
  static AppointmentStatus parse(String s) => s == 'no_show' ? noShow : AppointmentStatus.values.byName(s);
  bool get isActive => this == booked || this == confirmed;
}

enum PaymentMethod {
  cash('نقد', Icons.payments_outlined),
  zaincash('زين كاش', Icons.phone_android),
  card('كي كارد / ماستر', Icons.credit_card),
  bankTransfer('تحويل بنكي', Icons.account_balance_outlined);

  const PaymentMethod(this.label, this.icon);
  final String label;
  final IconData icon;

  String get db => this == bankTransfer ? 'bank_transfer' : name;
  static PaymentMethod parse(String s) => s == 'bank_transfer' ? bankTransfer : PaymentMethod.values.byName(s);
  bool get needsReference => this != cash;
}

enum PaymentState {
  noPlan('بدون خطة', Colors.grey),
  onTrack('منتظم', AppColors.info),
  overdue('متأخر', AppColors.danger),
  paid('مسدد بالكامل', AppColors.success);

  const PaymentState(this.label, this.color);
  final String label;
  final Color color;

  static PaymentState parse(String? s) => switch (s) {
    'on_track' => onTrack,
    'overdue' => overdue,
    'paid' => paid,
    _ => noPlan,
  };
  String get db => switch (this) {
    noPlan => 'no_plan',
    onTrack => 'on_track',
    overdue => 'overdue',
    paid => 'paid',
  };
}
