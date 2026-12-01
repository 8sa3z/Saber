import '../models/models.dart';

/// صلاحيات الواجهة — مطابقة لجدول الصلاحيات. الحماية الفعلية تُفرض من RLS بقاعدة البيانات.
extension Permissions on Profile {
  bool get canEditPatients => role == StaffRole.doctor || role == StaffRole.secretary;
  bool get canManageAppointments => canEditPatients;
  bool get canRecordPayments => canEditPatients;
  bool get canEditPaymentPlan => canEditPatients;
  bool get canCancelPayments => isDoctor;
  bool get canDeletePatients => isDoctor;
  bool get canViewFinancialTotals => isDoctor;
  bool get canManageUsers => isDoctor;
  bool get canViewAudit => isDoctor;
  bool get canEditSettings => isDoctor;
  bool get canSendWhatsApp => canEditPatients;
}
