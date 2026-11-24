import 'package:flutter/material.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

/// Human-readable names for activity log actions.
String actionLabel(String action) => switch (action) {
      'login_success' => 'Signed in',
      'login_failed' => 'Failed sign-in',
      'account_locked' => 'Account locked',
      'logout' => 'Signed out',
      'session_timeout' => 'Signed out after inactivity',
      'password_changed' => 'Changed password',
      'resident_registered' => 'Resident registered',
      'concern_status_changed' => 'Concern status updated',
      'concern_priority_changed' => 'Concern priority changed',
      'document_status_changed' => 'Document request updated',
      'document_type_created' => 'Document type added',
      'document_type_updated' => 'Document type edited',
      'announcement_created' => 'Announcement drafted',
      'announcement_updated' => 'Announcement edited',
      'announcement_published' => 'Announcement published',
      'announcement_archived' => 'Announcement archived',
      'resident_activated' => 'Resident account activated',
      'resident_deactivated' => 'Resident account deactivated',
      'resident_password_reset' => 'Resident password reset',
      'official_created' => 'Official account created',
      'official_activated' => 'Official account activated',
      'official_deactivated' => 'Official account deactivated',
      'official_password_reset' => 'Official password reset',
      'phone_verified' => 'Mobile number verified for SMS',
      'concern_submitted_sms' => 'Concern reported by SMS',
      'sms_simulated' => 'SMS simulator used',
      'sms_opt_in' => 'Turned on SMS announcements',
      'sms_opt_out' => 'Turned off SMS announcements',
      _ => action.replaceAll('_', ' '),
    };

Color actionColor(String action) => switch (action) {
      'login_failed' || 'account_locked' || 'resident_deactivated' => KbColors.error,
      'session_timeout' || 'resident_password_reset' || 'official_password_reset' ||
          'sms_opt_out' =>
        KbColors.warning,
      'login_success' || 'resident_registered' => KbColors.success,
      _ => KbColors.teal600,
    };

/// One-line description of a log entry's details.
String actionDetails(Map<String, dynamic> log) {
  final d = (log['details'] as Map?)?.cast<String, dynamic>() ?? const {};
  final who = log['actorName'] as String? ?? 'System';
  final parts = <String>[who];
  if (d['ref'] != null) parts.add('${d['ref']}');
  if (d['from'] != null && d['to'] != null) {
    parts.add('${_statusLabel(d['from'] as String)} → ${_statusLabel(d['to'] as String)}');
  }
  if (d['title'] != null) parts.add('"${d['title']}"');
  if (d['attempt'] != null) parts.add('attempt ${d['attempt']} of ${d['of']}');
  if (d['client'] != null) parts.add(d['client'] == 'web' ? 'website' : 'app');
  return parts.join(' · ');
}

String _statusLabel(String code) {
  for (final s in ConcernStatus.values) {
    if (s.code == code) return s.label;
  }
  for (final s in DocumentRequestStatus.values) {
    if (s.code == code) return s.label;
  }
  return code;
}

String categoryLabel(String? code) =>
    ConcernCategory.tryCode(code)?.label ?? (code ?? '—');

String priorityLabel(String? p) => switch (p) {
      'urgent' => 'Urgent',
      'high' => 'High',
      'low' => 'Low',
      _ => 'Normal',
    };

Color priorityColor(String? p) => switch (p) {
      'urgent' => KbColors.error,
      'high' => KbColors.warning,
      'low' => KbColors.textMuted,
      _ => KbColors.info,
    };

const announcementCategories = {
  'general': 'General',
  'meeting': 'Purok / Barangay Meeting',
  'health': 'Health (e.g. blood donation)',
  'assistance': 'Assistance / Ayuda',
  'activity': 'Barangay Activity',
  'emergency': 'Emergency',
};
