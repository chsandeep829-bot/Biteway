import 'package:firebase_auth/firebase_auth.dart';

class BitewayAdminAccess {
  static const allowedEmail = 'chsandeep829@gmail.com';

  static bool isAuthorized(User? user) {
    if (user == null || user.emailVerified != true) return false;
    return user.email?.trim().toLowerCase() == allowedEmail;
  }
}
