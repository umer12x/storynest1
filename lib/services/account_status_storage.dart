import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

enum AccountStatusMode {
  terminatedPending,
  deactivated,
}

class GraceCountdownInfo {
  final int days;
  final int hours;
  final int minutes;
  final bool expired;
  final double remainingFraction;
  final String headline;
  final String dateLabel;

  const GraceCountdownInfo({
    required this.days,
    required this.hours,
    required this.minutes,
    required this.expired,
    required this.remainingFraction,
    required this.headline,
    required this.dateLabel,
  });
}

class SavedAccountStatus {
  final AccountStatusMode mode;
  final String email;
  final String? userId;
  final DateTime? requestedAt;
  final DateTime? scheduledFor;

  const SavedAccountStatus({
    required this.mode,
    required this.email,
    this.userId,
    this.requestedAt,
    this.scheduledFor,
  });

  Map<String, dynamic> toJson() => {
        'mode': mode == AccountStatusMode.terminatedPending
            ? 'terminated_pending'
            : 'deactivated',
        'email': email,
        if (userId != null && userId!.isNotEmpty) 'user_id': userId,
        if (requestedAt != null)
          'requested_at': requestedAt!.toUtc().toIso8601String(),
        if (scheduledFor != null)
          'scheduled_for': scheduledFor!.toUtc().toIso8601String(),
      };

  static SavedAccountStatus? fromJson(Map<String, dynamic> json) {
    final rawMode = (json['mode'] ?? '').toString().trim();
    AccountStatusMode? mode;
    if (rawMode == 'terminated_pending') {
      mode = AccountStatusMode.terminatedPending;
    } else if (rawMode == 'deactivated') {
      mode = AccountStatusMode.deactivated;
    }
    if (mode == null) return null;

    final email = (json['email'] ?? '').toString().trim();
    if (email.isEmpty) return null;

    final userId = json['user_id']?.toString().trim();
    final requestedAt = json['requested_at'] != null
        ? DateTime.tryParse(json['requested_at'].toString())?.toUtc()
        : null;
    final scheduledFor = json['scheduled_for'] != null
        ? DateTime.tryParse(json['scheduled_for'].toString())?.toUtc()
        : null;

    return SavedAccountStatus(
      mode: mode,
      email: email,
      userId: (userId != null && userId.isNotEmpty) ? userId : null,
      requestedAt: requestedAt,
      scheduledFor: scheduledFor,
    );
  }
}

/// Persists a user's pending termination (7-day grace window) or deactivated state
/// locally so closing and reopening the app restores the dedicated status screen
/// for that email until the user restores their account or goes to Login/Sign Up.
class AccountStatusStorage {
  static const String _fileName = 'storynest_account_status_v1.json';
  static const int defaultGraceDays = 7;

  /// Optional directory override for deterministic unit tests.
  @visibleForTesting
  static Directory? directoryOverrideForTest;

  static SavedAccountStatus? _memoryFallback;

  static Future<File?> _getFile() async {
    if (directoryOverrideForTest != null) {
      return File(
        '${directoryOverrideForTest!.path}${Platform.pathSeparator}$_fileName',
      );
    }
    if (kIsWeb || Platform.environment['FLUTTER_TEST'] == 'true') return null;
    try {
      final dir = await getApplicationDocumentsDirectory()
          .timeout(const Duration(seconds: 1));
      return File('${dir.path}${Platform.pathSeparator}$_fileName');
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(SavedAccountStatus status) async {
    _memoryFallback = status;
    try {
      final file = await _getFile();
      if (file == null) return;
      await file.writeAsString(jsonEncode(status.toJson()), flush: true);
    } catch (_) {}
  }

  static Future<SavedAccountStatus?> load() async {
    try {
      final file = await _getFile();
      if (file != null && await file.exists()) {
        final raw = await file.readAsString();
        if (raw.trim().isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            final parsed = SavedAccountStatus.fromJson(decoded);
            if (parsed != null) {
              _memoryFallback = parsed;
              return parsed;
            }
          } else if (decoded is Map) {
            final parsed =
                SavedAccountStatus.fromJson(Map<String, dynamic>.from(decoded));
            if (parsed != null) {
              _memoryFallback = parsed;
              return parsed;
            }
          }
        }
      } else if (file != null) {
        return null;
      }
    } catch (_) {}
    return _memoryFallback;
  }

  static Future<void> clear() async {
    _memoryFallback = null;
    try {
      final file = await _getFile();
      if (file != null && await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  static GraceCountdownInfo computeGraceCountdown(
    DateTime scheduledFor, {
    DateTime? now,
    int totalGraceDays = defaultGraceDays,
  }) {
    final nowUtc = (now ?? DateTime.now()).toUtc();
    final targetUtc = scheduledFor.toUtc();
    final localTarget = targetUtc.toLocal();
    final dateLabel =
        '${localTarget.year.toString().padLeft(4, '0')}-${localTarget.month.toString().padLeft(2, '0')}-${localTarget.day.toString().padLeft(2, '0')}';

    if (!targetUtc.isAfter(nowUtc)) {
      return GraceCountdownInfo(
        days: 0,
        hours: 0,
        minutes: 0,
        expired: true,
        remainingFraction: 0.0,
        headline: 'Grace period ended',
        dateLabel: dateLabel,
      );
    }

    final diff = targetUtc.difference(nowUtc);
    final days = diff.inDays;
    final hours = diff.inHours % 24;
    final minutes = diff.inMinutes % 60;
    final totalSeconds = totalGraceDays * 24 * 60 * 60;
    final fraction = totalSeconds > 0
        ? (diff.inSeconds / totalSeconds).clamp(0.0, 1.0)
        : 0.0;

    final String headline;
    if (days >= 1 && hours > 0) {
      headline =
          '$days ${days == 1 ? 'Day' : 'Days'}, $hours ${hours == 1 ? 'Hour' : 'Hours'} Left';
    } else if (days >= 1) {
      headline = '$days ${days == 1 ? 'Day' : 'Days'} Left';
    } else if (hours >= 1) {
      headline =
          '$hours ${hours == 1 ? 'Hour' : 'Hours'}, $minutes ${minutes == 1 ? 'Min' : 'Mins'} Left';
    } else {
      final mins = minutes < 1 ? 1 : minutes;
      headline = '$mins ${mins == 1 ? 'Minute' : 'Minutes'} Left';
    }

    return GraceCountdownInfo(
      days: days,
      hours: hours,
      minutes: minutes,
      expired: false,
      remainingFraction: fraction,
      headline: headline,
      dateLabel: dateLabel,
    );
  }
}
