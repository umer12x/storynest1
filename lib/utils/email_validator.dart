import 'package:flutter/foundation.dart' show kIsWeb;

class AuthEmailValidator {
  static const String authCallbackUrl = 'io.supabase.storynest://login-callback';

  /// Deep-link callback on mobile; omits mobile URI scheme on Flutter Web so
  /// Supabase redirects back to the live browser origin.
  static String? get redirectCallbackUrl => kIsWeb ? null : authCallbackUrl;

  static final RegExp _emailRegex = RegExp(
    r'^[a-zA-Z0-9](?:[a-zA-Z0-9._%+-]{0,62}[a-zA-Z0-9])?@[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)+$',
    caseSensitive: false,
  );

  static const Set<String> _blockedDisposableDomains = {
    'mailinator.com',
    'tempmail.com',
    'temp-mail.org',
    'guerrillamail.com',
    '10minutemail.com',
    'yopmail.com',
    'throwawaymail.com',
    'fakeinbox.com',
    'trashmail.com',
    'sharklasers.com',
    'getnada.com',
    'dispostable.com',
    'example.com',
    'test.com',
  };

  /// Validates that the email is a properly formatted, non-disposable authentic email.
  /// Returns an error message if invalid, or null if valid.
  static String? validateGmail(String rawEmail) {
    final email = rawEmail.trim().toLowerCase();
    if (email.isEmpty) {
      return 'Please enter your email address';
    }
    if (!_emailRegex.hasMatch(email)) {
      return 'Please enter a valid authentic email address';
    }

    final parts = email.split('@');
    final localPart = parts.first;
    final domain = parts.last;

    if (localPart.length < 3 || localPart.contains('..')) {
      return 'Please enter a real, valid email address';
    }

    if (_blockedDisposableDomains.contains(domain)) {
      return 'Temporary or disposable email addresses are not allowed';
    }

    if (domain != 'gmail.com' && domain != 'googlemail.com') {
      return 'Please enter an official @gmail.com address';
    }

    return null;
  }
}
